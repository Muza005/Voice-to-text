#pragma once

#include "infra/TextClient.h"
#include "text/TextTools.h"

#include <QObject>
#include <QTimer>
#include <QVariantMap>

#include <functional>
#include <memory>
#include <vector>

// Paraphrase, translate or fix one text (SPEC 4, 5): cuts long text into parts, sends up to three
// at a time, retries network trouble, and shows the result growing in order as parts come back.
class TextJob : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(int total READ total NOTIFY progressChanged)
    Q_PROPERTY(int done READ doneCount NOTIFY progressChanged)
    Q_PROPERTY(QString partial READ partial NOTIFY progressChanged)
    Q_PROPERTY(Problem problem READ problem NOTIFY problemChanged)
    // Who asked: "main" or "panel" (params.owner); the other one ignores the result.
    Q_PROPERTY(QString owner READ owner NOTIFY busyChanged)

public:
    enum Problem { NoProblem, NoKey, BadKey, NoFunds, Offline, ServiceError, TooLong };
    Q_ENUM(Problem)

    using UsageSink = std::function<void(const QString &kind, const QString &model, double units, double costUsd)>;

    TextJob(std::function<QString()> key, QObject *parent = nullptr);
    ~TextJob() override;

    void setBaseUrl(const QUrl &url) { m_base = url; }
    void setKeyProvider(std::function<QString()> f) { m_key = std::move(f); }
    void setRetryDelays(QList<int> ms) { m_retryDelays = std::move(ms); }
    void setUsageSink(UsageSink s) { m_usage = std::move(s); }
    static constexpr int kMaxChars = 100000;
    static constexpr int kParallel = 3;

    bool busy() const { return m_busy; }
    int total() const { return int(m_parts.size()); }
    int doneCount() const;
    QString partial() const;
    Problem problem() const { return m_problem; }
    QString owner() const { return m_params.value(QStringLiteral("owner"), QStringLiteral("main")).toString(); }

    // params: mode ("paraphrase", "translate", "fix"), length (25..175), auto (bool),
    //         strength ("light", "notable", "retell"), target ("en", "ru", "tr", "uz"), script.
    Q_INVOKABLE bool run(const QString &text, const QVariantMap &params);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void clearProblem() { setProblem(NoProblem); }

    // Helpers for the window.
    Q_INVOKABLE QString detectLanguage(const QString &t) const { return text::detectLanguage(t); }
    Q_INVOKABLE QString detectScript(const QString &t) const { return text::detectScript(t); }

signals:
    void busyChanged();
    void progressChanged();
    void problemChanged();
    void finished(const QString &result, const QVariantMap &params);

private:
    struct Part {
        QString source;
        QString tail;       // whitespace that followed the part in the source, kept between results
        QString result;
        bool done = false;
        bool sending = false;
        int attempts = 0;
    };
    struct Slot {
        TextClient *client = nullptr; // owned through deleteLater, see dropSlots()
        int part = -1;
    };

    void pump();
    void onDone(Slot *slot, const TextClient::Result &r);
    void fail(Problem p);
    void setBusy(bool b);
    void setProblem(Problem p);
    void dropSlots();

    std::function<QString()> m_key;
    UsageSink m_usage;
    QUrl m_base{QStringLiteral("https://api.openai.com")};
    QList<int> m_retryDelays{2000, 5000};
    std::vector<Part> m_parts;
    std::vector<std::unique_ptr<Slot>> m_slots;
    text::Request m_req;
    QVariantMap m_params;
    QString m_model;
    bool m_busy = false;
    Problem m_problem = NoProblem;
    quint64 m_generation = 0;
};
