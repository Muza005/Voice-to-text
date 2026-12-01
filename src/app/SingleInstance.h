#pragma once

#include <QLocalServer>
#include <QObject>

// One copy of the program per user. A second start asks the first one to show its window and exits.
class SingleInstance : public QObject
{
    Q_OBJECT
public:
    explicit SingleInstance(QObject *parent = nullptr);
    // True when this process is the only one; false when another copy was told to show itself.
    bool claim(int waitMs = 0);

signals:
    void showRequested();

private:
    QLocalServer m_server;
    QString m_name;
};
