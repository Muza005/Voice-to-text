#pragma once

#include <QVector>

// Small signal helpers for speech: everything works on mono float samples in -1..1.
namespace dsp {

constexpr int kRate = 16000; // what we record, compress and send

// Streaming resampler to 16 kHz. When the input rate is higher it averages over the step,
// which is enough of a low-pass for speech recognition.
class Resampler
{
public:
    explicit Resampler(int inRate = kRate);
    int inRate() const { return m_in; }
    QVector<float> push(const float *data, int count);

private:
    int m_in;
    double m_step;
    double m_pos = 0; // position of the next output sample in m_buf
    QVector<float> m_buf;
};

// Root mean square of samples [from, to).
float rms(const QVector<float> &s, int from, int to);

// Where to cut speech between `from` and `to`: the middle of the quietest 200 ms stretch,
// measured in 20 ms frames. Ties go to the later stretch so parts stay close to the set length.
int quietestCut(const QVector<float> &s, int from, int to, int rate = kRate);

// Loudness for the live wave: 0 for silence, 1 for loud speech, perceptually spread.
float waveLevel(float rmsValue);

} // namespace dsp
