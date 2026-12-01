#pragma once

#include <QObject>
#include <QSqlDatabase>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

// The history (SPEC 6): records (a dictation, a typed text or an audio file) and their versions
// (paraphrase, translation, fix, manual edit). Everything the window and the list need, on SQLite.
//
// Deleting in "Записи" and "Избранное" moves to the archive; only the archive deletes for good.
// At most 10 000 records stay outside the archive: the oldest go there, except pinned and favourite.
// The archive empties itself after the configured number of days.
class History : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int activeCount READ activeCount NOTIFY changed)
    Q_PROPERTY(int favoriteCount READ favoriteCount NOTIFY changed)
    Q_PROPERTY(int archiveCount READ archiveCount NOTIFY changed)
    Q_PROPERTY(QVariantList tags READ tags NOTIFY tagsChanged)

public:
    static constexpr int kLimit = 10000;
    static constexpr int kMaxTags = 20;
    static constexpr int kMaxTagsPerRecord = 5;
    static constexpr int kMaxTagLength = 20;

    explicit History(QSqlDatabase db, QObject *parent = nullptr);
    QSqlDatabase db() const { return m_db; }

    // Records and versions. source: "voice", "text" or "file". Return the new id or -1.
    Q_INVOKABLE qint64 addRecord(const QString &source, const QString &text, const QString &language = {}, qint64 durationMs = 0);
    // Repeated dictation into the same field adds to the same record (SPEC 5).
    Q_INVOKABLE bool appendToRecord(qint64 id, const QString &text, qint64 moreDurationMs = 0);
    Q_INVOKABLE bool setRecordText(qint64 id, const QString &text);
    // kind: "paraphrase", "translate", "fix" or "edit"; params as JSON-able map.
    Q_INVOKABLE qint64 addVersion(qint64 recordId, const QString &kind, const QString &text, const QVariantMap &params = {});

    Q_INVOKABLE void setFavorite(qint64 id, bool on);
    Q_INVOKABLE void setPinned(qint64 id, bool on);

    Q_INVOKABLE void archiveRecord(qint64 id);
    Q_INVOKABLE void archiveVersion(qint64 versionId);
    Q_INVOKABLE void restoreRecord(qint64 id);
    Q_INVOKABLE void restoreVersion(qint64 versionId);
    Q_INVOKABLE void deleteRecord(qint64 id);         // for good, from the archive
    Q_INVOKABLE void deleteVersion(qint64 versionId); // for good, from the archive
    // Several at once from the selection mode: [{record: id}] or [{version: id}].
    Q_INVOKABLE void archiveMany(const QVariantList &items);

    // Tags: up to 20 in total, 20 characters each, up to 5 on a record.
    QVariantList tags() const;
    Q_INVOKABLE QString createTag(const QString &name, const QString &color); // empty or an error text
    Q_INVOKABLE void deleteTag(qint64 tagId);
    Q_INVOKABLE bool setRecordTags(qint64 recordId, const QVariantList &tagIds);

    // A record with everything for the detail view and the expanded card:
    // {id, source, text, language, created, durationMs, favorite, pinned, archived, tags[], versions[]}.
    Q_INVOKABLE QVariantMap record(qint64 id) const;
    Q_INVOKABLE QVariantList versions(qint64 recordId, bool archived = false) const;

    int activeCount() const;
    int favoriteCount() const;
    int archiveCount() const;
    // Records per kind for the side filter: {all, voice, paraphrase, translate, fix}.
    Q_INVOKABLE QVariantMap typeCounts() const;

    // Moves the oldest beyond 10 000 to the archive and deletes archive entries older than `days`
    // (0 = never). Returns how many records were archived.
    Q_INVOKABLE int enforceLimits(int archiveDays);

    // Backup (SPEC 6): one JSON file with records, versions, tags, favourites and the archive.
    Q_INVOKABLE bool exportJson(const QString &path) const;
    // Saves the current history next to `keepCurrentAs` first, then replaces it with the file.
    Q_INVOKABLE QString importJson(const QString &path, const QString &keepCurrentAs); // empty or an error
    Q_INVOKABLE QString exportUrl(const QUrl &url) const { return exportJson(url.toLocalFile()) ? QString() : tr("Could not write the file."); }
    // Restores from a file the user picked, keeping the current history in the app data folder.
    Q_INVOKABLE QString restoreUrl(const QUrl &url);

    // Case-folded text for searching, shared with the list model.
    static QString fold(const QString &s);
    void reindex(qint64 recordId);
    void reindexMissing();

signals:
    void changed();
    void tagsChanged();

private:
    bool exec(const QString &sql, const QVariantList &args = {}) const;
    qint64 now() const;

    QSqlDatabase m_db;
};
