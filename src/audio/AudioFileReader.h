#pragma once

#include <QObject>
#include <QPointer>
#include <QVector>

#include <memory>

#include <QAudioDecoder>
namespace dsp { class Resampler; }

// Decodes an audio file (MP3, WAV, M4A, OGG and whatever the system decoder knows) into 16 kHz mono,
// up to one hour (SPEC 5). The result goes through the same parts and queue as the microphone.
class AudioFileReader : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString source READ source NOTIFY busyChanged)
    Q_PROPERTY(QString name READ name NOTIFY busyChanged)
public:
    static constexpr qint64 kMaxMs = 60LL * 60 * 1000;

    explicit AudioFileReader(QObject *parent = nullptr);
    ~AudioFileReader() override;

    bool busy() const { return m_dec != nullptr; }
    // source: who asked ("file" for the main window, "panel" for the edge panel); the text goes back there.
    Q_INVOKABLE void read(const QUrl &file, const QString &source = QStringLiteral("file"));
    QString source() const { return m_source; }
    QString name() const { return m_name; }
    Q_INVOKABLE void cancel();

signals:
    void busyChanged();
    void done(const QVector<float> &samples, const QString &name);
    void failed(const QString &reason);

private:
    void onBuffer();
    void finish(const QString &error);

    QPointer<QAudioDecoder> m_dec;
    std::unique_ptr<dsp::Resampler> m_rs;
    QVector<float> m_out;
    QString m_name;
    QString m_source = QStringLiteral("file");
};
