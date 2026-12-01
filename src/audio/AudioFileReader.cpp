#include "audio/AudioFileReader.h"
#include "audio/Dsp.h"

#include <QAudioBuffer>
#include <QAudioDecoder>
#include <QFileInfo>
#include <QUrl>

AudioFileReader::AudioFileReader(QObject *parent)
    : QObject(parent)
{
}

AudioFileReader::~AudioFileReader()
{
    cancel();
}

void AudioFileReader::read(const QUrl &file, const QString &source)
{
    cancel();
    m_source = source;
    const QString path = file.isLocalFile() ? file.toLocalFile() : file.toString();
    if (!QFileInfo(path).isFile()) {
        emit failed(tr("The file was not found."));
        return;
    }
    m_name = QFileInfo(path).fileName();
    m_out.clear();
    m_rs.reset();
    m_dec = new QAudioDecoder(this);
    QAudioFormat want;
    want.setSampleRate(dsp::kRate);
    want.setChannelCount(1);
    want.setSampleFormat(QAudioFormat::Float);
    m_dec->setAudioFormat(want); // a hint: some backends ignore it, onBuffer converts anyway
    connect(m_dec, &QAudioDecoder::bufferReady, this, &AudioFileReader::onBuffer);
    connect(m_dec, &QAudioDecoder::finished, this, [this] { finish({}); });
    connect(m_dec, qOverload<QAudioDecoder::Error>(&QAudioDecoder::error), this, [this](QAudioDecoder::Error) {
        finish(tr("This file could not be read as audio."));
    });
    m_dec->setSource(QUrl::fromLocalFile(path));
    m_dec->start();
    emit busyChanged();
}

void AudioFileReader::cancel()
{
    if (!m_dec)
        return;
    QAudioDecoder *d = m_dec;
    m_dec.clear();
    disconnect(d, nullptr, this, nullptr);
    d->stop();
    d->deleteLater();
    m_out.clear();
    emit busyChanged();
}

void AudioFileReader::onBuffer()
{
    if (!m_dec)
        return;
    const QAudioBuffer b = m_dec->read();
    const QAudioFormat f = b.format();
    const int frames = int(b.frameCount());
    const int ch = f.channelCount();
    if (frames <= 0 || ch <= 0)
        return;
    if (!m_rs || m_rs->inRate() != f.sampleRate())
        m_rs = std::make_unique<dsp::Resampler>(f.sampleRate());
    QVector<float> mono(frames);
    const char *p = b.constData<char>();
    const int fb = f.bytesPerFrame(), sb = f.bytesPerSample();
    for (int i = 0; i < frames; ++i) {
        float sum = 0;
        for (int c = 0; c < ch; ++c)
            sum += f.normalizedSampleValue(p + qsizetype(i) * fb + qsizetype(c) * sb);
        mono[i] = sum / float(ch);
    }
    m_out += m_rs->push(mono.constData(), frames);
    if (m_out.size() > kMaxMs * dsp::kRate / 1000)
        finish(tr("The file is longer than one hour."));
}

void AudioFileReader::finish(const QString &error)
{
    if (!m_dec)
        return;
    QVector<float> out = std::move(m_out);
    cancel();
    if (!error.isEmpty())
        emit failed(error);
    else if (out.size() < dsp::kRate / 2)
        emit failed(tr("There is no sound in this file."));
    else
        emit done(out, m_name);
}
