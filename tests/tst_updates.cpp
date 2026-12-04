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
#include <QTcpServer>
#include <QTcpSocket>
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
    // The releases page feed stands in when the API answers 403 (the hourly limit of the address).
    void feedWhenApiRefuses()
    {
        const QByteArray atom =
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            "<feed xmlns=\"http://www.w3.org/2005/Atom\" xml:lang=\"en-US\">\n"
            "  <id>tag:github.com,2008:https://github.com/Muza005/Voice-to-text/releases</id>\n"
            "  <link type=\"text/html\" rel=\"alternate\" href=\"https://github.com/Muza005/Voice-to-text/releases\"/>\n"
            "  <title>Release notes from Voice-to-text</title>\n"
            "  <entry>\n"
            "    <id>tag:github.com,2008:Repository/1/v1.10.0</id>\n"
            "    <updated>2026-11-24T10:00:00Z</updated>\n"
            "    <link rel=\"alternate\" type=\"text/html\" href=\"https://github.com/Muza005/Voice-to-text/releases/tag/v1.10.0\"/>\n"
            "    <title>v1.10.0</title>\n"
            "    <content type=\"html\">&lt;h2&gt;What is new&lt;/h2&gt;\n"
            "&lt;ul&gt;\n"
            "&lt;li&gt;Back &amp;amp; forward buttons.&lt;/li&gt;\n"
            "&lt;/ul&gt;\n"
            "&lt;p&gt;Details below.&lt;/p&gt;</content>\n"
            "  </entry>\n"
            "  <entry>\n"
            "    <id>tag:github.com,2008:Repository/1/v1.2.0</id>\n"
            "    <updated>2026-10-01T10:00:00Z</updated>\n"
            "    <link rel=\"alternate\" type=\"text/html\" href=\"https://github.com/Muza005/Voice-to-text/releases/tag/v1.2.0\"/>\n"
            "    <title>v1.2.0</title>\n"
            "    <content type=\"html\">&lt;p&gt;This one.&lt;/p&gt;</content>\n"
            "  </entry>\n"
            "  <entry>\n"
            "    <id>tag:github.com,2008:Repository/1/v1.1.0</id>\n"
            "    <updated>2026-09-01T10:00:00Z</updated>\n"
            "    <link rel=\"alternate\" type=\"text/html\" href=\"https://github.com/Muza005/Voice-to-text/releases/tag/v1.1.0\"/>\n"
            "    <title>v1.1.0</title>\n"
            "    <content type=\"html\">&lt;p&gt;Older.&lt;/p&gt;</content>\n"
            "  </entry>\n"
            "</feed>";
        const QJsonArray list = Updater::releasesFromFeed(atom);
        QCOMPARE(list.size(), 3);
        const QJsonObject top = list.first().toObject();
        QCOMPARE(top.value("tag_name").toString(), QString("v1.10.0"));
        const QJsonArray assets = top.value("assets").toArray();
        QCOMPARE(assets.size(), 3);
        QCOMPARE(assets.at(1).toObject().value("browser_download_url").toString(),
                 QString("https://github.com/Muza005/Voice-to-text/releases/download/v1.10.0/voicetotext-1.10.0-x86_64.AppImage"));

        // a server that refuses like the API does when the limit is used up
        QTcpServer api;
        QVERIFY(api.listen(QHostAddress::LocalHost));
        connect(&api, &QTcpServer::newConnection, &api, [&api] {
            QTcpSocket *c = api.nextPendingConnection();
            connect(c, &QTcpSocket::readyRead, c, [c] {
                c->readAll();
                c->write("HTTP/1.1 403 Forbidden\r\nContent-Type: application/json\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}");
                c->disconnectFromHost();
            });
        });
        QTemporaryDir dir;
        QFile f(dir.filePath("releases.atom"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(atom);
        f.close();
        qputenv("VT_RELEASES_URL", QString("http://127.0.0.1:%1/releases").arg(api.serverPort()).toUtf8());
        qputenv("VT_RELEASES_FEED", QUrl::fromLocalFile(f.fileName()).toString().toUtf8());
        QCoreApplication::setApplicationVersion("1.2.0");
        AppSettings s(dir.filePath("s.ini"));
        s.setAutoUpdate(false);
        Updater u(&s);
        u.check();
        QTRY_VERIFY_WITH_TIMEOUT(!u.checking(), 10000);
        QCOMPARE(u.error(), QString());
        QCOMPARE(u.latest(), QString("1.10.0"));
        QCOMPARE(u.versions().first().toMap().value("notes").toString(), QString("What is new Back & forward buttons."));
        QCOMPARE(u.older().size(), 1);
        qunsetenv("VT_RELEASES_FEED");
        qunsetenv("VT_RELEASES_URL");
    }
};

QTEST_GUILESS_MAIN(TstUpdates)
#include "tst_updates.moc"
