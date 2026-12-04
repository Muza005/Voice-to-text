#include "files/FileBrowser.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

namespace {
void touch(const QString &path, int bytes = 0)
{
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(QByteArray(bytes, 'x'));
}
} // namespace

class TstFiles : public QObject
{
    Q_OBJECT
private slots:
    void entriesFoldersFirstHiddenSkipped()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        QDir(r).mkpath("b-folder/inner");
        QDir(r).mkpath("A-empty");
        touch(r + "/z.json", 24);
        touch(r + "/c.m4a", 10);
#ifndef Q_OS_WIN
        touch(r + "/.hidden");   // a dot file is hidden on Linux only (Windows uses an attribute)
#endif
        FileBrowser fb(tmp.filePath("state.ini"));
        // state.ini does not exist yet, so the listing is just these
        const QVariantList e = fb.entries(r);
        QCOMPARE(e.size(), 4);
        QCOMPARE(e[0].toMap()["name"].toString(), QString("A-empty"));
        QVERIFY(e[0].toMap()["dir"].toBool());
        QVERIFY(e[0].toMap()["empty"].toBool());
        QCOMPARE(e[1].toMap()["name"].toString(), QString("b-folder"));
        QVERIFY(!e[1].toMap()["empty"].toBool());
        QCOMPARE(e[2].toMap()["name"].toString(), QString("c.m4a"));
        QCOMPARE(e[3].toMap()["size"].toDouble(), 24.0);
        QVERIFY(e[3].toMap()["modified"].toDouble() > 0);
        QVERIFY(fb.entries(r + "/missing").isEmpty());
    }

    void resolveAndCrumbs()
    {
        FileBrowser fb;
        const QString h = fb.home();
        QCOMPARE(fb.resolve("~"), h);
        QCOMPARE(fb.resolve("~/Desktop/"), h + "/Desktop");
        QCOMPARE(fb.resolve("  ~/a/../b  "), h + "/b");
        QVERIFY(fb.resolve("").isEmpty());
        const QVariantList c = fb.crumbs(h + "/Desktop/x");
        QCOMPARE(c.size(), 3);
        QCOMPARE(c[0].toMap()["path"].toString(), h);
        QCOMPARE(c[1].toMap()["label"].toString(), QString("Desktop"));
        QCOMPARE(c[2].toMap()["path"].toString(), h + "/Desktop/x");
#ifndef Q_OS_WIN
        const QVariantList root = fb.crumbs("/usr/share");
        QCOMPARE(root.size(), 3);
        QCOMPARE(root[0].toMap()["label"].toString(), QString("/"));
        QCOMPARE(root[2].toMap()["path"].toString(), QString("/usr/share"));
        QCOMPARE(fb.parentOf("/usr/share"), QString("/usr"));
        QVERIFY(fb.parentOf("/").isEmpty());
#endif
    }

    void completeOnlyNextLevel()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        for (const char *d : {"Desktop", "Documents", "Downloads", "Music", "Desktop/venv"})
            QDir(r).mkpath(d);
        touch(r + "/Doc.txt");
        FileBrowser fb(tmp.filePath("state.ini"));
        QStringList got = fb.complete(r + "/D");
        QCOMPARE(got.size(), 3);
        QCOMPARE(got[0], fb.displayPath(r + "/Desktop"));
        QCOMPARE(fb.complete(r + "/d").size(), 3);   // case does not matter
        QCOMPARE(fb.complete(r + "/Desktop/"), QStringList{fb.displayPath(r + "/Desktop/venv")});
        QVERIFY(fb.complete(r + "/Music").isEmpty()); // the folder itself is not offered
        QVERIFY(fb.complete(r + "/nothing/").isEmpty());
    }

    void recentKeepsOrderAndFilters()
    {
        QTemporaryDir tmp;
        const QString r = tmp.path();
        touch(r + "/a.json");
        touch(r + "/b.mp3");
        touch(r + "/c.json");
        FileBrowser fb(tmp.filePath("state.ini"));
        fb.remember(r + "/a.json");
        fb.remember(r + "/b.mp3");
        fb.remember(r + "/c.json");
        fb.remember(r + "/a.json");
        fb.remember(r + "/gone.json");
        const QVariantList j = fb.recent({"json"});
        QCOMPARE(j.size(), 2);   // gone.json does not exist
        QCOMPARE(j[0].toMap()["name"].toString(), QString("a.json"));
        QCOMPARE(j[1].toMap()["name"].toString(), QString("c.json"));
        QCOMPARE(j[0].toMap()["where"].toString(), QDir(r).dirName());
        QCOMPARE(fb.recent({"MP3"}).size(), 1);
        for (int i = 0; i < 20; ++i)
            fb.remember(r + QString("/n%1.json").arg(i));
        FileBrowser again(tmp.filePath("state.ini"));
        QCOMPARE(again.recent({}).size(), 0);   // twelve kept, none of them exist
    }

    void urls()
    {
        FileBrowser fb;
        const QString p = fb.home() + "/a b.json";
        QCOMPARE(fb.pathOf(fb.urlOf(p)), p);
        QCOMPARE(fb.nameOf(p), QString("a b.json"));
        QVERIFY(fb.pathOf(QUrl("https://example.com/x")).isEmpty());
    }
};

QTEST_GUILESS_MAIN(TstFiles)
#include "tst_files.moc"
