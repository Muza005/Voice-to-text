#include "SingleInstance.h"

#include <QLocalSocket>

SingleInstance::SingleInstance(QObject *parent)
    : QObject(parent)
    , m_name(QStringLiteral("voicetotext-") + qEnvironmentVariable("USER", qEnvironmentVariable("USERNAME")))
{
}

bool SingleInstance::claim()
{
    QLocalSocket probe;
    probe.connectToServer(m_name);
    if (probe.waitForConnected(300)) {
        probe.write("show\n");
        probe.waitForBytesWritten(300);
        return false;
    }
    QLocalServer::removeServer(m_name); // a stale socket left by a crash
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!m_server.listen(m_name))
        return true; // still run; only the "bring to front" feature is lost
    connect(&m_server, &QLocalServer::newConnection, this, [this] {
        while (QLocalSocket *s = m_server.nextPendingConnection()) {
            connect(s, &QLocalSocket::readyRead, this, [this, s] {
                if (s->readAll().startsWith("show"))
                    emit showRequested();
                s->disconnectFromServer();
            });
            connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
        }
    });
    return true;
}
