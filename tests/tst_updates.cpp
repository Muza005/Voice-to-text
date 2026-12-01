#include "core/AppSettings.h"
#include "update/Updater.h"

#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

class TstUpdates : public QObject
{
    Q_OBJECT
private slots:
    void versions()
    {
        QVERIFY(Updater::compare("1.10.0", "1.9.2") > 0);
        QVERIFY(Updater::compare("v1.2", "1.2.0") == 0);
        QVERIFY(Updater::compare("0.9", "v1.0") < 0);
    }
    void lastCheckWording()
    {
        // B-013: checked at 23:49 on 1 December, read at 00:42 on 2 December, is "yesterday".
        QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedKingdom));
        const QDateTime when(QDate(2026, 12, 1), QTime(23, 49));
        QCOMPARE(Updater::checkedWhen(when, QDateTime(QDate(2026, 12, 1), QTime(23, 59))), QString("Last check today at 23:49."));
        QCOMPARE(Updater::checkedWhen(when, QDateTime(QDate(2026, 12, 2), QTime(0, 42))), QString("Last check yesterday at 23:49."));
        QCOMPARE(Updater::checkedWhen(when, QDateTime(QDate(2026, 12, 4), QTime(9, 0))), QString("Last check 1 December at 23:49."));
        QCOMPARE(Updater::checkedWhen(when, QDateTime(QDate(2027, 1, 5), QTime(9, 0))), QString("Last check 1 December 2026 at 23:49."));
        QCOMPARE(Updater::checkedWhen(QDateTime(), QDateTime::currentDateTime()), QString());
        QLocale::setDefault(QLocale::system());
    }
    void assets()
    {
        const QStringList names{"SHA256SUMS", "VoiceToText-1.3.0-windows-x64-setup.exe", "VoiceToText-1.3.0-x86_64.AppImage",
                                "voicetotext_1.3.0_amd64.deb", "voicetotext-1.3.0.x86_64.rpm"};
        QCOMPARE(Updater::pickAsset(names, "windows"), QString("VoiceToText-1.3.0-windows-x64-setup.exe"));
        QCOMPARE(Updater::pickAsset(names, "appimage"), QString("VoiceToText-1.3.0-x86_64.AppImage"));
        QCOMPARE(Updater::pickAsset(names, "deb"), QString("voicetotext_1.3.0_amd64.deb"));
        QCOMPARE(Updater::pickAsset(names, "rpm"), QString("voicetotext-1.3.0.x86_64.rpm"));
        QCOMPARE(Updater::pickAsset(names, "aur"), QString());
    }
    // Releases newer than this copy are offered newest first; drafts, pre-releases and this very
    // version are skipped; older ones are kept for a rollback.
    void readsReleases()
    {
        QCoreApplication::setApplicationVersion("1.2.0");
        QTemporaryDir dir;
        const QString json = dir.filePath("releases.json");
        QFile f(json);
        QVERIFY(f.open(QIODevice::WriteOnly));
        auto rel = [](const char *tag, const char *date, const char *body, bool draft = false, bool pre = false) {
            const QString t = QString(tag).remove('v');
            QJsonArray assets;
            for (const QString &n : {QString("VoiceToText-%1-windows-x64-setup.exe"), QString("VoiceToText-%1-x86_64.AppImage"),
                                     QString("voicetotext_%1_amd64.deb"), QString("voicetotext-%1.x86_64.rpm")})
                assets.append(QJsonObject{{"name", n.arg(t)}, {"browser_download_url", "https://x/" + n.arg(t)}});
            return QJsonObject{{"tag_name", tag}, {"published_at", date}, {"body", body}, {"draft", draft}, {"prerelease", pre}, {"assets", assets}};
        };
        const QJsonArray list{rel("v1.4.0", "2026-11-10T10:00:00Z", "Files up to an hour split by themselves."),
                              rel("v1.10.0", "2026-11-24T10:00:00Z", "## What is new\n- Back and forward buttons.\n\nDetails below."),
                              rel("v1.2.0", "2026-10-01T10:00:00Z", "This one."),
                              rel("v1.11.0", "2026-11-25T10:00:00Z", "Draft.", true),
                              rel("v1.12.0-beta", "2026-11-26T10:00:00Z", "Beta.", false, true),
                              rel("v1.1.0", "2026-09-01T10:00:00Z", "Older.")};
        f.write(QJsonDocument(list).toJson());
        f.close();
        qputenv("VT_RELEASES_URL", QUrl::fromLocalFile(json).toString().toUtf8());

        AppSettings s(dir.filePath("s.ini"));
        s.setAutoUpdate(false);
        Updater u(&s);
        QSignalSpy spy(&u, &Updater::stateChanged);
        u.check();
        QVERIFY(u.checking());
        QTRY_VERIFY(!u.checking());
        QCOMPARE(u.error(), QString());
        QCOMPARE(u.versions().size(), 2);
        QCOMPARE(u.latest(), QString("1.10.0"));
        const QVariantMap top = u.versions().first().toMap();
        QCOMPARE(top.value("notes").toString(), QString("What is new Back and forward buttons."));
        QCOMPARE(u.versions().at(1).toMap().value("version").toString(), QString("1.4.0"));
        QCOMPARE(u.older().size(), 1);
        QCOMPARE(u.older().first().toMap().value("version").toString(), QString("1.1.0"));
        QVERIFY(u.lastCheck().isValid());
    }
};

QTEST_GUILESS_MAIN(TstUpdates)
#include "tst_updates.moc"
