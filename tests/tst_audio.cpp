#include "audio/Dsp.h"
#include "audio/OggOpusEncoder.h"

#include <opus.h>

#include <QTest>
#include <QtEndian>

#include <cmath>
#include <numbers>

namespace {
QVector<float> tone(int n, float amp, int rate = 16000, float hz = 440)
{
    QVector<float> s(n);
    for (int i = 0; i < n; ++i)
        s[i] = amp * std::sin(2 * std::numbers::pi_v<float> * hz * i / rate);
    return s;
}

struct Page {
    quint8 flags;
    quint64 granule;
    quint32 seq;
    QVector<QByteArray> packets;
};

// Minimal Ogg reader for checking our own output; fails the test on a bad CRC.
QVector<Page> readPages(const QByteArray &ogg, bool *ok)
{
    QVector<Page> pages;
    *ok = true;
    qsizetype at = 0;
    QByteArray carry;
    while (at < ogg.size()) {
        if (ogg.mid(at, 4) != "OggS") {
            *ok = false;
            return pages;
        }
        const int nseg = quint8(ogg[at + 26]);
        int body = 0;
        for (int i = 0; i < nseg; ++i)
            body += quint8(ogg[at + 27 + i]);
        const qsizetype len = 27 + nseg + body;
        QByteArray page = ogg.mid(at, len);
        const quint32 stored = qFromLittleEndian<quint32>(page.constData() + 22);
        page.replace(22, 4, QByteArray(4, '\0'));
        if (OggOpusEncoder::crc(page.constData(), int(page.size())) != stored)
            *ok = false;
        Page p;
        p.flags = quint8(ogg[at + 5]);
        p.granule = qFromLittleEndian<quint64>(ogg.constData() + at + 6);
        p.seq = qFromLittleEndian<quint32>(ogg.constData() + at + 18);
        qsizetype off = at + 27 + nseg;
        for (int i = 0; i < nseg; ++i) {
            const int l = quint8(ogg[at + 27 + i]);
            carry.append(ogg.mid(off, l));
            off += l;
            if (l < 255) {
                p.packets.append(carry);
                carry.clear();
            }
        }
        pages.append(p);
        at += len;
    }
    return pages;
}
} // namespace

class TstAudio : public QObject
{
    Q_OBJECT
private slots:
    void resamplerKeepsDurationAndPitch()
    {
        for (int rate : {48000, 44100, 22050, 16000, 8000}) {
            dsp::Resampler r(rate);
            const QVector<float> in = tone(rate, 0.5f, rate, 300);
            QVector<float> out;
            // Feed in odd-sized blocks like a real device does.
            for (int at = 0; at < in.size(); at += 777)
                out += r.push(in.constData() + at, int(qMin<qsizetype>(777, in.size() - at)));
            QVERIFY2(std::abs(int(out.size()) - 16000) < 40, qPrintable(QString::number(out.size())));
            // Count zero crossings: 300 Hz gives about 600 per second.
            int zc = 0;
            for (int i = 1; i < out.size(); ++i)
                zc += (out[i - 1] < 0) != (out[i] < 0);
            QVERIFY2(std::abs(zc - 600) < 8, qPrintable(QStringLiteral("%1 Hz: %2").arg(rate).arg(zc)));
        }
    }

    void quietestCutFindsThePause()
    {
        // 3 s of speech-like tone, 0.4 s of silence at 3.0..3.4 s, then tone again.
        QVector<float> s = tone(16000 * 3, 0.4f);
        s += QVector<float>(16000 * 4 / 10, 0.f);
        s += tone(16000 * 3, 0.4f);
        const int cut = dsp::quietestCut(s, 16000, 16000 * 6);
        QVERIFY2(cut > 16000 * 3 && cut < 16000 * 34 / 10, qPrintable(QString::number(cut)));
        // Too short a window: cut at its end.
        QCOMPARE(dsp::quietestCut(s, 100, 200), 200);
    }

    void speechCheckTellsSilenceFromQuietSpeech()
    {
        // Deterministic noise in -amp..amp (RMS about amp / 1.7).
        auto noise = [](int n, float amp) {
            QVector<float> s(n);
            quint32 x = 12345;
            for (int i = 0; i < n; ++i) {
                x = x * 1664525u + 1013904223u;
                s[i] = amp * (float(x >> 8) / float(1 << 23) - 1.f);
            }
            return s;
        };
        auto mix = [](QVector<float> a, const QVector<float> &b, int at) {
            for (int i = 0; i < b.size() && at + i < a.size(); ++i)
                a[at + i] += b[i];
            return a;
        };
        // Digital silence and a quiet room (-60 dBFS) for 8 s: no speech.
        QVERIFY(!dsp::hasSpeech(QVector<float>(16000 * 8, 0.f), 0, 16000 * 8));
        const QVector<float> room = noise(16000 * 8, 0.0017f);
        QVERIFY(!dsp::hasSpeech(room, 0, room.size()));
        // An even hiss well above the floor (about -40 dBFS) is still not speech.
        const QVector<float> hiss = noise(16000 * 8, 0.017f);
        QVERIFY(!dsp::hasSpeech(hiss, 0, hiss.size()));
        // A single click is not speech either.
        QVERIFY(!dsp::hasSpeech(mix(room, tone(16 * 40, 0.5f), 16000 * 4), 0, room.size()));
        // Quiet speech: 0.4 s at about -45 dBFS in the quiet room counts.
        const QVector<float> quiet = mix(room, tone(16000 * 4 / 10, 0.008f), 16000 * 3);
        QVERIFY(dsp::hasSpeech(quiet, 0, quiet.size()));
        QVERIFY(dsp::speechStats(quiet, 0, quiet.size()).voicedMs >= 380);
        // Speech over the hiss counts too, and so does loud sound with no pauses at all.
        QVERIFY(dsp::hasSpeech(mix(hiss, tone(16000, 0.1f), 16000 * 2), 0, hiss.size()));
        const QVector<float> loud = tone(16000 * 5, 0.3f);
        QVERIFY(dsp::hasSpeech(loud, 0, loud.size()));
        QCOMPARE(dsp::speechStats(loud, 0, loud.size()).voicedMs, 5000);
        // Empty range.
        QCOMPARE(dsp::speechStats(loud, 10, 10).voicedMs, 0);
    }

    void waveLevelRange()
    {
        QCOMPARE(dsp::waveLevel(0), 0.f);
        QVERIFY(dsp::waveLevel(0.001f) < 0.1f);
        QCOMPARE(dsp::waveLevel(1.f), 1.f);
        QVERIFY(dsp::waveLevel(0.05f) > 0.3f);
    }

    void oggOpusIsValidAndDecodes()
    {
        OggOpusEncoder enc;
        QVERIFY(enc.isValid());
        const QVector<float> in = tone(16000 * 3 + 123, 0.3f); // not a whole number of frames
        enc.write(in.constData(), 5000);
        enc.write(in.constData() + 5000, int(in.size()) - 5000);
        const QByteArray ogg = enc.finish();
        QVERIFY(ogg.size() > 3000);
        QVERIFY2(ogg.size() < 16000 * 3, "24 kbit/s should give about 9 KB for 3 s");

        bool ok = false;
        const QVector<Page> pages = readPages(ogg, &ok);
        QVERIFY(ok);
        QVERIFY(pages.size() >= 4);
        QCOMPARE(pages.first().flags, quint8(0x02));
        QCOMPARE(pages.last().flags, quint8(0x04));
        QVERIFY(pages[0].packets.first().startsWith("OpusHead"));
        QVERIFY(pages[1].packets.first().startsWith("OpusTags"));
        for (int i = 0; i < pages.size(); ++i)
            QCOMPARE(pages[i].seq, quint32(i));
        const int preSkip = qFromLittleEndian<quint16>(pages[0].packets.first().constData() + 10);
        // The final granule is exactly the real length at 48 kHz plus pre-skip.
        QCOMPARE(pages.last().granule, quint64(in.size()) * 3 + quint64(preSkip));
        for (int i = 3; i < pages.size(); ++i)
            QVERIFY(pages[i].granule >= pages[i - 1].granule);

        // Decode everything back and check it is the same tone, not noise.
        int err = 0;
        OpusDecoder *dec = opus_decoder_create(16000, 1, &err);
        QCOMPARE(err, OPUS_OK);
        QVector<float> out;
        for (int i = 2; i < pages.size(); ++i)
            for (const QByteArray &p : pages[i].packets) {
                float pcm[960];
                const int n = opus_decode_float(dec, reinterpret_cast<const unsigned char *>(p.constData()), int(p.size()), pcm, 960, 0);
                QVERIFY(n > 0);
                out += QVector<float>(pcm, pcm + n);
            }
        opus_decoder_destroy(dec);
        const int skip = preSkip / 3;
        QVERIFY(out.size() >= in.size() + skip);
        const float r = dsp::rms(out, skip + 1600, skip + 16000 * 2);
        QVERIFY2(std::abs(r - 0.3f / std::sqrt(2.f)) < 0.04f, qPrintable(QString::number(r)));
    }
};

QTEST_GUILESS_MAIN(TstAudio)
#include "tst_audio.moc"
