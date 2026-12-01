#pragma once

#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <functional>

// A stand-in for api.openai.com: answers each request from a script.
class FakeOpenAi : public QTcpServer
{
public:
    struct Reply { int status; QByteArray body; };
    QList<Reply> script;
    QList<QByteArray> requests;
    std::function<Reply(const QByteArray &request)> responder; // used when set
    int delayMs = 0; // answer later, to test requests running side by side
    int maxOpen = 0, open = 0;

    FakeOpenAi()
    {
        listen(QHostAddress::LocalHost);
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (QTcpSocket *s = nextPendingConnection()) {
                auto *buf = new QByteArray;
                connect(s, &QTcpSocket::readyRead, s, [this, s, buf] {
                    buf->append(s->readAll());
                    const qsizetype head = buf->indexOf("\r\n\r\n");
                    if (head < 0)
                        return;
                    const QByteArray h = buf->left(head).toLower();
                    const qsizetype cl = h.indexOf("content-length:");
                    const qsizetype len = cl < 0 ? 0 : h.mid(cl + 15, h.indexOf('\r', cl) - cl - 15).trimmed().toLongLong();
                    if (buf->size() < head + 4 + len)
                        return;
                    requests.append(*buf);
                    buf->clear();
                    const Reply r = responder ? responder(requests.last())
                                  : script.isEmpty() ? Reply{200, R"({"text":"x"})"} : script.takeFirst();
                    maxOpen = std::max(maxOpen, ++open);
                    QTimer::singleShot(delayMs, s, [this, s, r] {
                    --open;
                    s->write("HTTP/1.1 " + QByteArray::number(r.status) + " X\r\nContent-Type: application/json\r\nContent-Length: "
                             + QByteArray::number(r.body.size()) + "\r\nConnection: close\r\n\r\n" + r.body);
                    s->disconnectFromHost();
                    });
                });
                connect(s, &QTcpSocket::disconnected, s, [s, buf] { delete buf; s->deleteLater(); });
            }
        });
    }
    QUrl url() const { return QUrl(QStringLiteral("http://127.0.0.1:%1").arg(serverPort())); }
};

