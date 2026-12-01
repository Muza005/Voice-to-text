#include "SingleInstance.h"

#include <QElapsedTimer>
#include <QLocalSocket>
#include <QThread>

SingleInstance::SingleInstance(QObject *parent)
    : QObject(parent)
    , m_name(QStringLiteral("voicetotext-") + qEnvironmentVariable("USER", qEnvironmentVariable("USERNAME")))
{
}

bool SingleInstance::claim(int waitMs)
{
    // After an update the old copy is still closing: wait for it to go instead of waking it.
    QElapsedTimer t;
    t.start();
    while (waitMs > 0 && t.elapsed() < waitMs) {
        QLocalSocket busy;
        busy.connectToServer(m_name);
        if (!busy.waitForConnected(200))
            break;
        busy.abort();
        QThread::msleep(250);
    }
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
