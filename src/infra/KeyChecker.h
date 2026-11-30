#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QUrl>

class QNetworkReply;

// Checks an OpenAI key with GET /v1/models: cheap, needs no money, tells a bad key from a good one.
class KeyChecker : public QObject
{
    Q_OBJECT
    Q_PROPERTY(State state READ state NOTIFY stateChanged)

public:
    enum State { Idle, Checking, Valid, Invalid, NoFunds, Offline, Failed };
    Q_ENUM(State)

    explicit KeyChecker(QObject *parent = nullptr);

    State state() const { return m_state; }
    void setBaseUrl(const QUrl &url) { m_base = url; }

    Q_INVOKABLE void check(const QString &key);
    Q_INVOKABLE void reset() { setState(Idle); }

    // Pure mapping from an HTTP answer to a state, kept separate for tests.
    static State classify(int httpStatus, int networkError, const QByteArray &body);

signals:
    void stateChanged();

private:
    void setState(State s);

    QNetworkAccessManager m_net;
    QPointer<QNetworkReply> m_reply;
    QUrl m_base{QStringLiteral("https://api.openai.com")};
    State m_state = Idle;
};
