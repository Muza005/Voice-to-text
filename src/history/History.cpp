#include "history/History.h"

#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSqlError>
#include <QSqlQuery>
#include <QDir>
#include <QStandardPaths>
#include <QUrl>

namespace {
const QStringList kSources{QStringLiteral("voice"), QStringLiteral("text"), QStringLiteral("file")};
const QStringList kKinds{QStringLiteral("paraphrase"), QStringLiteral("translate"), QStringLiteral("fix"), QStringLiteral("edit")};
const QStringList kColors{QStringLiteral("indigo"), QStringLiteral("purple"), QStringLiteral("blue"), QStringLiteral("teal"),
                          QStringLiteral("green"), QStringLiteral("amber"), QStringLiteral("orange"), QStringLiteral("red"),
                          QStringLiteral("pink")};

QVariantMap versionRow(const QSqlQuery &q)
{
    return QVariantMap{{QStringLiteral("id"), q.value(0).toLongLong()},
                       {QStringLiteral("kind"), q.value(1).toString()},
                       {QStringLiteral("text"), q.value(2).toString()},
                       {QStringLiteral("params"), QJsonDocument::fromJson(q.value(3).toByteArray()).object().toVariantMap()},
                       {QStringLiteral("created"), QDateTime::fromSecsSinceEpoch(q.value(4).toLongLong())},
                       {QStringLiteral("archived"), !q.value(5).isNull()}};
}
} // namespace

History::History(QSqlDatabase db, QObject *parent)
    : QObject(parent)
    , m_db(std::move(db))
{
    reindexMissing();
}

QString History::fold(const QString &s)
{
    // ё and е are the same letter for searching.
    QString f = s.toCaseFolded();
    f.replace(QChar(0x0451), QChar(0x0435));
    return f;
}

qint64 History::now() const
{
    return QDateTime::currentSecsSinceEpoch();
}

bool History::exec(const QString &sql, const QVariantList &args) const
{
    QSqlQuery q(m_db);
    q.prepare(sql);
    for (const QVariant &a : args)
        q.addBindValue(a);
    return q.exec();
}

void History::reindex(qint64 id)
{
    QStringList parts;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT text FROM records WHERE id = ?"));
    q.addBindValue(id);
    if (!q.exec() || !q.next())
        return;
    parts << q.value(0).toString();
    q.prepare(QStringLiteral("SELECT text FROM versions WHERE record_id = ?"));
    q.addBindValue(id);
    q.exec();
    while (q.next())
        parts << q.value(0).toString();
    q.prepare(QStringLiteral("SELECT t.name FROM tags t JOIN record_tags rt ON rt.tag_id = t.id WHERE rt.record_id = ?"));
    q.addBindValue(id);
    q.exec();
    while (q.next())
        parts << q.value(0).toString();
    exec(QStringLiteral("UPDATE records SET search = ? WHERE id = ?"), {fold(parts.join(QLatin1Char('\n'))), id});
}

void History::reindexMissing()
{
    QSqlQuery q(m_db);
    QList<qint64> ids;
    if (q.exec(QStringLiteral("SELECT id FROM records WHERE search IS NULL")))
        while (q.next())
            ids << q.value(0).toLongLong();
    if (ids.isEmpty())
        return;
    m_db.transaction();
    for (qint64 id : ids)
        reindex(id);
    m_db.commit();
}

qint64 History::addRecord(const QString &source, const QString &text, const QString &language, qint64 durationMs)
{
    if (text.trimmed().isEmpty())
        return -1;
    const qint64 t = now();
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("INSERT INTO records(source, text, language, created_at, updated_at, duration_ms, search) VALUES (?, ?, ?, ?, ?, ?, ?)"));
    q.addBindValue(kSources.contains(source) ? source : QStringLiteral("text"));
    q.addBindValue(text);
    q.addBindValue(language);
    q.addBindValue(t);
    q.addBindValue(t);
    q.addBindValue(durationMs > 0 ? QVariant(durationMs) : QVariant());
    q.addBindValue(fold(text));
    if (!q.exec())
        return -1;
    emit changed();
    return q.lastInsertId().toLongLong();
}

bool History::appendToRecord(qint64 id, const QString &text, qint64 moreMs)
{
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT text FROM records WHERE id = ? AND archived_at IS NULL"));
    q.addBindValue(id);
    if (!q.exec() || !q.next())
        return false;
    const QString cur = q.value(0).toString();
    const QString glue = cur.isEmpty() ? QString() : QStringLiteral(" ");
    if (!exec(QStringLiteral("UPDATE records SET text = ?, updated_at = ?, duration_ms = COALESCE(duration_ms, 0) + ? WHERE id = ?"),
              {cur + glue + text.trimmed(), now(), moreMs, id}))
        return false;
    reindex(id);
    emit changed();
    return true;
}

bool History::setRecordText(qint64 id, const QString &text)
{
    if (!exec(QStringLiteral("UPDATE records SET text = ?, updated_at = ? WHERE id = ?"), {text, now(), id}))
        return false;
    reindex(id);
    emit changed();
    return true;
}

qint64 History::addVersion(qint64 recordId, const QString &kind, const QString &text, const QVariantMap &params)
{
    if (!kKinds.contains(kind) || text.trimmed().isEmpty())
        return -1;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("INSERT INTO versions(record_id, kind, text, params, created_at) "
                             "SELECT id, ?, ?, ?, ? FROM records WHERE id = ?"));
    q.addBindValue(kind);
    q.addBindValue(text);
    q.addBindValue(QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(params)).toJson(QJsonDocument::Compact)));
    q.addBindValue(now());
    q.addBindValue(recordId);
    if (!q.exec() || q.numRowsAffected() != 1)
        return -1;
    const qint64 vid = q.lastInsertId().toLongLong();
    exec(QStringLiteral("UPDATE records SET updated_at = ? WHERE id = ?"), {now(), recordId});
    reindex(recordId);
    emit changed();
    return vid;
}

void History::setFavorite(qint64 id, bool on)
{
    exec(QStringLiteral("UPDATE records SET favorite = ? WHERE id = ?"), {on ? 1 : 0, id});
    emit changed();
}

void History::setPinned(qint64 id, bool on)
{
    exec(QStringLiteral("UPDATE records SET pinned_at = ? WHERE id = ?"), {on ? QVariant(now()) : QVariant(), id});
    emit changed();
}

void History::archiveRecord(qint64 id)
{
    // Pinning ends when a record goes to the archive; a favourite stays one if it comes back.
    exec(QStringLiteral("UPDATE records SET archived_at = ?, pinned_at = NULL WHERE id = ?"), {now(), id});
    emit changed();
}

void History::archiveVersion(qint64 vid)
{
    exec(QStringLiteral("UPDATE versions SET archived_at = ? WHERE id = ?"), {now(), vid});
    emit changed();
}

void History::restoreRecord(qint64 id)
{
    exec(QStringLiteral("UPDATE records SET archived_at = NULL WHERE id = ?"), {id});
    exec(QStringLiteral("UPDATE versions SET archived_at = NULL WHERE record_id = ?"), {id});
    emit changed();
}

void History::restoreVersion(qint64 vid)
{
    // A version comes back together with its record if the record was archived too.
    exec(QStringLiteral("UPDATE versions SET archived_at = NULL WHERE id = ?"), {vid});
    exec(QStringLiteral("UPDATE records SET archived_at = NULL WHERE id = (SELECT record_id FROM versions WHERE id = ?)"), {vid});
    emit changed();
}

void History::deleteRecord(qint64 id)
{
    exec(QStringLiteral("DELETE FROM records WHERE id = ?"), {id});
    emit changed();
}

void History::deleteVersion(qint64 vid)
{
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT record_id FROM versions WHERE id = ?"));
    q.addBindValue(vid);
    const qint64 rid = q.exec() && q.next() ? q.value(0).toLongLong() : -1;
    exec(QStringLiteral("DELETE FROM versions WHERE id = ?"), {vid});
    if (rid >= 0)
        reindex(rid);
    emit changed();
}

void History::archiveMany(const QVariantList &items)
{
    m_db.transaction();
    const qint64 t = now();
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        if (m.contains(QStringLiteral("record")))
            exec(QStringLiteral("UPDATE records SET archived_at = ?, pinned_at = NULL WHERE id = ?"), {t, m.value(QStringLiteral("record"))});
        else if (m.contains(QStringLiteral("version")))
            exec(QStringLiteral("UPDATE versions SET archived_at = ? WHERE id = ?"), {t, m.value(QStringLiteral("version"))});
    }
    m_db.commit();
    emit changed();
}

QVariantList History::tags() const
{
    QVariantList out;
    QSqlQuery q(m_db);
    if (q.exec(QStringLiteral("SELECT t.id, t.name, t.color, (SELECT COUNT(*) FROM record_tags rt JOIN records r ON r.id = rt.record_id "
                              "WHERE rt.tag_id = t.id AND r.archived_at IS NULL) FROM tags t ORDER BY t.id")))
        while (q.next())
            out.append(QVariantMap{{QStringLiteral("id"), q.value(0).toLongLong()},
                                   {QStringLiteral("name"), q.value(1).toString()},
                                   {QStringLiteral("color"), q.value(2).toString()},
                                   {QStringLiteral("count"), q.value(3).toInt()}});
    return out;
}

QString History::createTag(const QString &rawName, const QString &color)
{
    const QString name = rawName.simplified();
    if (name.isEmpty())
        return tr("Enter a name.");
    if (name.size() > kMaxTagLength)
        return tr("A tag can be up to %1 characters.").arg(kMaxTagLength);
    if (tags().size() >= kMaxTags)
        return tr("There can be up to %1 tags. Delete one first.").arg(kMaxTags);
    for (const QVariant &t : tags())
        if (fold(t.toMap().value(QStringLiteral("name")).toString()) == fold(name))
            return tr("This tag already exists.");
    if (!exec(QStringLiteral("INSERT INTO tags(name, color) VALUES (?, ?)"), {name, kColors.contains(color) ? color : kColors.first()}))
        return tr("Could not save the tag.");
    emit tagsChanged();
    return {};
}

void History::deleteTag(qint64 tagId)
{
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT record_id FROM record_tags WHERE tag_id = ?"));
    q.addBindValue(tagId);
    QList<qint64> ids;
    if (q.exec())
        while (q.next())
            ids << q.value(0).toLongLong();
    exec(QStringLiteral("DELETE FROM tags WHERE id = ?"), {tagId});
    for (qint64 id : ids)
        reindex(id);
    emit tagsChanged();
    emit changed();
}

bool History::setRecordTags(qint64 recordId, const QVariantList &tagIds)
{
    if (tagIds.size() > kMaxTagsPerRecord)
        return false;
    m_db.transaction();
    exec(QStringLiteral("DELETE FROM record_tags WHERE record_id = ?"), {recordId});
    for (const QVariant &t : tagIds)
        exec(QStringLiteral("INSERT OR IGNORE INTO record_tags(record_id, tag_id) VALUES (?, ?)"), {recordId, t});
    m_db.commit();
    reindex(recordId);
    emit tagsChanged();
    emit changed();
    return true;
}

QVariantList History::versions(qint64 recordId, bool archived) const
{
    QVariantList out;
    QSqlQuery q(m_db);
    q.prepare(archived ? QStringLiteral("SELECT id, kind, text, params, created_at, archived_at FROM versions WHERE record_id = ? ORDER BY created_at, id")
                       : QStringLiteral("SELECT id, kind, text, params, created_at, archived_at FROM versions WHERE record_id = ? AND archived_at IS NULL ORDER BY created_at, id"));
    q.addBindValue(recordId);
    if (q.exec())
        while (q.next())
            out.append(versionRow(q));
    return out;
}

QVariantMap History::record(qint64 id) const
{
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT id, source, text, language, created_at, duration_ms, favorite, pinned_at, archived_at FROM records WHERE id = ?"));
    q.addBindValue(id);
    if (!q.exec() || !q.next())
        return {};
    QVariantMap m{{QStringLiteral("id"), q.value(0).toLongLong()},
                  {QStringLiteral("source"), q.value(1).toString()},
                  {QStringLiteral("text"), q.value(2).toString()},
                  {QStringLiteral("language"), q.value(3).toString()},
                  {QStringLiteral("created"), QDateTime::fromSecsSinceEpoch(q.value(4).toLongLong())},
                  {QStringLiteral("durationMs"), q.value(5).toLongLong()},
                  {QStringLiteral("favorite"), q.value(6).toBool()},
                  {QStringLiteral("pinned"), !q.value(7).isNull()},
                  {QStringLiteral("archived"), !q.value(8).isNull()}};
    QVariantList tl;
    QSqlQuery t(m_db);
    t.prepare(QStringLiteral("SELECT t.id, t.name, t.color FROM tags t JOIN record_tags rt ON rt.tag_id = t.id WHERE rt.record_id = ? ORDER BY t.id"));
    t.addBindValue(id);
    if (t.exec())
        while (t.next())
            tl.append(QVariantMap{{QStringLiteral("id"), t.value(0).toLongLong()}, {QStringLiteral("name"), t.value(1).toString()},
                                  {QStringLiteral("color"), t.value(2).toString()}});
    m.insert(QStringLiteral("tags"), tl);
    m.insert(QStringLiteral("versions"), versions(id, m.value(QStringLiteral("archived")).toBool()));
    return m;
}

static int countOf(const QSqlDatabase &db, const QString &sql)
{
    QSqlQuery q(db);
    return q.exec(sql) && q.next() ? q.value(0).toInt() : 0;
}

int History::activeCount() const
{
    return countOf(m_db, QStringLiteral("SELECT COUNT(*) FROM records WHERE archived_at IS NULL"));
}

int History::favoriteCount() const
{
    return countOf(m_db, QStringLiteral("SELECT COUNT(*) FROM records WHERE archived_at IS NULL AND favorite = 1"));
}

int History::archiveCount() const
{
    // Archived records plus archived versions of records that are still in the list.
    return countOf(m_db, QStringLiteral("SELECT (SELECT COUNT(*) FROM records WHERE archived_at IS NOT NULL) + "
                                        "(SELECT COUNT(*) FROM versions v JOIN records r ON r.id = v.record_id "
                                        " WHERE v.archived_at IS NOT NULL AND r.archived_at IS NULL)"));
}

QVariantMap History::typeCounts() const
{
    auto kind = [&](const char *k) {
        return countOf(m_db, QStringLiteral("SELECT COUNT(*) FROM records r WHERE r.archived_at IS NULL AND EXISTS "
                                            "(SELECT 1 FROM versions v WHERE v.record_id = r.id AND v.archived_at IS NULL AND v.kind = '%1')")
                                 .arg(QLatin1String(k)));
    };
    return {{QStringLiteral("all"), activeCount()},
            {QStringLiteral("voice"), countOf(m_db, QStringLiteral("SELECT COUNT(*) FROM records WHERE archived_at IS NULL AND source = 'voice'"))},
            {QStringLiteral("paraphrase"), kind("paraphrase")},
            {QStringLiteral("translate"), kind("translate")},
            {QStringLiteral("fix"), kind("fix")}};
}

int History::enforceLimits(int archiveDays)
{
    int moved = 0;
    const int over = activeCount() - kLimit;
    if (over > 0) {
        QSqlQuery q(m_db);
        q.prepare(QStringLiteral("UPDATE records SET archived_at = ? WHERE id IN (SELECT id FROM records WHERE archived_at IS NULL "
                                 "AND favorite = 0 AND pinned_at IS NULL ORDER BY created_at, id LIMIT ?)"));
        q.addBindValue(now());
        q.addBindValue(over);
        if (q.exec())
            moved = q.numRowsAffected();
    }
    if (archiveDays > 0) {
        const qint64 before = now() - qint64(archiveDays) * 86400;
        exec(QStringLiteral("DELETE FROM records WHERE archived_at IS NOT NULL AND archived_at < ?"), {before});
        exec(QStringLiteral("DELETE FROM versions WHERE archived_at IS NOT NULL AND archived_at < ?"), {before});
    }
    emit changed();
    return moved;
}

bool History::exportJson(const QString &path) const
{
    QJsonArray tags, records;
    QSqlQuery q(m_db);
    q.exec(QStringLiteral("SELECT id, name, color FROM tags ORDER BY id"));
    while (q.next())
        tags.append(QJsonObject{{QStringLiteral("id"), q.value(0).toLongLong()}, {QStringLiteral("name"), q.value(1).toString()},
                                {QStringLiteral("color"), q.value(2).toString()}});
    q.exec(QStringLiteral("SELECT id, source, text, language, created_at, updated_at, favorite, pinned_at, archived_at, duration_ms FROM records ORDER BY id"));
    while (q.next()) {
        const qint64 id = q.value(0).toLongLong();
        QJsonArray vs, ts;
        QSqlQuery v(m_db);
        v.prepare(QStringLiteral("SELECT kind, text, params, created_at, archived_at FROM versions WHERE record_id = ? ORDER BY id"));
        v.addBindValue(id);
        v.exec();
        while (v.next())
            vs.append(QJsonObject{{QStringLiteral("kind"), v.value(0).toString()}, {QStringLiteral("text"), v.value(1).toString()},
                                  {QStringLiteral("params"), QJsonDocument::fromJson(v.value(2).toByteArray()).object()},
                                  {QStringLiteral("created"), v.value(3).toLongLong()},
                                  {QStringLiteral("archived"), v.value(4).isNull() ? QJsonValue() : QJsonValue(v.value(4).toLongLong())}});
        QSqlQuery t(m_db);
        t.prepare(QStringLiteral("SELECT tag_id FROM record_tags WHERE record_id = ?"));
        t.addBindValue(id);
        t.exec();
        while (t.next())
            ts.append(t.value(0).toLongLong());
        auto opt = [](const QVariant &x) { return x.isNull() ? QJsonValue() : QJsonValue(x.toLongLong()); };
        records.append(QJsonObject{{QStringLiteral("source"), q.value(1).toString()}, {QStringLiteral("text"), q.value(2).toString()},
                                   {QStringLiteral("language"), q.value(3).toString()}, {QStringLiteral("created"), q.value(4).toLongLong()},
                                   {QStringLiteral("updated"), q.value(5).toLongLong()}, {QStringLiteral("favorite"), q.value(6).toBool()},
                                   {QStringLiteral("pinned"), opt(q.value(7))}, {QStringLiteral("archived"), opt(q.value(8))},
                                   {QStringLiteral("durationMs"), opt(q.value(9))},
                                   {QStringLiteral("tags"), ts}, {QStringLiteral("versions"), vs}});
    }
    const QJsonObject root{{QStringLiteral("format"), QStringLiteral("voicetotext-history")}, {QStringLiteral("version"), 1},
                           {QStringLiteral("exported"), QDateTime::currentDateTimeUtc().toString(Qt::ISODate)},
                           {QStringLiteral("tags"), tags}, {QStringLiteral("records"), records}};
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        return false;
    f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    return f.commit();
}

QString History::importJson(const QString &path, const QString &keepCurrentAs)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return tr("Could not open the file.");
    const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    if (root.value(QStringLiteral("format")).toString() != QLatin1String("voicetotext-history"))
        return tr("This is not a Voice to text backup.");
    if (!keepCurrentAs.isEmpty() && !exportJson(keepCurrentAs))
        return tr("Could not save the current history first, nothing was changed.");

    m_db.transaction();
    exec(QStringLiteral("DELETE FROM record_tags"));
    exec(QStringLiteral("DELETE FROM versions"));
    exec(QStringLiteral("DELETE FROM records"));
    exec(QStringLiteral("DELETE FROM tags"));
    QHash<qint64, qint64> tagMap;
    for (const QJsonValue &tv : root.value(QStringLiteral("tags")).toArray()) {
        const QJsonObject t = tv.toObject();
        QSqlQuery q(m_db);
        q.prepare(QStringLiteral("INSERT INTO tags(name, color) VALUES (?, ?)"));
        q.addBindValue(t.value(QStringLiteral("name")).toString().left(kMaxTagLength));
        q.addBindValue(t.value(QStringLiteral("color")).toString());
        if (q.exec())
            tagMap.insert(qint64(t.value(QStringLiteral("id")).toDouble()), q.lastInsertId().toLongLong());
    }
    auto opt = [](const QJsonValue &v) { return v.isNull() || v.isUndefined() ? QVariant() : QVariant(qint64(v.toDouble())); };
    for (const QJsonValue &rv : root.value(QStringLiteral("records")).toArray()) {
        const QJsonObject r = rv.toObject();
        QSqlQuery q(m_db);
        q.prepare(QStringLiteral("INSERT INTO records(source, text, language, created_at, updated_at, favorite, pinned_at, archived_at, duration_ms) "
                                 "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)"));
        const QString src = r.value(QStringLiteral("source")).toString();
        q.addBindValue(kSources.contains(src) ? src : QStringLiteral("text"));
        q.addBindValue(r.value(QStringLiteral("text")).toString());
        q.addBindValue(r.value(QStringLiteral("language")).toString());
        q.addBindValue(qint64(r.value(QStringLiteral("created")).toDouble()));
        q.addBindValue(qint64(r.value(QStringLiteral("updated")).toDouble()));
        q.addBindValue(r.value(QStringLiteral("favorite")).toBool() ? 1 : 0);
        q.addBindValue(opt(r.value(QStringLiteral("pinned"))));
        q.addBindValue(opt(r.value(QStringLiteral("archived"))));
        q.addBindValue(opt(r.value(QStringLiteral("durationMs"))));
        if (!q.exec()) {
            m_db.rollback();
            return tr("The backup is damaged: %1").arg(q.lastError().text());
        }
        const qint64 id = q.lastInsertId().toLongLong();
        for (const QJsonValue &vv : r.value(QStringLiteral("versions")).toArray()) {
            const QJsonObject v = vv.toObject();
            const QString kind = v.value(QStringLiteral("kind")).toString();
            if (!kKinds.contains(kind))
                continue;
            exec(QStringLiteral("INSERT INTO versions(record_id, kind, text, params, created_at, archived_at) VALUES (?, ?, ?, ?, ?, ?)"),
                 {id, kind, v.value(QStringLiteral("text")).toString(),
                  QString::fromUtf8(QJsonDocument(v.value(QStringLiteral("params")).toObject()).toJson(QJsonDocument::Compact)),
                  qint64(v.value(QStringLiteral("created")).toDouble()), opt(v.value(QStringLiteral("archived")))});
        }
        for (const QJsonValue &tv : r.value(QStringLiteral("tags")).toArray())
            if (tagMap.contains(qint64(tv.toDouble())))
                exec(QStringLiteral("INSERT OR IGNORE INTO record_tags(record_id, tag_id) VALUES (?, ?)"), {id, tagMap.value(qint64(tv.toDouble()))});
    }
    m_db.commit();
    reindexMissing();
    emit tagsChanged();
    emit changed();
    return {};
}

QString History::restoreUrl(const QUrl &url)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/backups");
    QDir().mkpath(dir);
    const QString keep = dir + QStringLiteral("/history-before-restore-%1.json")
                                   .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd-HHmmss")));
    return importJson(url.toLocalFile(), keep);
}
