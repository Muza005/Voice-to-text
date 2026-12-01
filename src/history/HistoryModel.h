#pragma once

#include <QAbstractListModel>
#include <QDate>
#include <QTimer>
#include <QVariantList>

class History;

// The list on the history screen with its filters (SPEC 6): tab, type, tags, period and search.
// Pinned records come first, then newest first. Reloads by itself when the history changes.
class HistoryModel : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString tab READ tab WRITE setTab NOTIFY filterChanged)            // all, fav, archive
    Q_PROPERTY(QString type READ type WRITE setType NOTIFY filterChanged)         // all, voice, paraphrase, translate, fix
    Q_PROPERTY(QVariantList tagIds READ tagIds WRITE setTagIds NOTIFY filterChanged)
    Q_PROPERTY(QString search READ search WRITE setSearch NOTIFY filterChanged)
    Q_PROPERTY(QDate from READ from WRITE setFrom NOTIFY filterChanged)
    Q_PROPERTY(QDate to READ to WRITE setTo NOTIFY filterChanged)
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)
    Q_PROPERTY(bool filtered READ filtered NOTIFY filterChanged)

public:
    enum Role {
        IdRole = Qt::UserRole + 1, SourceRole, TextRole, CreatedRole, DurationRole, FavoriteRole, PinnedRole,
        ArchivedRole, TagsRole, VersionCountRole, ArchivedVersionsRole, ArchivedAtRole, DayRole
    };

    explicit HistoryModel(History *history, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString tab() const { return m_tab; }
    QString type() const { return m_type; }
    QVariantList tagIds() const { return m_tagIds; }
    QString search() const { return m_search; }
    QDate from() const { return m_from; }
    QDate to() const { return m_to; }
    bool filtered() const;

    void setTab(const QString &v);
    void setType(const QString &v);
    void setTagIds(const QVariantList &v);
    void setSearch(const QString &v);
    void setFrom(const QDate &v);
    void setTo(const QDate &v);
    Q_INVOKABLE void clearFilters();
    Q_INVOKABLE void reload();
    // How long the last reload took, for the 10 000-record test.
    qint64 lastReloadMs() const { return m_lastMs; }

signals:
    void filterChanged();
    void countChanged();

private:
    struct Row {
        qint64 id;
        QString source;
        QString text;
        qint64 created;
        qint64 durationMs;
        bool favorite;
        bool pinned;
        bool archived;
        int versions;
        int archivedVersions;
        qint64 archivedAt;
        QVariantList tags;
    };
    void schedule();

    History *m_history;
    QList<Row> m_rows;
    QString m_tab = QStringLiteral("all");
    QString m_type = QStringLiteral("all");
    QVariantList m_tagIds;
    QString m_search;
    QDate m_from, m_to;
    QTimer m_reload;
    qint64 m_lastMs = 0;
};
