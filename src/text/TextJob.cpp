#include "text/TextJob.h"

#include <QRegularExpression>

TextJob::TextJob(std::function<QString()> key, QObject *parent)
    : QObject(parent)
    , m_key(std::move(key))
{
}

TextJob::~TextJob()
{
    for (auto &s : m_slots)
        s->client->abort(); // the clients are children and go with this object
}

void TextJob::dropSlots()
{
    // Clients may be in the middle of emitting done(): never delete them directly.
    for (auto &s : m_slots) {
        disconnect(s->client, nullptr, this, nullptr);
        s->client->abort();
        s->client->deleteLater();
    }
    m_slots.clear();
}

int TextJob::doneCount() const
{
    int n = 0;
    for (const Part &p : m_parts)
        n += p.done;
    return n;
}

QString TextJob::partial() const
{
    // Everything finished from the start, in order: the result grows without gaps.
    QString out;
    for (const Part &p : m_parts) {
        if (!p.done)
            break;
        out += p.result + p.tail;
    }
    return out;
}

void TextJob::setBusy(bool b)
{
    if (m_busy == b)
        return;
    m_busy = b;
    emit busyChanged();
}

void TextJob::setProblem(Problem p)
{
    if (m_problem == p)
        return;
    m_problem = p;
    emit problemChanged();
}

bool TextJob::run(const QString &source, const QVariantMap &params)
{
    cancel();
    const QString t = source.trimmed();
    if (t.isEmpty())
        return false;
    if (t.size() > kMaxChars) {
        setProblem(TooLong);
        return false;
    }
    if (m_key().trimmed().isEmpty()) {
        setProblem(NoKey);
        return false;
    }
    setProblem(NoProblem);
    ++m_generation;
    m_params = params;
    m_req = {};
    m_req.mode = params.value(QStringLiteral("mode"), QStringLiteral("paraphrase")).toString();
    m_req.lengthPercent = std::clamp(params.value(QStringLiteral("length"), 100).toInt(), 25, 175);
    m_req.autoLength = params.value(QStringLiteral("auto")).toBool();
    m_req.strength = params.value(QStringLiteral("strength"), QStringLiteral("notable")).toString();
    m_req.target = params.value(QStringLiteral("target"), QStringLiteral("en")).toString();
    m_req.script = params.value(QStringLiteral("script"), QStringLiteral("latin")).toString();
    m_model = text::modelFor(m_req.mode);

    m_parts.clear();
    static const QRegularExpression trailing(QStringLiteral("\\s+$"));
    for (const QString &chunk : text::split(t)) {
        Part p;
        const auto m = trailing.match(chunk);
        p.tail = m.hasMatch() ? m.captured() : QString();
        p.source = chunk.left(chunk.size() - p.tail.size());
        m_parts.push_back(std::move(p));
    }
    dropSlots();
    for (int i = 0; i < std::min<int>(kParallel, int(m_parts.size())); ++i) {
        auto slot = std::make_unique<Slot>();
        slot->client = new TextClient(this);
        slot->client->setBaseUrl(m_base);
        Slot *raw = slot.get();
        connect(slot->client, &TextClient::done, this, [this, raw](const TextClient::Result &r) { onDone(raw, r); });
        m_slots.push_back(std::move(slot));
    }
    setBusy(true);
    emit progressChanged();
    pump();
    return true;
}

void TextJob::cancel()
{
    ++m_generation;
    dropSlots();
    if (!m_parts.empty()) {
        m_parts.clear();
        emit progressChanged();
    }
    setBusy(false);
}

void TextJob::pump()
{
    for (auto &slot : m_slots) {
        if (slot->part >= 0)
            continue;
        int next = -1;
        for (int i = 0; i < int(m_parts.size()); ++i)
            if (!m_parts[size_t(i)].done && !m_parts[size_t(i)].sending) {
                next = i;
                break;
            }
        if (next < 0)
            return;
        Part &p = m_parts[size_t(next)];
        p.sending = true;
        slot->part = next;
        // Parts run side by side, so the context is the end of the previous *source* part.
        const QString prev = next > 0 ? m_parts[size_t(next - 1)].source.right(200) : QString();
        slot->client->send(m_key(), m_model, text::instructions(m_req, int(p.source.size()), prev), p.source);
    }
}

void TextJob::onDone(Slot *slot, const TextClient::Result &r)
{
    const int idx = slot->part;
    slot->part = -1;
    if (idx < 0 || idx >= int(m_parts.size()))
        return;
    Part &p = m_parts[size_t(idx)];
    p.sending = false;
    if (r.inputTokens || r.outputTokens) {
        if (m_usage)
            m_usage(m_req.mode, m_model, double(r.inputTokens + r.outputTokens), text::cost(m_model, r.inputTokens, r.outputTokens));
    }
    if (r.outcome == KeyChecker::Valid) {
        p.result = r.text;
        p.done = true;
        emit progressChanged();
        if (doneCount() == int(m_parts.size())) {
            const QString result = partial().trimmed();
            dropSlots();
            setBusy(false);
            emit finished(result, m_params);
            return;
        }
        pump();
        return;
    }
    const bool transient = r.outcome == KeyChecker::Offline || r.outcome == KeyChecker::Failed;
    if (transient && p.attempts < m_retryDelays.size()) {
        const quint64 gen = m_generation;
        QTimer::singleShot(m_retryDelays[p.attempts++], this, [this, gen] {
            if (gen == m_generation)
                pump();
        });
        return;
    }
    fail(r.outcome == KeyChecker::Invalid ? BadKey
         : r.outcome == KeyChecker::NoFunds ? NoFunds
         : r.outcome == KeyChecker::Offline ? Offline : ServiceError);
}

void TextJob::fail(Problem p)
{
    ++m_generation;
    dropSlots();
    setProblem(p);
    setBusy(false);
}
