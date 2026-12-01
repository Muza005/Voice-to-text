#include "audio/OggOpusEncoder.h"
#include "audio/Dsp.h"

#include <opus.h>

#include <QtEndian>

namespace {
constexpr int kFrame = dsp::kRate / 50; // 20 ms
constexpr int kPacketsPerPage = 50;     // one second per page
constexpr int kScale = 48000 / dsp::kRate;

void putLE16(QByteArray &b, quint16 v) { char c[2]; qToLittleEndian(v, c); b.append(c, 2); }
void putLE32(QByteArray &b, quint32 v) { char c[4]; qToLittleEndian(v, c); b.append(c, 4); }

quint32 crcTable(int i)
{
    static quint32 table[256];
    static bool ready = false;
    if (!ready) {
        for (quint32 n = 0; n < 256; ++n) {
            quint32 r = n << 24;
            for (int k = 0; k < 8; ++k)
                r = (r & 0x80000000u) ? (r << 1) ^ 0x04c11db7u : (r << 1);
            table[n] = r;
        }
        ready = true;
    }
    return table[i];
}
} // namespace

quint32 OggOpusEncoder::crc(const char *data, int size)
{
    quint32 c = 0;
    for (int i = 0; i < size; ++i)
        c = (c << 8) ^ crcTable(int(((c >> 24) ^ quint8(data[i])) & 0xff));
    return c;
}

OggOpusEncoder::OggOpusEncoder()
{
    int err = 0;
    m_enc = opus_encoder_create(dsp::kRate, 1, OPUS_APPLICATION_VOIP, &err);
    if (err != OPUS_OK) {
        m_enc = nullptr;
        return;
    }
    opus_encoder_ctl(m_enc, OPUS_SET_BITRATE(24000));
    opus_encoder_ctl(m_enc, OPUS_SET_SIGNAL(OPUS_SIGNAL_VOICE));
    opus_encoder_ctl(m_enc, OPUS_SET_COMPLEXITY(8));
    opus_int32 lookahead = 0;
    opus_encoder_ctl(m_enc, OPUS_GET_LOOKAHEAD(&lookahead));
    m_preSkip = int(lookahead) * kScale;

    QByteArray head("OpusHead", 8);
    head.append(char(1));                 // version
    head.append(char(1));                 // channels
    putLE16(head, quint16(m_preSkip));
    putLE32(head, dsp::kRate);            // original rate, informational
    putLE16(head, 0);                     // gain
    head.append(char(0));                 // mapping family
    appendPage(head, {int(head.size())}, 0, 0x02);

    QByteArray tags("OpusTags", 8);
    const QByteArray vendor("Voice to text");
    putLE32(tags, quint32(vendor.size()));
    tags.append(vendor);
    putLE32(tags, 0);
    appendPage(tags, {int(tags.size())}, 0, 0);
}

OggOpusEncoder::~OggOpusEncoder()
{
    if (m_enc)
        opus_encoder_destroy(m_enc);
}

void OggOpusEncoder::write(const float *samples, int count)
{
    if (!m_enc || m_finished || count <= 0)
        return;
    m_real += quint64(count);
    m_pending.append(QVector<float>(samples, samples + count));
    int at = 0;
    while (m_pending.size() - at >= kFrame) {
        encodeFrame(m_pending.constData() + at);
        at += kFrame;
    }
    m_pending.remove(0, at);
}

void OggOpusEncoder::encodeFrame(const float *frame)
{
    unsigned char packet[1500];
    const int n = opus_encode_float(m_enc, frame, kFrame, packet, sizeof packet);
    if (n < 0)
        return;
    m_samples += kFrame;
    m_packets.append(QByteArray(reinterpret_cast<const char *>(packet), n));
    if (m_packets.size() >= kPacketsPerPage)
        flushPage(false);
}

void OggOpusEncoder::flushPage(bool last)
{
    QByteArray body;
    QVector<int> lacing;
    for (const QByteArray &p : std::as_const(m_packets)) {
        body.append(p);
        int left = int(p.size());
        while (left >= 255) {
            lacing.append(255);
            left -= 255;
        }
        lacing.append(left);
    }
    m_packets.clear();
    // The last page's granule tells the decoder to drop the padding we added.
    quint64 granule = m_samples * kScale + quint64(m_preSkip);
    if (last)
        granule = m_real * kScale + quint64(m_preSkip);
    appendPage(body, lacing, granule, last ? 0x04 : 0);
}

void OggOpusEncoder::appendPage(const QByteArray &body, const QVector<int> &lacing, quint64 granule, quint8 flags)
{
    QByteArray page("OggS", 4);
    page.append(char(0));
    page.append(char(flags));
    char g[8];
    qToLittleEndian(granule, g);
    page.append(g, 8);
    putLE32(page, m_serial);
    putLE32(page, m_seq++);
    putLE32(page, 0); // CRC, filled below
    page.append(char(lacing.size()));
    for (int l : lacing)
        page.append(char(l));
    page.append(body);
    char c[4];
    qToLittleEndian(crc(page.constData(), int(page.size())), c);
    page.replace(22, 4, c, 4);
    m_out.append(page);
}

QByteArray OggOpusEncoder::finish()
{
    if (!m_enc || m_finished)
        return m_out;
    // Flush the encoder's lookahead with silence, then the remainder of the last frame.
    const int tail = int(m_preSkip / kScale);
    QVector<float> pad(kFrame - int(m_pending.size()) % kFrame + ((tail + kFrame - 1) / kFrame) * kFrame, 0.f);
    m_pending.append(pad);
    for (int at = 0; at + kFrame <= m_pending.size(); at += kFrame) {
        // These frames go to the final page whole, so no page ends inside the padding.
        // At 24 kbit/s a packet is about 60 bytes: well under the 255 segments of a page.
        unsigned char packet[1500];
        const int n = opus_encode_float(m_enc, m_pending.constData() + at, kFrame, packet, sizeof packet);
        if (n < 0)
            break;
        m_samples += kFrame;
        m_packets.append(QByteArray(reinterpret_cast<const char *>(packet), n));
    }
    m_pending.clear();
    flushPage(true);
    m_finished = true;
    return m_out;
}
