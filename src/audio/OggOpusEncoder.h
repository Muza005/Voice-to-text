#pragma once

#include <QByteArray>
#include <QVector>

struct OpusEncoder;

// Compresses 16 kHz mono speech into an Ogg Opus file (RFC 7845) in memory.
// 24 kbit/s: one minute is about 180 KB instead of 5.6 MB of 48 kHz WAV.
class OggOpusEncoder
{
public:
    OggOpusEncoder();
    ~OggOpusEncoder();
    OggOpusEncoder(const OggOpusEncoder &) = delete;
    OggOpusEncoder &operator=(const OggOpusEncoder &) = delete;

    bool isValid() const { return m_enc != nullptr; }
    void write(const float *samples, int count);
    void write(const QVector<float> &samples) { write(samples.constData(), int(samples.size())); }
    // Pads the last frame, closes the stream and returns the whole file. The encoder is spent after this.
    QByteArray finish();

    static quint32 crc(const char *data, int size);

private:
    void encodeFrame(const float *frame);
    void flushPage(bool last);
    void appendPage(const QByteArray &body, const QVector<int> &lacing, quint64 granule, quint8 flags);

    OpusEncoder *m_enc = nullptr;
    QByteArray m_out;
    QVector<float> m_pending;
    QVector<QByteArray> m_packets;
    quint64 m_samples = 0;   // input samples encoded, padding included
    quint64 m_real = 0;      // input samples actually given
    int m_preSkip = 0;       // in 48 kHz samples
    quint32 m_serial = 0x56544f50; // "VTOP"
    quint32 m_seq = 0;
    bool m_finished = false;
};
