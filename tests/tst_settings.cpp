#include "core/AppSettings.h"

#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

class TstSettings : public QObject
{
    Q_OBJECT
private slots:
    void defaults()
    {
        QTemporaryDir dir;
        AppSettings s(dir.filePath("s.ini"));
        QCOMPARE(s.theme(), QString("system"));
        QCOMPARE(s.accent(), QString("indigo"));
        QCOMPARE(s.animationLevel(), -1);
        QVERIFY(s.closeToTray());
        QVERIFY(s.sound());
    }
    void accentColors()
    {
        // B-010: the icon background for each accent, as in Theme.qml and Brand.dc.html.
        QCOMPARE(AppSettings::accentColor("indigo"), QString("#4f46e5"));
        QCOMPARE(AppSettings::accentColor("coral"), QString("#c2410c"));
        QCOMPARE(AppSettings::accentColor("teal"), QString("#0f766e"));
        QCOMPARE(AppSettings::accentColor("plum"), QString("#9333ea"));
        QCOMPARE(AppSettings::accentColor("nonsense"), QString("#4f46e5"));
        QCOMPARE(AppSettings::accentSoftColor("teal"), QString("#5edcc8"));
        QCOMPARE(AppSettings::accentSoftColor("nonsense"), QString("#a5a8ff"));
    }
    void persistsAndValidates()
    {
        QTemporaryDir dir;
        const QString path = dir.filePath("s.ini");
        {
            AppSettings s(path);
            QSignalSpy spy(&s, &AppSettings::accentChanged);
            s.setAccent("teal");
            s.setAccent("teal");
            QCOMPARE(spy.count(), 1);
            s.setTheme("neon"); // unknown: falls back to the first allowed value
            s.setAnimationLevel(9);
            s.setCloseToTray(false);
            s.sync();
        }
        AppSettings s(path);
        QCOMPARE(s.accent(), QString("teal"));
        QCOMPARE(s.theme(), QString("system"));
        QCOMPARE(s.animationLevel(), 3);
        QVERIFY(!s.closeToTray());
    }
    void readsFromDiskNotOnlyFromCache()
    {
        // QSettings caches per file inside one process; copy the file so the reader truly parses it.
        QTemporaryDir dir;
        const QString a = dir.filePath("a.ini"), b = dir.filePath("b.ini");
        {
            AppSettings s(a);
            s.setAccent("plum");
            s.setMode("translate");
            s.sync();
        }
        QVERIFY(QFile::copy(a, b));
        AppSettings s(b);
        QCOMPARE(s.accent(), QString("plum"));
        QCOMPARE(s.mode(), QString("translate"));
    }
    void migratesTheOldGeneralSection()
    {
        // What earlier builds wrote: QSettings turns a group named "general" into [%General].
        QTemporaryDir dir;
        const QString path = dir.filePath("old.ini");
        QFile f(path);
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("[%General]\naccent=coral\ntheme=light\nholdKey=F10\n");
        f.close();
        AppSettings s(path);
        QCOMPARE(s.accent(), QString("coral"));
        QCOMPARE(s.theme(), QString("light"));
        QCOMPARE(s.holdKey(), QString("F10"));
        s.sync();
        QFile g(path);
        QVERIFY(g.open(QIODevice::ReadOnly));
        const QByteArray now = g.readAll();
        QVERIFY(now.contains("[app]"));
        QVERIFY(!now.contains("General"));
    }
};

QTEST_GUILESS_MAIN(TstSettings)
#include "tst_settings.moc"
