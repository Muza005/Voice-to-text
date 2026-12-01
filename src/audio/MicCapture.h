#pragma once

#include "audio/Dsp.h"

#include <QAudioFormat>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QVariant>

#include <memory>

class QAudioSource;
#include <QIODevice>

// Something that produces 16 kHz mono speech. The microphone in the app, a fake in tests.
class AudioInput : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    virtual bool start() = 0;
    virtual void stop() = 0;

signals:
    void samples(const QVector<float> &chunk);
    void failed(const QString &reason);
};

// The microphone through Qt Multimedia. Takes whatever format the device prefers and converts it,
// because WASAPI in shared mode and some PipeWire devices refuse 16 kHz.
class MicCapture : public AudioInput
{
    Q_OBJECT
public:
    explicit MicCapture(QObject *parent = nullptr);
    ~MicCapture() override;

    // Empty id means the system default microphone.
    void setDeviceId(const QByteArray &id) { m_deviceId = id; }
    bool start() override;
    void stop() override;

    // [{id, name}] for the settings list; the first entry is the system default.
    static QVariantList devices();

private:
    void readAvailable();

    QByteArray m_deviceId;
    std::unique_ptr<QAudioSource> m_source;
    QPointer<QIODevice> m_io;
    QAudioFormat m_format;
    dsp::Resampler m_resampler;
    QByteArray m_leftover;
};
