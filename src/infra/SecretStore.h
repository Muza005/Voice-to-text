#pragma once

#include <QObject>
#include <QString>

// The OpenAI key in the system store: Windows Credential Manager, KWallet or libsecret
// (through QtKeychain). The key never goes to logs or settings files.
class SecretStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool loaded READ loaded NOTIFY changed)
    Q_PROPERTY(bool hasKey READ hasKey NOTIFY changed)
    Q_PROPERTY(QString lastFour READ lastFour NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    explicit SecretStore(QObject *parent = nullptr);

    bool loaded() const { return m_loaded; }
    bool hasKey() const { return !m_key.isEmpty(); }
    QString lastFour() const { return m_key.right(4); }
    QString error() const { return m_error; }
    Q_INVOKABLE QString key() const { return m_key; }

    Q_INVOKABLE void load();
    Q_INVOKABLE void save(const QString &key);
    Q_INVOKABLE void clear();

signals:
    void changed();
    void saved();
    void errorChanged();

private:
    void setError(const QString &e);

    QString m_key;
    QString m_error;
    bool m_loaded = false;
};
