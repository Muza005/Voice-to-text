#pragma once

#include <QObject>
#include <QSqlDatabase>
#include <QVariantMap>

// Writes to the history database: what was spent (SPEC 3, 8) and results saved by the user.
// The history screen itself comes in stage 4.
class Store : public QObject
{
    Q_OBJECT
    Q_PROPERTY(double spentUsd READ spentUsd NOTIFY spentChanged)
public:
    explicit Store(QSqlDatabase db, QObject *parent = nullptr);

    void logUsage(const QString &kind, const QString &model, double units, double costUsd);
    double spentUsd() const;
    // For Settings > Usage: {total, since, parts: [{kind, cost, units, count}],
    // days: [{date, voice, paraphrase, translate, fix}] for the last `days` days}.
    Q_INVOKABLE QVariantMap breakdown(int days = 14) const;

    // Saves the source text and the result as a record with one version. Returns the record id or -1.
    Q_INVOKABLE qint64 saveResult(const QString &source, const QString &sourceKind, const QString &result,
                                  const QVariantMap &params);

signals:
    void spentChanged();

private:
    QSqlDatabase m_db;
};
