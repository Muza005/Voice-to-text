#pragma once

#include "dictation/ChunkStore.h"
#include "infra/Transcriber.h"

#include <QObject>
#include <QPointer>
#include <QSet>
#include <QTimer>
#include <QVariantList>

#include <functional>
#include <memory>

#include "audio/MicCapture.h"
class OggOpusEncoder;

// Speech to text for the whole app (SPEC 5): records, cuts parts at pauses, keeps them on disk,
// sends them in order while recording continues, and hands the text over when everything is in.
class Dictation : public QObject
{
    Q_OBJECT
    Q_PROPERTY(State state READ state NOTIFY stateChanged)
    Q_PROPERTY(QString source READ source NOTIFY stateChanged)
    Q_PROPERTY(qint64 elapsedMs READ elapsedMs NOTIFY elapsedChanged)
    Q_PROPERTY(qint64 limitMs READ limitMs CONSTANT)
    Q_PROPERTY(qreal level READ level NOTIFY levelChanged)
    Q_PROPERTY(QVariantList chunks READ chunks NOTIFY chunksChanged)
    Q_PROPERTY(QVariantList pendingSessions READ pendingSessions NOTIFY pendingChanged)
    Q_PROPERTY(Problem problem READ problem NOTIFY problemChanged)
    // Length of the recording that finished last, for the history card.
    Q_PROPERTY(qint64 lastDurationMs READ lastDurationMs NOTIFY finished)

public:
    enum State { Idle, Recording, Finishing };
    Q_ENUM(State)
    // What stopped recognition. Network trouble is retried first; the key and money are not.
    enum Problem { NoProblem, NoKey, BadKey, NoFunds, Offline, ServiceError, MicError };
    Q_ENUM(Problem)

    struct Config {
        int chunkMs = 60000;
        QString language;  // empty: detect
        QString hint;      // prompt for the first part, e.g. the Uzbek script
    };

    Dictation(ChunkStore *store, std::function<QString()> key, QObject *parent = nullptr);
    ~Dictation() override;

    void setKeyProvider(std::function<QString()> f) { m_key = std::move(f); }
    void setInputFactory(std::function<AudioInput *()> f) { m_inputFactory = std::move(f); }
    void setConfigProvider(std::function<Config()> f) { m_config = std::move(f); }
    Transcriber *transcriber() { return &m_tr; }
    void setRetryDelays(QList<int> ms) { m_retryDelays = std::move(ms); }

    State state() const { return m_state; }
    QString source() const { return m_source; }
    qint64 elapsedMs() const { return m_samples * 1000 / 16000; }
    static constexpr qint64 kLimitMs = 15 * 60 * 1000;
    qint64 limitMs() const { return kLimitMs; }
    qreal level() const { return m_level; }
    QVariantList chunks() const;
    QVariantList pendingSessions() const;
    Problem problem() const { return m_problem; }
    qint64 lastDurationMs() const { return m_lastDurationMs; }

    // source: "window" or "hotkey"; it comes back with the text.
    Q_INVOKABLE bool start(const QString &source = QStringLiteral("window"));
    Q_INVOKABLE void stop();
    Q_INVOKABLE void toggle(const QString &source = QStringLiteral("window"));
    // Drops the recording and everything not delivered yet.
    Q_INVOKABLE void cancel();
    // Sends the parts that failed again.
    Q_INVOKABLE void retry();

    // Recordings left from an earlier run (SPEC 5: "Распознать", "Позже", "Удалить").
    Q_INVOKABLE void scanPending();
    Q_INVOKABLE bool recognizePending(const QString &id);
    Q_INVOKABLE void deletePending(const QString &id);
    Q_INVOKABLE void clearProblem() { setProblem(NoProblem); }

    // Feeds already-decoded 16 kHz audio (a file) through the same parts and queue.
    bool transcribeSamples(const QVector<float> &samples, const QString &source);

    // Phrases speech recognition is known to invent on silence ("Продолжение следует...",
    // "Thanks for watching!"). Only dropped when the part had almost no speech.
    static bool isSilenceHallucination(const QString &text);

signals:
    void stateChanged();
    void elapsedChanged();
    void levelChanged();
    void chunksChanged();
    void pendingChanged();
    void problemChanged();
    void started(const QString &source);
    void stopped(const QString &source);
    // All parts are in. Empty text when nothing was said.
    void finished(const QString &text, const QString &source);
    // Comes right before an empty finished(): the recording (or file) had no speech in it,
    // so nothing is inserted. For a "no speech heard" notice.
    void noSpeech(const QString &source);
    // A part was recognized: audio length for counting what was spent.
    void partRecognized(qint64 ms);

private:
    void onSamples(const QVector<float> &s);
    void cutChunk(int at);
    void sendNext();
    void onDone(Transcriber::Outcome o, const QString &text);
    void maybeFinish();
    void park();
    void setState(State s);
    void setProblem(Problem p);
    void setSource(const QString &s);
    void resetLive();

    ChunkStore *m_store;
    std::function<QString()> m_key;
    std::function<AudioInput *()> m_inputFactory;
    std::function<Config()> m_config;
    Transcriber m_tr;
    QPointer<AudioInput> m_input;

    State m_state = Idle;
    QString m_source;
    Problem m_problem = NoProblem;
    ChunkStore::Session m_session;
    Config m_cfg;
    QVector<float> m_buf;      // audio since the last cut
    QVector<float> m_liveTail; // not yet appended to live.pcm
    qint64 m_samples = 0;
    qint64 m_levelAcc = 0;
    double m_levelSum = 0;
    qreal m_level = 0;
    int m_sending = -1;        // index of the part in flight
    int m_attempt = 0;
    bool m_halted = false;     // waiting for retry() after a problem
    QList<int> m_retryDelays{2000, 5000, 15000};
    QTimer m_retryTimer;
    QTimer m_flushTimer;
    QVector<ChunkStore::Session> m_pending;
    QSet<int> m_weak;          // parts of this session with under a second of speech
    qint64 m_lastDurationMs = 0;
};
