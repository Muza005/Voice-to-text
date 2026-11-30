#include "KeyChecker.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>

KeyChecker::KeyChecker(QObject *parent)
    : QObject(parent)
{
}

void KeyChecker::setState(State s)
{
    if (m_state == s)
        return;
    m_state = s;
    emit stateChanged();
}

KeyChecker::State KeyChecker::classify(int httpStatus, int networkError, const QByteArray &body)
{
    if (httpStatus == 200)
        return Valid;
    if (httpStatus == 401 || httpStatus == 403)
        return Invalid;
    if (httpStatus == 429) {
        const auto code = QJsonDocument::fromJson(body).object().value("error").toObject().value("code").toString();
        return code == QLatin1String("insufficient_quota") ? NoFunds : Failed;
    }
    if (httpStatus == 0) {
        switch (networkError) {
        case QNetworkReply::HostNotFoundError:
        case QNetworkReply::ConnectionRefusedError:
        case QNetworkReply::TimeoutError:
        case QNetworkReply::TemporaryNetworkFailureError:
        case QNetworkReply::NetworkSessionFailedError:
        case QNetworkReply::UnknownNetworkError:
        case QNetworkReply::OperationCanceledError:
            return Offline;
        default:
            return Failed;
        }
    }
    return Failed;
}

void KeyChecker::check(const QString &key)
{
    if (m_reply)
        m_reply->abort();
    if (key.trimmed().isEmpty()) {
        setState(Invalid);
        return;
    }
    QNetworkRequest req(m_base.resolved(QUrl(QStringLiteral("/v1/models"))));
    req.setRawHeader("Authorization", "Bearer " + key.trimmed().toUtf8());
    req.setTransferTimeout(15000);
    setState(Checking);
    m_reply = m_net.get(req);
    QNetworkReply *reply = m_reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply != m_reply)
            return;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        setState(classify(status, reply->error(), reply->readAll()));
    });
}
