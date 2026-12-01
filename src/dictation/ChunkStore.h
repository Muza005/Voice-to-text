#pragma once

#include <QDateTime>
#include <QString>
#include <QVector>

// Recordings that are not recognized yet, on disk (SPEC 5 and 11):
//   <root>/<session id>/session.json   language, parts and their texts
//   <root>/<session id>/0001.ogg ...   parts waiting for recognition, deleted once recognized
//   <root>/<session id>/live.pcm       the part being recorded now, 16-bit 16 kHz mono,
//                                      so a crash loses at most about a second
// A session folder disappears when all of its parts are recognized and delivered.
class ChunkStore
{
public:
    struct Chunk {
        QString file;
        qint64 ms = 0;
        bool done = false;
        QString text;
    };
    struct Session {
        QString id;
        QString dir;
        QString language;
        QDateTime created;
        QVector<Chunk> chunks;
        bool valid() const { return !id.isEmpty(); }
        qint64 durationMs() const;
        bool allDone() const;
        QString text() const;
    };

    explicit ChunkStore(const QString &root);
    static QString defaultRoot();
    QString root() const { return m_root; }

    Session create(const QString &language);
    bool addChunk(Session &s, const QByteArray &ogg, qint64 ms);
    bool setText(Session &s, int index, const QString &text);
    QByteArray readChunk(const Session &s, int index) const;

    void appendLive(const Session &s, const QVector<float> &samples);
    void clearLive(const Session &s);
    QVector<float> readLive(const Session &s) const;

    Session load(const QString &id) const;
    // Sessions left from earlier runs, oldest first.
    QVector<Session> pending() const;
    void remove(const Session &s);

private:
    bool save(const Session &s) const;
    QString m_root;
};
