#include "dictation/Dictation.h"

#include "audio/Dsp.h"
#include "audio/MicCapture.h"
#include "audio/OggOpusEncoder.h"

#include <QVariantMap>

#include <cmath>

namespace {
constexpr int kRate = dsp::kRate;
constexpr int kLevelWindow = kRate * 70 / 1000;   // one wave bar per 70 ms, as in the design
constexpr int kLookAhead = 2 * kRate;             // look for a pause up to 2 s past the set length
constexpr int kLookBack = 4 * kRate;              // and up to 4 s before it
constexpr int kMinTail = kRate * 3 / 10;          // a last part shorter than 0.3 s is noise
constexpr int kPromptChars = 200;

QByteArray encode(const QVector<float> &s, int from, int to)
{
    OggOpusEncoder enc;
    if (!enc.isValid())
        return {};
    enc.write(s.constData() + from, to - from);
    return enc.finish();
}
} // namespace

Dictation::Dictation(ChunkStore *store, std::function<QString()> key, QObject *parent)
    : QObject(parent)
    , m_store(store)
    , m_key(std::move(key))
{
    m_inputFactory = [this] { return new MicCapture(this); };
    m_config = [] { return Config{}; };
    connect(&m_tr, &Transcriber::done, this, &Dictation::onDone);
    m_retryTimer.setSingleShot(true);
    connect(&m_retryTimer, &QTimer::timeout, this, &Dictation::sendNext);
    // The part being recorded goes to disk once a second, so a crash loses at most that.
    m_flushTimer.setInterval(1000);
    connect(&m_flushTimer, &QTimer::timeout, this, [this] {
        if (!m_liveTail.isEmpty() && m_session.valid()) {
            m_store->appendLive(m_session, m_liveTail);
            m_liveTail.clear();
        }
    });
}

Dictation::~Dictation()
{
    if (m_input)
        m_input->stop();
    m_flushTimer.stop();
    if (!m_liveTail.isEmpty() && m_session.valid())
        m_store->appendLive(m_session, m_liveTail);
}

void Dictation::setState(State s)
{
    if (m_state == s)
        return;
    m_state = s;
    emit stateChanged();
}

void Dictation::setSource(const QString &s)
{
    if (m_source == s)
        return;
    m_source = s;
    emit stateChanged();
}

void Dictation::setProblem(Problem p)
{
    if (m_problem == p)
        return;
    m_problem = p;
    emit problemChanged();
}

QVariantList Dictation::chunks() const
{
    // For the part strip: where each part ends and how far it got.
    QVariantList out;
    qint64 at = 0;
    for (int i = 0; i < m_session.chunks.size(); ++i) {
        const auto &c = m_session.chunks[i];
        QString st = c.done ? QStringLiteral("done")
                   : i == m_sending ? QStringLiteral("sending")
                   : m_halted ? QStringLiteral("failed") : QStringLiteral("waiting");
        at += c.ms;
        out.append(QVariantMap{{QStringLiteral("endMs"), at}, {QStringLiteral("state"), st}});
    }
    return out;
}

QVariantList Dictation::pendingSessions() const
{
    QVariantList out;
    for (const auto &s : m_pending)
        out.append(QVariantMap{{QStringLiteral("id"), s.id},
                               {QStringLiteral("created"), s.created},
                               {QStringLiteral("durationMs"), s.durationMs()}});
    return out;
}

bool Dictation::start(const QString &source)
{
    if (m_state != Idle)
        return false;
    setSource(source);
    if (m_key().trimmed().isEmpty()) {
        setProblem(NoKey);
        return false;
    }
    m_cfg = m_config();
    m_session = m_store->create(m_cfg.language);
    if (!m_session.valid()) {
        setProblem(ServiceError);
        return false;
    }
    resetLive();
    m_halted = false;
    m_attempt = 0;
    setProblem(NoProblem);
    m_input = m_inputFactory();
    connect(m_input, &AudioInput::samples, this, &Dictation::onSamples);
    connect(m_input, &AudioInput::failed, this, [this](const QString &) {
        setProblem(MicError);
        stop();
    });
    if (!m_input->start()) {
        m_input->deleteLater();
        m_input.clear();
        m_store->remove(m_session);
        m_session = {};
        setProblem(MicError);
        return false;
    }
    m_source = source;
    m_flushTimer.start();
    setState(Recording);
    emit chunksChanged();
    emit elapsedChanged();
    emit started(source);
    return true;
}

void Dictation::resetLive()
{
    m_buf.clear();
    m_liveTail.clear();
    m_samples = 0;
    m_levelAcc = 0;
    m_levelSum = 0;
    m_level = 0;
    m_sending = -1;
    m_weak.clear();
}

void Dictation::onSamples(const QVector<float> &s)
{
    if (m_state != Recording)
        return;
    const qint64 room = kLimitMs * kRate / 1000 - m_samples;
    const QVector<float> part = s.size() > room ? s.first(qMax<qint64>(0, room)) : s;
    m_buf.append(part);
    m_liveTail.append(part);
    m_samples += part.size();

    for (float v : part) {
        m_levelSum += double(v) * v;
        if (++m_levelAcc == kLevelWindow) {
            m_level = dsp::waveLevel(float(std::sqrt(m_levelSum / kLevelWindow)));
            m_levelSum = 0;
            m_levelAcc = 0;
            emit levelChanged();
        }
    }
    emit elapsedChanged();

    const int target = m_cfg.chunkMs * kRate / 1000;
    if (m_buf.size() >= target + kLookAhead)
        cutChunk(dsp::quietestCut(m_buf, target - kLookBack, target + kLookAhead));
    if (m_samples >= kLimitMs * kRate / 1000)
        stop();
}

void Dictation::cutChunk(int at)
{
    at = qBound(0, at, int(m_buf.size()));
    if (at == 0)
        return;
    const QByteArray ogg = encode(m_buf, 0, at);
    if (ogg.isEmpty() || !m_store->addChunk(m_session, ogg, qint64(at) * 1000 / kRate)) {
        setProblem(ServiceError);
        return;
    }
    // B-011: a part with no speech is not sent at all: on silence the recognizer invents text.
    // It stays in the list (its length counts) as recognized with no text.
    const dsp::SpeechStats speech = dsp::speechStats(m_buf, 0, at);
    const int index = int(m_session.chunks.size()) - 1;
    if (speech.voicedMs < dsp::kMinSpeechMs)
        m_store->setText(m_session, index, QString());
    else if (speech.voicedMs < 1000)
        m_weak.insert(index);
    m_buf.remove(0, at);
    // live.pcm now holds only what is not in a part yet.
    m_store->clearLive(m_session);
    m_liveTail = m_buf;
    emit chunksChanged();
    sendNext();
}

void Dictation::stop()
{
    if (m_state != Recording)
        return;
    m_flushTimer.stop();
    if (m_input) {
        m_input->stop(); // delivers what is still buffered
        m_input->deleteLater();
        m_input.clear();
    }
    if (m_buf.size() >= kMinTail)
        cutChunk(int(m_buf.size()));
    m_buf.clear();
    m_liveTail.clear();
    m_store->clearLive(m_session);
    m_level = 0;
    emit levelChanged();
    setState(Finishing);
    emit stopped(m_source);
    if (m_halted) {
        park();
        return;
    }
    sendNext();
    maybeFinish();
}

void Dictation::toggle(const QString &source)
{
    if (m_state == Recording)
        stop();
    else if (m_state == Idle)
        start(source);
}

void Dictation::cancel()
{
    m_retryTimer.stop();
    m_flushTimer.stop();
    m_tr.abort();
    if (m_input) {
        disconnect(m_input, nullptr, this, nullptr);
        m_input->stop();
        m_input->deleteLater();
        m_input.clear();
    }
    m_store->remove(m_session);
    m_session = {};
    resetLive();
    m_halted = false;
    setProblem(NoProblem);
    emit levelChanged();
    emit chunksChanged();
    emit elapsedChanged();
    setState(Idle);
}

void Dictation::retry()
{
    if (!m_halted)
        return;
    m_halted = false;
    m_attempt = 0;
    setProblem(NoProblem);
    emit chunksChanged();
    sendNext();
    maybeFinish();
}

void Dictation::sendNext()
{
    if (m_halted || m_tr.busy() || !m_session.valid())
        return;
    int next = -1;
    for (int i = 0; i < m_session.chunks.size(); ++i)
        if (!m_session.chunks[i].done) {
            next = i;
            break;
        }
    if (next < 0)
        return;
    const QByteArray ogg = m_store->readChunk(m_session, next);
    if (ogg.isEmpty()) {
        // The file is gone (disk trouble): skip it rather than block the rest.
        m_store->setText(m_session, next, QString());
        emit chunksChanged();
        sendNext();
        return;
    }
    QString prompt;
    for (int i = next - 1; i >= 0 && prompt.size() < kPromptChars; --i)
        prompt = m_session.chunks[i].text + QLatin1Char(' ') + prompt;
    prompt = prompt.trimmed().right(kPromptChars);
    if (prompt.isEmpty())
        prompt = m_cfg.hint;
    m_sending = next;
    emit chunksChanged();
    m_tr.transcribe(m_key(), ogg, m_session.language, prompt);
}

void Dictation::onDone(Transcriber::Outcome o, const QString &text)
{
    const int idx = m_sending;
    m_sending = -1;
    if (idx < 0 || !m_session.valid())
        return;
    if (o == KeyChecker::Valid) {
        m_attempt = 0;
        emit partRecognized(m_session.chunks[idx].ms);
        const bool invented = m_weak.contains(idx) && isSilenceHallucination(text);
        m_store->setText(m_session, idx, invented ? QString() : text);
        if (m_problem == Offline || m_problem == ServiceError)
            setProblem(NoProblem);
        emit chunksChanged();
        sendNext();
        maybeFinish();
        return;
    }
    const bool transient = o == KeyChecker::Offline || o == KeyChecker::Failed;
    if (transient && m_attempt < m_retryDelays.size()) {
        m_retryTimer.start(m_retryDelays[m_attempt++]);
        emit chunksChanged();
        return;
    }
    m_halted = true;
    setProblem(o == KeyChecker::Invalid ? BadKey
             : o == KeyChecker::NoFunds ? NoFunds
             : o == KeyChecker::Offline ? Offline : ServiceError);
    emit chunksChanged();
    if (m_state == Finishing)
        park();
}

void Dictation::park()
{
    // Nothing is lost: the parts stay on disk and are offered again (SPEC 5).
    m_session = {};
    resetLive();
    m_halted = false;
    emit chunksChanged();
    setState(Idle);
    scanPending();
}

void Dictation::maybeFinish()
{
    if (m_state != Finishing || m_halted || m_tr.busy() || !m_session.allDone())
        return;
    const QString text = m_session.text();
    const QString src = m_source;
    m_lastDurationMs = m_session.durationMs();
    m_store->remove(m_session);
    m_session = {};
    resetLive();
    emit chunksChanged();
    setState(Idle);
    if (text.trimmed().isEmpty())
        emit noSpeech(src);
    emit finished(text, src);
}

bool Dictation::isSilenceHallucination(const QString &text)
{
    // Lower case letters and digits only, single spaces: "Продолжение следует..." -> "продолжение следует".
    QString n;
    for (const QChar c : text.toLower()) {
        if (c.isLetterOrNumber())
            n += c;
        else if (!n.isEmpty() && !n.endsWith(QLatin1Char(' ')))
            n += QLatin1Char(' ');
    }
    n = n.trimmed().replace(QChar(0x0451), QChar(0x0435)); // ё -> е
    if (n.isEmpty())
        return true;
    // Subtitle credits and video endings from the recognizer's training data.
    static const QStringList exact{
        QStringLiteral("продолжение следует"),
        QStringLiteral("спасибо за просмотр"),
        QStringLiteral("подписывайтесь на канал"),
        QStringLiteral("thank you for watching"),
        QStringLiteral("thanks for watching"),
        QStringLiteral("please subscribe"),
        QStringLiteral("субтитры сделал dimatorzok"),
        QStringLiteral("субтитры создавал dimatorzok"),
    };
    if (exact.contains(n))
        return true;
    static const QStringList anywhere{QStringLiteral("dimatorzok"), QStringLiteral("amara org"),
                                      QStringLiteral("редактор субтитров"), QStringLiteral("корректор а егорова")};
    for (const QString &a : anywhere)
        if (n.contains(a))
            return true;
    return false;
}

bool Dictation::transcribeSamples(const QVector<float> &samples, const QString &source)
{
    if (m_state != Idle)
        return false;
    setSource(source);
    if (m_key().trimmed().isEmpty()) {
        setProblem(NoKey);
        return false;
    }
    m_cfg = m_config();
    m_session = m_store->create(m_cfg.language);
    if (!m_session.valid())
        return false;
    resetLive();
    m_halted = false;
    m_attempt = 0;
    setProblem(NoProblem);
    m_source = source;
    m_buf = samples;
    const int target = m_cfg.chunkMs * kRate / 1000;
    while (m_buf.size() >= target + kLookAhead)
        cutChunk(dsp::quietestCut(m_buf, target - kLookBack, target + kLookAhead));
    if (m_buf.size() >= kMinTail)
        cutChunk(int(m_buf.size()));
    m_buf.clear();
    m_store->clearLive(m_session);
    m_samples = samples.size();
    setState(Finishing);
    sendNext();
    maybeFinish();
    return true;
}

void Dictation::scanPending()
{
    m_pending.clear();
    for (ChunkStore::Session s : m_store->pending()) {
        if (s.id == m_session.id)
            continue;
        // A part that was still being recorded when the program closed becomes a normal part.
        const QVector<float> live = m_store->readLive(s);
        if (live.size() >= kMinTail) {
            const QByteArray ogg = encode(live, 0, int(live.size()));
            if (!ogg.isEmpty())
                m_store->addChunk(s, ogg, qint64(live.size()) * 1000 / kRate);
        }
        m_store->clearLive(s);
        if (s.chunks.isEmpty()) {
            m_store->remove(s);
            continue;
        }
        m_pending.append(s);
    }
    emit pendingChanged();
}

bool Dictation::recognizePending(const QString &id)
{
    if (m_state != Idle)
        return false;
    for (int i = 0; i < m_pending.size(); ++i) {
        if (m_pending[i].id != id)
            continue;
        m_session = m_store->load(id);
        m_pending.removeAt(i);
        emit pendingChanged();
        if (!m_session.valid())
            return false;
        m_cfg = m_config();
        resetLive();
        m_halted = false;
        m_attempt = 0;
        setProblem(NoProblem);
        m_source = QStringLiteral("recovery");
        m_samples = m_session.durationMs() * kRate / 1000;
        setState(Finishing);
        emit chunksChanged();
        sendNext();
        maybeFinish();
        return true;
    }
    return false;
}

void Dictation::deletePending(const QString &id)
{
    for (int i = 0; i < m_pending.size(); ++i)
        if (m_pending[i].id == id) {
            m_store->remove(m_pending[i]);
            m_pending.removeAt(i);
            emit pendingChanged();
            return;
        }
}
