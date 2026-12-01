#include "history/HistoryModel.h"
#include "history/History.h"

#include <QDateTime>
#include <QElapsedTimer>
#include <QSqlQuery>

HistoryModel::HistoryModel(History *history, QObject *parent)
    : QAbstractListModel(parent)
    , m_history(history)
{
    // Many changes in a row (selection, import) reload once.
    m_reload.setSingleShot(true);
    m_reload.setInterval(0);
    connect(&m_reload, &QTimer::timeout, this, &HistoryModel::reload);
    connect(history, &History::changed, this, &HistoryModel::schedule);
    connect(history, &History::tagsChanged, this, &HistoryModel::schedule);
    reload();
}

void HistoryModel::schedule()
{
    m_reload.start();
}

bool HistoryModel::filtered() const
{
    return m_type != QLatin1String("all") || !m_tagIds.isEmpty() || !m_search.trimmed().isEmpty() || m_from.isValid() || m_to.isValid();
}

void HistoryModel::setTab(const QString &v) { if (m_tab != v) { m_tab = v; emit filterChanged(); schedule(); } }
void HistoryModel::setType(const QString &v) { if (m_type != v) { m_type = v; emit filterChanged(); schedule(); } }
void HistoryModel::setTagIds(const QVariantList &v) { if (m_tagIds != v) { m_tagIds = v; emit filterChanged(); schedule(); } }
void HistoryModel::setSearch(const QString &v) { if (m_search != v) { m_search = v; emit filterChanged(); schedule(); } }
void HistoryModel::setFrom(const QDate &v) { if (m_from != v) { m_from = v; emit filterChanged(); schedule(); } }
void HistoryModel::setTo(const QDate &v) { if (m_to != v) { m_to = v; emit filterChanged(); schedule(); } }

void HistoryModel::clearFilters()
{
    m_type = QStringLiteral("all");
    m_tagIds.clear();
    m_search.clear();
    m_from = m_to = QDate();
    emit filterChanged();
    schedule();
}

void HistoryModel::reload()
{
    QElapsedTimer timer;
    timer.start();
    const QSqlDatabase db = m_history->db();
    QStringList where;
    QVariantList args;
    const bool archive = m_tab == QLatin1String("archive");
    if (archive) {
        where << QStringLiteral("(r.archived_at IS NOT NULL OR EXISTS (SELECT 1 FROM versions v WHERE v.record_id = r.id AND v.archived_at IS NOT NULL))");
    } else {
        where << QStringLiteral("r.archived_at IS NULL");
        if (m_tab == QLatin1String("fav"))
            where << QStringLiteral("r.favorite = 1");
    }
    if (m_type == QLatin1String("voice")) {
        where << QStringLiteral("r.source = 'voice'");
    } else if (m_type != QLatin1String("all")) {
        where << QStringLiteral("EXISTS (SELECT 1 FROM versions v WHERE v.record_id = r.id AND v.kind = ?%1)")
                     .arg(archive ? QString() : QStringLiteral(" AND v.archived_at IS NULL"));
        args << m_type;
    }
    for (const QVariant &t : std::as_const(m_tagIds)) {
        where << QStringLiteral("EXISTS (SELECT 1 FROM record_tags rt WHERE rt.record_id = r.id AND rt.tag_id = ?)");
        args << t;
    }
    // Every word of the search must be found, in any order, in the text, versions or tags.
    const QStringList words = History::fold(m_search).split(QLatin1Char(' '), Qt::SkipEmptyParts);
    for (QString w : words) {
        w.replace(QLatin1Char('\\'), QStringLiteral("\\\\")).replace(QLatin1Char('%'), QStringLiteral("\\%")).replace(QLatin1Char('_'), QStringLiteral("\\_"));
        where << QStringLiteral("r.search LIKE ? ESCAPE '\\'");
        args << QStringLiteral("%") + w + QStringLiteral("%");
    }
    if (m_from.isValid()) {
        where << QStringLiteral("r.created_at >= ?");
        args << QDateTime(m_from, QTime(0, 0)).toSecsSinceEpoch();
    }
    if (m_to.isValid()) {
        where << QStringLiteral("r.created_at < ?");
        args << QDateTime(m_to.addDays(1), QTime(0, 0)).toSecsSinceEpoch();
    }

    const QString sql = QStringLiteral(
        "SELECT r.id, r.source, substr(r.text, 1, 600), r.created_at, COALESCE(r.duration_ms, 0), r.favorite, r.pinned_at IS NOT NULL, "
        " r.archived_at IS NOT NULL, "
        " (SELECT COUNT(*) FROM versions v WHERE v.record_id = r.id AND v.archived_at IS NULL), "
        " (SELECT COUNT(*) FROM versions v WHERE v.record_id = r.id AND v.archived_at IS NOT NULL), "
        " COALESCE(r.archived_at, (SELECT MIN(v.archived_at) FROM versions v WHERE v.record_id = r.id AND v.archived_at IS NOT NULL), 0) "
        "FROM records r WHERE %1 "
        "ORDER BY %2 r.created_at DESC, r.id DESC")
        .arg(where.join(QStringLiteral(" AND ")),
             archive ? QString() : QStringLiteral("(r.pinned_at IS NULL), r.pinned_at DESC,"));

    QList<Row> rows;
    QSqlQuery q(db);
    q.setForwardOnly(true);
    q.prepare(sql);
    for (const QVariant &a : std::as_const(args))
        q.addBindValue(a);
    if (q.exec()) {
        while (q.next())
            rows.append({q.value(0).toLongLong(), q.value(1).toString(), q.value(2).toString(), q.value(3).toLongLong(),
                         q.value(4).toLongLong(), q.value(5).toBool(), q.value(6).toBool(), q.value(7).toBool(),
                         q.value(8).toInt(), q.value(9).toInt(), q.value(10).toLongLong(), {}});
    }
    // Tags for all shown records in one pass.
    QHash<qint64, QVariantList> tags;
    QSqlQuery t(db);
    t.setForwardOnly(true);
    if (t.exec(QStringLiteral("SELECT rt.record_id, tg.id, tg.name, tg.color FROM record_tags rt JOIN tags tg ON tg.id = rt.tag_id ORDER BY tg.id")))
        while (t.next())
            tags[t.value(0).toLongLong()].append(QVariantMap{{QStringLiteral("id"), t.value(1).toLongLong()},
                                                              {QStringLiteral("name"), t.value(2).toString()},
                                                              {QStringLiteral("color"), t.value(3).toString()}});
    for (Row &r : rows)
        r.tags = tags.value(r.id);

    const int before = int(m_rows.size());
    beginResetModel();
    m_rows = std::move(rows);
    endResetModel();
    m_lastMs = timer.elapsed();
    if (before != m_rows.size())
        emit countChanged();
}

int HistoryModel::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : int(m_rows.size());
}

QVariant HistoryModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size())
        return {};
    const Row &r = m_rows.at(index.row());
    switch (role) {
    case IdRole: return r.id;
    case SourceRole: return r.source;
    case TextRole: return r.text;
    case CreatedRole: return QDateTime::fromSecsSinceEpoch(r.created);
    case DurationRole: return r.durationMs;
    case FavoriteRole: return r.favorite;
    case PinnedRole: return r.pinned;
    case ArchivedRole: return r.archived;
    case TagsRole: return r.tags;
    case VersionCountRole: return r.versions;
    case ArchivedVersionsRole: return r.archivedVersions;
    case ArchivedAtRole: return r.archivedAt ? QDateTime::fromSecsSinceEpoch(r.archivedAt) : QDateTime();
    // Section key for the list: pinned records together, the rest by local day.
    case DayRole: return r.pinned && m_tab != QLatin1String("archive") ? QStringLiteral("pinned")
                                                                       : QDateTime::fromSecsSinceEpoch(r.created).date().toString(Qt::ISODate);
    default: return {};
    }
}

QHash<int, QByteArray> HistoryModel::roleNames() const
{
    return {{IdRole, "recordId"}, {SourceRole, "source"}, {TextRole, "text"}, {CreatedRole, "created"},
            {DurationRole, "durationMs"}, {FavoriteRole, "favorite"}, {PinnedRole, "pinned"}, {ArchivedRole, "archived"},
            {TagsRole, "tags"}, {VersionCountRole, "versionCount"}, {ArchivedVersionsRole, "archivedVersions"},
            {ArchivedAtRole, "archivedAt"}, {DayRole, "day"}};
}
