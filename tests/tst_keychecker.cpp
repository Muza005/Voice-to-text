#include "infra/KeyChecker.h"

#include <QNetworkReply>
#include <QTest>

class TstKeyChecker : public QObject
{
    Q_OBJECT
private slots:
    void classify_data()
    {
        QTest::addColumn<int>("status");
        QTest::addColumn<int>("netError");
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<int>("expected");
        QTest::newRow("ok") << 200 << 0 << QByteArray() << int(KeyChecker::Valid);
        QTest::newRow("bad key") << 401 << 0 << QByteArray(R"({"error":{"code":"invalid_api_key"}})") << int(KeyChecker::Invalid);
        QTest::newRow("no money") << 429 << 0 << QByteArray(R"({"error":{"code":"insufficient_quota"}})") << int(KeyChecker::NoFunds);
        QTest::newRow("rate limit") << 429 << 0 << QByteArray(R"({"error":{"code":"rate_limit_exceeded"}})") << int(KeyChecker::Failed);
        QTest::newRow("offline") << 0 << int(QNetworkReply::HostNotFoundError) << QByteArray() << int(KeyChecker::Offline);
        QTest::newRow("server") << 500 << 0 << QByteArray() << int(KeyChecker::Failed);
    }
    void classify()
    {
        QFETCH(int, status);
        QFETCH(int, netError);
        QFETCH(QByteArray, body);
        QFETCH(int, expected);
        QCOMPARE(int(KeyChecker::classify(status, netError, body)), expected);
    }
    void emptyKeyIsInvalidWithoutNetwork()
    {
        KeyChecker k;
        k.check("   ");
        QCOMPARE(k.state(), KeyChecker::Invalid);
    }
};

QTEST_GUILESS_MAIN(TstKeyChecker)
#include "tst_keychecker.moc"
