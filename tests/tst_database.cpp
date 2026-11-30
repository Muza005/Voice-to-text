#include "infra/Database.h"

#include <QFile>
#include <QSqlQuery>
#include <QTemporaryDir>
#include <QTest>

class TstDatabase : public QObject
{
    Q_OBJECT
private slots:
    void freshFileGetsLatestSchema()
    {
        QTemporaryDir dir;
        Database db(dir.filePath("h.sqlite"), "t1");
        QVERIFY2(db.open(), qPrintable(db.error()));
        QCOMPARE(db.schemaVersion(), Database::latestVersion());
        QSqlQuery q(db.handle());
        QVERIFY(q.exec("SELECT count(*) FROM tags"));
        QVERIFY(q.next());
        QCOMPARE(q.value(0).toInt(), 5);
        // No backup for a brand new file.
        QVERIFY(!QFile::exists(Database::backupPath(db.filePath(), 0)));
    }

    void migrationBacksUpFirst()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath("h.sqlite");
        std::vector<Database::Migration> v1{{1, {"CREATE TABLE a(x INTEGER)", "INSERT INTO a VALUES (7)"}}};
        auto v2 = v1;
        v2.push_back({2, {"ALTER TABLE a ADD COLUMN y TEXT"}});
        {
            Database db(path, "t2a");
            QVERIFY(db.open(v1));
        }
        {
            Database db(path, "t2b");
            QVERIFY(db.open(v2));
            QCOMPARE(db.schemaVersion(), 2);
        }
        QVERIFY(QFile::exists(Database::backupPath(path, 1)));
    }

    void olderBuildRestoresBackup()
    {
        // Rollback (SPEC 9): version with schema 1 opens a file already moved to schema 2.
        QTemporaryDir dir;
        const QString path = dir.filePath("h.sqlite");
        std::vector<Database::Migration> v1{{1, {"CREATE TABLE a(x INTEGER)", "INSERT INTO a VALUES (7)"}}};
        auto v2 = v1;
        v2.push_back({2, {"ALTER TABLE a ADD COLUMN y TEXT"}});
        { Database db(path, "t3a"); QVERIFY(db.open(v1)); }
        { Database db(path, "t3b"); QVERIFY(db.open(v2)); }
        {
            Database db(path, "t3c");
            QVERIFY2(db.open(v1), qPrintable(db.error()));
            QCOMPARE(db.schemaVersion(), 1);
            QSqlQuery q(db.handle());
            QVERIFY(q.exec("SELECT x FROM a"));
            QVERIFY(q.next());
            QCOMPARE(q.value(0).toInt(), 7);
        }
        // The newer file is kept, not deleted.
        QVERIFY(QFile::exists(Database::backupPath(path, 2) + ".newer"));
    }

    void failedMigrationRollsBack()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath("h.sqlite");
        std::vector<Database::Migration> bad{{1, {"CREATE TABLE a(x INTEGER)", "THIS IS NOT SQL"}}};
        Database db(path, "t4");
        QVERIFY(!db.open(bad));
        QCOMPARE(db.schemaVersion(), 0);
    }
};

QTEST_GUILESS_MAIN(TstDatabase)
#include "tst_database.moc"
