#include "infra/TextClient.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>

TextClient::TextClient(QObject *parent)
    : QObject(parent)
{
}

TextClient::Result TextClient::parse(const QByteArray &body)
{
    Result r;
    const QJsonObject o = QJsonDocument::fromJson(body).object();
    // The answer is in output[] -> message -> content[] -> output_text.
    QString text;
    bool any = false;
    for (const QJsonValue &item : o.value(QStringLiteral("output")).toArray()) {
        const QJsonObject it = item.toObject();
        if (it.value(QStringLiteral("type")).toString() != QLatin1String("message"))
            continue;
        for (const QJsonValue &c : it.value(QStringLiteral("content")).toArray()) {
            const QJsonObject part = c.toObject();
            if (part.value(QStringLiteral("type")).toString() == QLatin1String("output_text")) {
                text += part.value(QStringLiteral("text")).toString();
                any = true;
            }
        }
    }
    if (!any && o.value(QStringLiteral("output_text")).isString()) {
        text = o.value(QStringLiteral("output_text")).toString();
        any = true;
    }
    const QJsonObject usage = o.value(QStringLiteral("usage")).toObject();
    r.inputTokens = qint64(usage.value(QStringLiteral("input_tokens")).toDouble());
    r.outputTokens = qint64(usage.value(QStringLiteral("output_tokens")).toDouble());
    r.truncated = o.value(QStringLiteral("status")).toString() == QLatin1String("incomplete");
    r.text = text.trimmed();
    r.outcome = any && !r.text.isEmpty() ? KeyChecker::Valid : KeyChecker::Failed;
    return r;
}

void TextClient::abort()
{
    if (QNetworkReply *r = m_reply) {
        m_reply.clear();
        disconnect(r, nullptr, this, nullptr);
        r->abort();
        r->deleteLater();
    }
}

void TextClient::send(const QString &key, const QString &model, const QString &instructions, const QString &input)
{
    abort();
    m_key = key.trimmed();
    m_model = model;
    m_instructions = instructions;
    m_input = input;
    if (m_key.isEmpty()) {
        QMetaObject::invokeMethod(this, [this] { Result r; r.outcome = KeyChecker::Invalid; emit done(r); }, Qt::QueuedConnection);
        return;
    }
    post(!s_reasoningOptionRefused);
}

void TextClient::post(bool withReasoning)
{
    QJsonObject body{{QStringLiteral("model"), m_model},
                     {QStringLiteral("instructions"), m_instructions},
                     {QStringLiteral("input"), m_input},
                     {QStringLiteral("store"), false}};
    if (withReasoning)
        body.insert(QStringLiteral("reasoning"), QJsonObject{{QStringLiteral("effort"), QStringLiteral("none")}});
    QNetworkRequest req(m_base.resolved(QUrl(QStringLiteral("/v1/responses"))));
    req.setRawHeader("Authorization", "Bearer " + m_key.toUtf8());
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(180000);
    QNetworkReply *reply = m_net.post(req, QJsonDocument(body).toJson(QJsonDocument::Compact));
    m_reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, withReasoning] {
        reply->deleteLater();
        if (reply != m_reply)
            return;
        m_reply.clear();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray data = reply->readAll();
        if (status == 400 && withReasoning && data.contains("reasoning")) {
            s_reasoningOptionRefused = true;
            post(false);
            return;
        }
        Result r;
        r.outcome = KeyChecker::classify(status, reply->error(), data);
        if (r.outcome == KeyChecker::Valid)
            r = parse(data);
        emit done(r);
    });
}
