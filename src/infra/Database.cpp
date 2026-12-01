#include "Database.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>

const std::vector<Database::Migration> &Database::migrations()
{
    static const std::vector<Migration> list{
        {1,
         {
             // A record is the original dictation or text; versions are paraphrase, translation,
             // correction and manual edits of it.
             "CREATE TABLE records ("
             " id INTEGER PRIMARY KEY,"
             " source TEXT NOT NULL CHECK (source IN ('voice','text','file')),"
             " text TEXT NOT NULL,"
             " language TEXT,"
             " created_at INTEGER NOT NULL,"
             " updated_at INTEGER NOT NULL,"
             " favorite INTEGER NOT NULL DEFAULT 0,"
             " pinned_at INTEGER,"
             " archived_at INTEGER)",
             "CREATE TABLE versions ("
             " id INTEGER PRIMARY KEY,"
             " record_id INTEGER NOT NULL REFERENCES records(id) ON DELETE CASCADE,"
             " kind TEXT NOT NULL CHECK (kind IN ('paraphrase','translate','fix','edit')),"
             " text TEXT NOT NULL,"
             " params TEXT,"
             " created_at INTEGER NOT NULL,"
             " archived_at INTEGER)",
             "CREATE TABLE tags ("
             " id INTEGER PRIMARY KEY,"
             " name TEXT NOT NULL UNIQUE CHECK (length(name) <= 20),"
             " color TEXT NOT NULL)",
             "CREATE TABLE record_tags ("
             " record_id INTEGER NOT NULL REFERENCES records(id) ON DELETE CASCADE,"
             " tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,"
             " PRIMARY KEY (record_id, tag_id))",
             // Approximate spending, counted from OpenAI answers (SPEC 3, 8).
             "CREATE TABLE usage ("
             " id INTEGER PRIMARY KEY,"
             " at INTEGER NOT NULL,"
             " kind TEXT NOT NULL CHECK (kind IN ('voice','paraphrase','translate','fix')),"
             " model TEXT NOT NULL,"
             " units REAL NOT NULL,"
             " cost_usd REAL NOT NULL)",
             "CREATE INDEX records_created ON records(created_at DESC)",
             "CREATE INDEX records_archived ON records(archived_at)",
             "CREATE INDEX versions_record ON versions(record_id)",
             "CREATE INDEX usage_at ON usage(at)",
             "INSERT INTO tags(name, color) VALUES"
             " ('Идеи','amber'),('Промпты','indigo'),('Учёба','teal'),('Работа','coral'),('Главное','plum')",
         }},
        {2,
         {
             // Stage 4. search: record text, version texts and tag names in Unicode case-folded form,
             // filled by History (SQLite's lower() knows only ASCII, and Cyrillic must match too).
             "ALTER TABLE records ADD COLUMN search TEXT",
             "ALTER TABLE records ADD COLUMN duration_ms INTEGER",
             "CREATE INDEX records_pinned ON records(pinned_at)",
             "CREATE INDEX records_favorite ON records(favorite)",
             "CREATE INDEX versions_archived ON versions(archived_at)",
             // Tag colours from the tag component palette (design/components/tag-fold.md).
             "UPDATE tags SET color = 'pink' WHERE name = 'Промпты'",
             "UPDATE tags SET color = 'green' WHERE name = 'Учёба'",
             "UPDATE tags SET color = 'indigo' WHERE name = 'Работа'",
             "UPDATE tags SET color = 'red' WHERE name = 'Главное'",
         }},
    };
    return list;
}

Database::Database(QString filePath, QString connectionName)
    : m_path(std::move(filePath))
    , m_conn(std::move(connectionName))
{
}

Database::~Database()
{
    {
        QSqlDatabase db = QSqlDatabase::database(m_conn, false);
        if (db.isValid())
            db.close();
    }
    QSqlDatabase::removeDatabase(m_conn);
}

QSqlDatabase Database::handle() const
{
    return QSqlDatabase::database(m_conn, false);
}

QString Database::defaultFilePath()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/history.sqlite");
}

QString Database::backupPath(const QString &filePath, int version)
{
    return filePath + QStringLiteral(".schema-%1.bak").arg(version);
}

int Database::latestVersion(const std::vector<Migration> &list)
{
    int v = 0;
    for (const auto &m : list)
        v = std::max(v, m.version);
    return v;
}

int Database::schemaVersion() const
{
    QSqlQuery q(handle());
    if (!q.exec(QStringLiteral("PRAGMA user_version")) || !q.next())
        return -1;
    return q.value(0).toInt();
}

bool Database::open(const std::vector<Migration> &list)
{
    {
        QSqlDatabase db = QSqlDatabase::contains(m_conn) ? QSqlDatabase::database(m_conn, false)
                                                         : QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), m_conn);
        db.setDatabaseName(m_path);
        if (!db.open()) {
            m_error = db.lastError().text();
            return false;
        }
        QSqlQuery q(db);
        q.exec(QStringLiteral("PRAGMA foreign_keys = ON"));
        q.exec(QStringLiteral("PRAGMA journal_mode = WAL"));
    }

    const int fileVersion = schemaVersion();
    const int buildVersion = latestVersion(list);
    if (fileVersion > buildVersion)
        return restoreForOlderBuild(fileVersion, buildVersion) && open(list);
    return migrate(list);
}

bool Database::restoreForOlderBuild(int fileVersion, int buildVersion)
{
    // The newest backup this build can read is the one taken when leaving buildVersion.
    const QString backup = backupPath(m_path, buildVersion);
    handle().close();
    if (!QFileInfo::exists(backup)) {
        m_error = QStringLiteral("History was saved by a newer version (schema %1) and no backup for schema %2 exists")
                      .arg(fileVersion)
                      .arg(buildVersion);
        return false;
    }
    // Keep the newer file next to it: going forward again must not lose what was written there.
    const QString newer = backupPath(m_path, fileVersion) + QStringLiteral(".newer");
    QFile::remove(newer);
    QFile::remove(m_path + QStringLiteral("-wal"));
    QFile::remove(m_path + QStringLiteral("-shm"));
    if (!QFile::rename(m_path, newer) || !QFile::copy(backup, m_path)) {
        m_error = QStringLiteral("Could not restore the history backup");
        return false;
    }
    return true;
}

bool Database::migrate(const std::vector<Migration> &list)
{
    int current = schemaVersion();
    if (current < 0) {
        m_error = QStringLiteral("Could not read schema version");
        return false;
    }
    for (const auto &m : list) {
        if (m.version <= current)
            continue;
        QSqlDatabase db = handle();
        if (current > 0) {
            QSqlQuery(db).exec(QStringLiteral("PRAGMA wal_checkpoint(TRUNCATE)"));
            const QString backup = backupPath(m_path, current);
            QFile::remove(backup);
            if (!QFile::copy(m_path, backup)) {
                m_error = QStringLiteral("Could not back up history before migration to schema %1").arg(m.version);
                return false;
            }
        }
        if (!db.transaction()) {
            m_error = db.lastError().text();
            return false;
        }
        QSqlQuery q(db);
        for (const QString &sql : m.statements) {
            if (!q.exec(sql)) {
                m_error = QStringLiteral("Migration %1 failed: %2").arg(m.version).arg(q.lastError().text());
                db.rollback();
                return false;
            }
        }
        if (!q.exec(QStringLiteral("PRAGMA user_version = %1").arg(m.version)) || !db.commit()) {
            m_error = db.lastError().text();
            db.rollback();
            return false;
        }
        current = m.version;
    }
    return true;
}
