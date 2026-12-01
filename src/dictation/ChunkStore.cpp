#include "dictation/ChunkStore.h"

#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

#include <algorithm>
#include <cmath>

qint64 ChunkStore::Session::durationMs() const
{
    qint64 ms = 0;
    for (const Chunk &c : chunks)
        ms += c.ms;
    return ms;
}

bool ChunkStore::Session::allDone() const
{
    return std::all_of(chunks.begin(), chunks.end(), [](const Chunk &c) { return c.done; });
}

QString ChunkStore::Session::text() const
{
    QStringList parts;
    for (const Chunk &c : chunks)
        if (c.done && !c.text.trimmed().isEmpty())
            parts << c.text.trimmed();
    return parts.join(QLatin1Char(' '));
}

ChunkStore::ChunkStore(const QString &root)
    : m_root(root)
{
    QDir().mkpath(m_root);
}

QString ChunkStore::defaultRoot()
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/pending");
}

ChunkStore::Session ChunkStore::create(const QString &language)
{
    Session s;
    s.id = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss-"))
         + QUuid::createUuid().toString(QUuid::Id128).left(6);
    s.dir = m_root + QLatin1Char('/') + s.id;
    s.language = language;
    s.created = QDateTime::currentDateTime();
    if (!QDir().mkpath(s.dir) || !save(s))
        return {};
    return s;
}

bool ChunkStore::addChunk(Session &s, const QByteArray &ogg, qint64 ms)
{
    Chunk c;
    c.file = QStringLiteral("%1.ogg").arg(s.chunks.size() + 1, 4, 10, QLatin1Char('0'));
    c.ms = ms;
    QSaveFile f(s.dir + QLatin1Char('/') + c.file);
    if (!f.open(QIODevice::WriteOnly) || f.write(ogg) != ogg.size() || !f.commit())
        return false;
    s.chunks.append(c);
    return save(s);
}

bool ChunkStore::setText(Session &s, int index, const QString &text)
{
    if (index < 0 || index >= s.chunks.size())
        return false;
    Chunk &c = s.chunks[index];
    c.text = text;
    c.done = true;
    if (!save(s))
        return false;
    QFile::remove(s.dir + QLatin1Char('/') + c.file);
    return true;
}

QByteArray ChunkStore::readChunk(const Session &s, int index) const
{
    if (index < 0 || index >= s.chunks.size())
        return {};
    QFile f(s.dir + QLatin1Char('/') + s.chunks[index].file);
    return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
}

void ChunkStore::appendLive(const Session &s, const QVector<float> &samples)
{
    QFile f(s.dir + QStringLiteral("/live.pcm"));
    if (!f.open(QIODevice::Append))
        return;
    QByteArray raw(samples.size() * 2, Qt::Uninitialized);
    auto *out = reinterpret_cast<qint16 *>(raw.data());
    for (qsizetype i = 0; i < samples.size(); ++i)
        out[i] = qint16(std::lround(std::clamp(samples[i], -1.f, 1.f) * 32767.f));
    f.write(raw);
}

void ChunkStore::clearLive(const Session &s)
{
    QFile::remove(s.dir + QStringLiteral("/live.pcm"));
}

QVector<float> ChunkStore::readLive(const Session &s) const
{
    QFile f(s.dir + QStringLiteral("/live.pcm"));
    if (!f.open(QIODevice::ReadOnly))
        return {};
    const QByteArray raw = f.readAll();
    QVector<float> out(raw.size() / 2);
    const auto *in = reinterpret_cast<const qint16 *>(raw.constData());
    for (qsizetype i = 0; i < out.size(); ++i)
        out[i] = in[i] / 32768.f;
    return out;
}

bool ChunkStore::save(const Session &s) const
{
    QJsonArray chunks;
    for (const Chunk &c : s.chunks)
        chunks.append(QJsonObject{{QStringLiteral("file"), c.file},
                                  {QStringLiteral("ms"), double(c.ms)},
                                  {QStringLiteral("done"), c.done},
                                  {QStringLiteral("text"), c.text}});
    const QJsonObject root{{QStringLiteral("id"), s.id},
                           {QStringLiteral("language"), s.language},
                           {QStringLiteral("created"), s.created.toString(Qt::ISODate)},
                           {QStringLiteral("chunks"), chunks}};
    QSaveFile f(s.dir + QStringLiteral("/session.json"));
    if (!f.open(QIODevice::WriteOnly))
        return false;
    f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
    return f.commit();
}

ChunkStore::Session ChunkStore::load(const QString &id) const
{
    Session s;
    const QString dir = m_root + QLatin1Char('/') + id;
    QFile f(dir + QStringLiteral("/session.json"));
    if (!f.open(QIODevice::ReadOnly))
        return s;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (o.value(QStringLiteral("id")).toString() != id)
        return s;
    s.id = id;
    s.dir = dir;
    s.language = o.value(QStringLiteral("language")).toString();
    s.created = QDateTime::fromString(o.value(QStringLiteral("created")).toString(), Qt::ISODate);
    for (const QJsonValue &v : o.value(QStringLiteral("chunks")).toArray()) {
        const QJsonObject c = v.toObject();
        s.chunks.append({c.value(QStringLiteral("file")).toString(), qint64(c.value(QStringLiteral("ms")).toDouble()),
                         c.value(QStringLiteral("done")).toBool(), c.value(QStringLiteral("text")).toString()});
    }
    return s;
}

QVector<ChunkStore::Session> ChunkStore::pending() const
{
    QVector<Session> out;
    const QStringList ids = QDir(m_root).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QString &id : ids) {
        Session s = load(id);
        if (s.valid())
            out.append(s);
        else
            QDir(m_root + QLatin1Char('/') + id).removeRecursively(); // broken leftovers
    }
    return out;
}

void ChunkStore::remove(const Session &s)
{
    if (s.valid())
        QDir(s.dir).removeRecursively();
}
