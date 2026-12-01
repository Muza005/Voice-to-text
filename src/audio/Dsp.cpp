#include "audio/Dsp.h"

#include <algorithm>
#include <cmath>

namespace dsp {

Resampler::Resampler(int inRate)
    : m_in(inRate > 0 ? inRate : kRate)
    , m_step(double(m_in) / kRate)
{
}

QVector<float> Resampler::push(const float *data, int count)
{
    if (m_in == kRate)
        return QVector<float>(data, data + count);
    m_buf.append(QVector<float>(data, data + count));
    QVector<float> out;
    out.reserve(int(m_buf.size() / m_step) + 1);
    const double half = std::max(0.5, m_step / 2);
    while (m_pos + half + 1 < m_buf.size()) {
        if (m_step > 1) {
            const int a = std::max(0, int(std::floor(m_pos - half + 0.5)));
            const int b = std::min(int(m_buf.size()), int(std::floor(m_pos + half + 0.5)));
            double sum = 0;
            for (int i = a; i < b; ++i)
                sum += m_buf[i];
            out.append(b > a ? float(sum / (b - a)) : 0.f);
        } else {
            const int i = int(m_pos);
            const double f = m_pos - i;
            out.append(float(m_buf[i] * (1 - f) + m_buf[i + 1] * f));
        }
        m_pos += m_step;
    }
    // Keep a little history for the averaging window of the next call.
    const int drop = std::max(0, int(m_pos - half) - 1);
    if (drop > 0) {
        m_buf.remove(0, drop);
        m_pos -= drop;
    }
    return out;
}

float rms(const QVector<float> &s, int from, int to)
{
    from = std::clamp(from, 0, int(s.size()));
    to = std::clamp(to, from, int(s.size()));
    if (to == from)
        return 0;
    double sum = 0;
    for (int i = from; i < to; ++i)
        sum += double(s[i]) * s[i];
    return float(std::sqrt(sum / (to - from)));
}

int quietestCut(const QVector<float> &s, int from, int to, int rate)
{
    from = std::clamp(from, 0, int(s.size()));
    to = std::clamp(to, from, int(s.size()));
    const int frame = rate / 50;   // 20 ms
    const int span = 10;           // 10 frames = 200 ms
    const int frames = (to - from) / frame;
    if (frames < span)
        return to;
    QVector<double> e(frames);
    for (int f = 0; f < frames; ++f) {
        double sum = 0;
        const int a = from + f * frame;
        for (int i = a; i < a + frame; ++i)
            sum += double(s[i]) * s[i];
        e[f] = sum;
    }
    double win = 0;
    for (int f = 0; f < span; ++f)
        win += e[f];
    double best = win;
    int bestAt = 0;
    for (int f = span; f < frames; ++f) {
        win += e[f] - e[f - span];
        if (win <= best) {
            best = win;
            bestAt = f - span + 1;
        }
    }
    return from + (bestAt + span / 2) * frame;
}

float waveLevel(float r)
{
    // -60 dB .. -12 dB mapped to 0..1.
    if (r <= 1e-6f)
        return 0;
    const float db = 20.f * std::log10(r);
    return std::clamp((db + 60.f) / 48.f, 0.f, 1.f);
}

} // namespace dsp
