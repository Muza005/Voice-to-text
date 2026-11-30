#include "SecretStore.h"

// System packages install the header as qt6keychain/, the downloaded copy keeps qtkeychain/.
#if __has_include(<qt6keychain/keychain.h>)
#include <qt6keychain/keychain.h>
#else
#include <qtkeychain/keychain.h>
#endif

namespace {
const QString kService = QStringLiteral("VoiceToText");
const QString kAccount = QStringLiteral("openai-api-key");
} // namespace

SecretStore::SecretStore(QObject *parent)
    : QObject(parent)
{
}

void SecretStore::setError(const QString &e)
{
    if (m_error == e)
        return;
    m_error = e;
    emit errorChanged();
}

void SecretStore::load()
{
    auto *job = new QKeychain::ReadPasswordJob(kService, this);
    job->setKey(kAccount);
    connect(job, &QKeychain::Job::finished, this, [this, job] {
        if (job->error() == QKeychain::NoError) {
            m_key = job->textData();
            setError({});
        } else if (job->error() != QKeychain::EntryNotFound) {
            setError(job->errorString());
        }
        m_loaded = true;
        emit changed();
    });
    job->start();
}

void SecretStore::save(const QString &key)
{
    const QString trimmed = key.trimmed();
    if (trimmed.isEmpty()) {
        clear();
        return;
    }
    auto *job = new QKeychain::WritePasswordJob(kService, this);
    job->setKey(kAccount);
    job->setTextData(trimmed);
    connect(job, &QKeychain::Job::finished, this, [this, job, trimmed] {
        if (job->error() != QKeychain::NoError) {
            setError(job->errorString());
            return;
        }
        m_key = trimmed;
        setError({});
        emit changed();
        emit saved();
    });
    job->start();
}

void SecretStore::clear()
{
    auto *job = new QKeychain::DeletePasswordJob(kService, this);
    job->setKey(kAccount);
    connect(job, &QKeychain::Job::finished, this, [this, job] {
        if (job->error() != QKeychain::NoError && job->error() != QKeychain::EntryNotFound) {
            setError(job->errorString());
            return;
        }
        m_key.clear();
        setError({});
        emit changed();
    });
    job->start();
}
