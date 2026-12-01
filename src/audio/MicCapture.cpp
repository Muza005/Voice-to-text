#include "audio/MicCapture.h"

#include <QAudioDevice>
#include <QAudioSource>
#include <QMediaDevices>
#include <QVariantMap>

#include <cstring>

MicCapture::MicCapture(QObject *parent)
    : AudioInput(parent)
{
}

MicCapture::~MicCapture()
{
    stop();
}

QVariantList MicCapture::devices()
{
    QVariantList out;
    out.append(QVariantMap{{QStringLiteral("id"), QString()}, {QStringLiteral("name"), QString()}});
    for (const QAudioDevice &d : QMediaDevices::audioInputs())
        out.append(QVariantMap{{QStringLiteral("id"), QString::fromLatin1(d.id().toBase64())},
                               {QStringLiteral("name"), d.description()}});
    return out;
}

bool MicCapture::start()
{
    stop();
    QAudioDevice device = QMediaDevices::defaultAudioInput();
    if (!m_deviceId.isEmpty()) {
        for (const QAudioDevice &d : QMediaDevices::audioInputs())
            if (d.id() == m_deviceId)
                device = d;
    }
    if (device.isNull()) {
        emit failed(tr("No microphone found."));
        return false;
    }

    // Ask for 16 kHz mono floats; fall back to the device's own format and convert ourselves.
    QAudioFormat want;
    want.setSampleRate(dsp::kRate);
    want.setChannelCount(1);
    want.setSampleFormat(QAudioFormat::Float);
    m_format = device.isFormatSupported(want) ? want : device.preferredFormat();
    if (m_format.sampleFormat() == QAudioFormat::Unknown || m_format.channelCount() < 1) {
        emit failed(tr("The microphone reports an unsupported format."));
        return false;
    }
    m_resampler = dsp::Resampler(m_format.sampleRate());
    m_leftover.clear();

    m_source = std::make_unique<QAudioSource>(device, m_format);
    // Small pieces: the wave follows the voice (200 ms pieces made it lag behind the speech).
    m_source->setBufferSize(m_format.bytesForDuration(40'000));
    m_io = m_source->start();
    if (!m_io || m_source->error() != QAudio::NoError) {
        m_source.reset();
        emit failed(tr("Could not open the microphone. Check that no other program holds it "
                       "and that access is allowed in the system settings."));
        return false;
    }
    connect(m_io, &QIODevice::readyRead, this, &MicCapture::readAvailable);
    connect(m_source.get(), &QAudioSource::stateChanged, this, [this](QAudio::State s) {
        if (s == QAudio::StoppedState && m_source && m_source->error() != QAudio::NoError) {
            stop();
            emit failed(tr("The microphone stopped working."));
        }
    });
    return true;
}

void MicCapture::stop()
{
    if (!m_source)
        return;
    if (m_io)
        disconnect(m_io, nullptr, this, nullptr);
    readAvailable();
    disconnect(m_source.get(), nullptr, this, nullptr);
    m_source->stop();
    m_source.reset();
    m_io.clear();
}

void MicCapture::readAvailable()
{
    if (!m_io)
        return;
    QByteArray raw = m_leftover + m_io->readAll();
    const int frameBytes = m_format.bytesPerFrame();
    if (frameBytes <= 0)
        return;
    const int frames = int(raw.size()) / frameBytes;
    m_leftover = raw.mid(qsizetype(frames) * frameBytes);
    if (frames == 0)
        return;

    const int ch = m_format.channelCount();
    QVector<float> mono(frames);
    const char *p = raw.constData();
    for (int f = 0; f < frames; ++f) {
        float sum = 0;
        for (int c = 0; c < ch; ++c)
            sum += m_format.normalizedSampleValue(p + qsizetype(f) * frameBytes + qsizetype(c) * m_format.bytesPerSample());
        mono[f] = sum / float(ch);
    }
    QVector<float> out = m_resampler.push(mono.constData(), frames);
    if (!out.isEmpty())
        emit samples(out);
}
