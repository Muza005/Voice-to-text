#include "infra/Store.h"

#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSqlError>
#include <QSqlQuery>

Store::Store(QSqlDatabase db, QObject *parent)
    : QObject(parent)
    , m_db(std::move(db))
{
}

void Store::logUsage(const QString &kind, const QString &model, double units, double costUsd)
{
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("INSERT INTO usage(at, kind, model, units, cost_usd) VALUES (?, ?, ?, ?, ?)"));
    q.addBindValue(QDateTime::currentSecsSinceEpoch());
    q.addBindValue(kind);
    q.addBindValue(model);
    q.addBindValue(units);
    q.addBindValue(costUsd);
    if (q.exec())
        emit spentChanged();
}

double Store::spentUsd() const
{
    QSqlQuery q(m_db);
    if (q.exec(QStringLiteral("SELECT COALESCE(SUM(cost_usd), 0) FROM usage")) && q.next())
        return q.value(0).toDouble();
    return 0;
}

qint64 Store::saveResult(const QString &source, const QString &sourceKind, const QString &result, const QVariantMap &params)
{
    static const QStringList kinds{QStringLiteral("voice"), QStringLiteral("text"), QStringLiteral("file")};
    static const QStringList versionKinds{QStringLiteral("paraphrase"), QStringLiteral("translate"), QStringLiteral("fix")};
    const QString mode = params.value(QStringLiteral("mode")).toString();
    if (source.trimmed().isEmpty() || result.trimmed().isEmpty() || !versionKinds.contains(mode))
        return -1;
    const qint64 now = QDateTime::currentSecsSinceEpoch();
    m_db.transaction();
    QSqlQuery r(m_db);
    r.prepare(QStringLiteral("INSERT INTO records(source, text, language, created_at, updated_at) VALUES (?, ?, ?, ?, ?)"));
    r.addBindValue(kinds.contains(sourceKind) ? sourceKind : QStringLiteral("text"));
    r.addBindValue(source);
    r.addBindValue(params.value(QStringLiteral("sourceLanguage")).toString());
    r.addBindValue(now);
    r.addBindValue(now);
    if (!r.exec()) {
        m_db.rollback();
        return -1;
    }
    const qint64 id = r.lastInsertId().toLongLong();
    QSqlQuery v(m_db);
    v.prepare(QStringLiteral("INSERT INTO versions(record_id, kind, text, params, created_at) VALUES (?, ?, ?, ?, ?)"));
    v.addBindValue(id);
    v.addBindValue(mode);
    v.addBindValue(result);
    v.addBindValue(QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(params)).toJson(QJsonDocument::Compact)));
    v.addBindValue(now);
    if (!v.exec()) {
        m_db.rollback();
        return -1;
    }
    m_db.commit();
    return id;
}

QVariantMap Store::breakdown(int days) const
{
    QVariantMap out;
    QSqlQuery q(m_db);
    double total = 0;
    QVariantList parts;
    for (const char *k : {"voice", "paraphrase", "translate", "fix"}) {
        q.prepare(QStringLiteral("SELECT COALESCE(SUM(cost_usd), 0), COALESCE(SUM(units), 0), COUNT(*) FROM usage WHERE kind = ?"));
        q.addBindValue(QString::fromLatin1(k));
        double cost = 0, units = 0;
        int count = 0;
        if (q.exec() && q.next()) {
            cost = q.value(0).toDouble();
            units = q.value(1).toDouble();
            count = q.value(2).toInt();
        }
        total += cost;
        parts.append(QVariantMap{{QStringLiteral("kind"), QString::fromLatin1(k)}, {QStringLiteral("cost"), cost},
                                 {QStringLiteral("units"), units}, {QStringLiteral("count"), count}});
    }
    out.insert(QStringLiteral("total"), total);
    out.insert(QStringLiteral("parts"), parts);
    if (q.exec(QStringLiteral("SELECT MIN(at) FROM usage")) && q.next() && !q.value(0).isNull())
        out.insert(QStringLiteral("since"), QDateTime::fromSecsSinceEpoch(q.value(0).toLongLong()));

    // Per local day, oldest first.
    const QDate today = QDate::currentDate();
    QVariantList list;
    for (int i = days - 1; i >= 0; --i) {
        const QDate d = today.addDays(-i);
        const qint64 from = QDateTime(d, QTime(0, 0)).toSecsSinceEpoch();
        const qint64 to = QDateTime(d.addDays(1), QTime(0, 0)).toSecsSinceEpoch();
        QVariantMap day{{QStringLiteral("date"), d}};
        q.prepare(QStringLiteral("SELECT kind, SUM(cost_usd) FROM usage WHERE at >= ? AND at < ? GROUP BY kind"));
        q.addBindValue(from);
        q.addBindValue(to);
        if (q.exec())
            while (q.next())
                day.insert(q.value(0).toString(), q.value(1).toDouble());
        list.append(day);
    }
    out.insert(QStringLiteral("days"), list);
    return out;
}
