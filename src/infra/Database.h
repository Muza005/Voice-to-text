#pragma once

#include <QSqlDatabase>
#include <QString>
#include <QStringList>
#include <functional>
#include <vector>

// The history database. Schemas are numbered and only move forward. Before every migration the
// file is copied as "<name>.schema-<old>.bak", so a rollback to an older app version can put the
// copy back (SPEC 9 and 11).
class Database
{
public:
    struct Migration {
        int version;
        QStringList statements;
    };

    static const std::vector<Migration> &migrations();

    explicit Database(QString filePath, QString connectionName = QStringLiteral("vt-main"));
    ~Database();

    // Opens the file and runs pending migrations. Returns false and fills error() on failure.
    bool open(const std::vector<Migration> &list = migrations());
    int schemaVersion() const;
    QString error() const { return m_error; }
    QString filePath() const { return m_path; }
    QSqlDatabase handle() const;

    // If the file is newer than this build understands, an older backup is restored when it exists.
    static int latestVersion(const std::vector<Migration> &list = migrations());

    static QString defaultFilePath();
    static QString backupPath(const QString &filePath, int version);

private:
    bool migrate(const std::vector<Migration> &list);
    bool restoreForOlderBuild(int fileVersion, int buildVersion);

    QString m_path;
    QString m_conn;
    QString m_error;
};
