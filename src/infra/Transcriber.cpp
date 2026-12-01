#include "infra/Transcriber.h"

#include <QHttpMultiPart>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>

namespace {
QHttpPart textPart(const char *name, const QString &value)
{
    QHttpPart p;
    p.setHeader(QNetworkRequest::ContentDispositionHeader, QStringLiteral("form-data; name=\"%1\"").arg(QLatin1String(name)));
    p.setBody(value.toUtf8());
    return p;
}
} // namespace

Transcriber::Transcriber(QObject *parent)
    : QObject(parent)
{
}

QString Transcriber::parse(const QByteArray &body)
{
    const QJsonObject o = QJsonDocument::fromJson(body).object();
    const QJsonValue v = o.value(QStringLiteral("text"));
    return v.isString() ? v.toString() : QString();
}

void Transcriber::abort()
{
    if (QNetworkReply *r = m_reply) {
        m_reply.clear();
        disconnect(r, nullptr, this, nullptr);
        r->abort();
        r->deleteLater();
    }
}

void Transcriber::transcribe(const QString &key, const QByteArray &ogg, const QString &language, const QString &prompt)
{
    abort();
    if (key.trimmed().isEmpty()) {
        QMetaObject::invokeMethod(this, [this] { emit done(KeyChecker::Invalid, {}); }, Qt::QueuedConnection);
        return;
    }
    auto *form = new QHttpMultiPart(QHttpMultiPart::FormDataType);
    form->append(textPart("model", m_model));
    form->append(textPart("response_format", QStringLiteral("json")));
    if (!language.isEmpty())
        form->append(textPart("language", language));
    if (!prompt.isEmpty())
        form->append(textPart("prompt", prompt));
    QHttpPart file;
    file.setHeader(QNetworkRequest::ContentDispositionHeader, QStringLiteral("form-data; name=\"file\"; filename=\"speech.ogg\""));
    file.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("audio/ogg"));
    file.setBody(ogg);
    form->append(file);

    QNetworkRequest req(m_base.resolved(QUrl(QStringLiteral("/v1/audio/transcriptions"))));
    req.setRawHeader("Authorization", "Bearer " + key.trimmed().toUtf8());
    // A 5 minute part is about 1 MB; give slow connections time, but not forever.
    req.setTransferTimeout(120000);
    QNetworkReply *reply = m_net.post(req, form);
    form->setParent(reply);
    m_reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply != m_reply)
            return;
        m_reply.clear();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray body = reply->readAll();
        Outcome o = KeyChecker::classify(status, reply->error(), body);
        QString text;
        if (o == KeyChecker::Valid) {
            text = parse(body);
            if (text.isNull())
                o = KeyChecker::Failed;
        }
        emit done(o, text);
    });
}
