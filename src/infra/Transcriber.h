#pragma once

#include "infra/KeyChecker.h"

#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QUrl>

#include <QNetworkReply>

// One part of speech to text through POST /v1/audio/transcriptions (SPEC 3, 5).
// Only one request at a time: parts go in order, each with the end of the previous text as prompt.
class Transcriber : public QObject
{
    Q_OBJECT
public:
    // Reuses the key checker's classification: Valid means success.
    using Outcome = KeyChecker::State;

    explicit Transcriber(QObject *parent = nullptr);

    void setBaseUrl(const QUrl &url) { m_base = url; }
    void setModel(const QString &model) { m_model = model; }
    bool busy() const { return m_reply != nullptr; }

    // language: ISO 639-1 code or empty to detect; prompt: up to the last 200 characters before.
    void transcribe(const QString &key, const QByteArray &ogg, const QString &language, const QString &prompt);
    void abort();

    // Text from the response body, or a null string when the body is not a transcription.
    static QString parse(const QByteArray &body);

signals:
    void done(Transcriber::Outcome outcome, const QString &text);

private:
    QNetworkAccessManager m_net;
    QPointer<QNetworkReply> m_reply;
    QUrl m_base{QStringLiteral("https://api.openai.com")};
    QString m_model = QStringLiteral("gpt-transcribe");
};
