#pragma once

#include "infra/KeyChecker.h"

#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>
#include <QPointer>
#include <QUrl>

// One text request through POST /v1/responses: instructions + text in, text out, nothing stored
// at OpenAI ("store": false). Asks for no hidden reasoning; if a model refuses that option the
// request is sent again without it, and later requests skip it.
class TextClient : public QObject
{
    Q_OBJECT
public:
    using Outcome = KeyChecker::State; // Valid means success

    struct Result {
        Outcome outcome = KeyChecker::Failed;
        QString text;
        qint64 inputTokens = 0;
        qint64 outputTokens = 0;
        bool truncated = false; // the answer hit the output limit
    };

    explicit TextClient(QObject *parent = nullptr);

    void setBaseUrl(const QUrl &url) { m_base = url; }
    bool busy() const { return m_reply != nullptr; }

    void send(const QString &key, const QString &model, const QString &instructions, const QString &input);
    void abort();

    // Pure parsing of a Responses API body, kept separate for tests.
    static Result parse(const QByteArray &body);

signals:
    void done(const TextClient::Result &r);

private:
    void post(bool withReasoning);

    QNetworkAccessManager m_net;
    QPointer<QNetworkReply> m_reply;
    QUrl m_base{QStringLiteral("https://api.openai.com")};
    QString m_key, m_model, m_instructions, m_input;
    static inline bool s_reasoningOptionRefused = false;
};
