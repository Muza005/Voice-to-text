#include "core/AppSettings.h"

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
};

QTEST_GUILESS_MAIN(TstSettings)
#include "tst_settings.moc"
