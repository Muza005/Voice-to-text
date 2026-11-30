#pragma once

#include <QObject>
#include <QSettings>
#include <QString>

// Every user setting lives here and is written to an INI file in the app config folder.
// Stage 1 holds the "Основные" section; later stages add their own groups.
class AppSettings : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString theme READ theme WRITE setTheme NOTIFY themeChanged)
    Q_PROPERTY(QString accent READ accent WRITE setAccent NOTIFY accentChanged)
    Q_PROPERTY(QString language READ language WRITE setLanguage NOTIFY languageChanged)
    Q_PROPERTY(bool autostart READ autostart WRITE setAutostart NOTIFY autostartChanged)
    Q_PROPERTY(bool closeToTray READ closeToTray WRITE setCloseToTray NOTIFY closeToTrayChanged)
    Q_PROPERTY(bool sound READ sound WRITE setSound NOTIFY soundChanged)
    Q_PROPERTY(bool recordingIndicator READ recordingIndicator WRITE setRecordingIndicator NOTIFY recordingIndicatorChanged)
    // -1 means "choose automatically"; 0 off, 1 partial, 2 smooth, 3 maximum.
    Q_PROPERTY(int animationLevel READ animationLevel WRITE setAnimationLevel NOTIFY animationLevelChanged)

public:
    explicit AppSettings(const QString &filePath, QObject *parent = nullptr);

    static QString defaultFilePath();

    QString theme() const { return m_theme; }
    QString accent() const { return m_accent; }
    QString language() const { return m_language; }
    bool autostart() const { return m_autostart; }
    bool closeToTray() const { return m_closeToTray; }
    bool sound() const { return m_sound; }
    bool recordingIndicator() const { return m_recordingIndicator; }
    int animationLevel() const { return m_animationLevel; }

    void setTheme(const QString &v);
    void setAccent(const QString &v);
    void setLanguage(const QString &v);
    void setAutostart(bool v);
    void setCloseToTray(bool v);
    void setSound(bool v);
    void setRecordingIndicator(bool v);
    void setAnimationLevel(int v);

    void sync() { m_store.sync(); }

signals:
    void themeChanged();
    void accentChanged();
    void languageChanged();
    void autostartChanged();
    void closeToTrayChanged();
    void soundChanged();
    void recordingIndicatorChanged();
    void animationLevelChanged();

private:
    template<typename T, typename Sig>
    void write(T &field, const T &value, const char *key, Sig signal);

    QSettings m_store;
    QString m_theme;
    QString m_accent;
    QString m_language;
    bool m_autostart = false;
    bool m_closeToTray = true;
    bool m_sound = true;
    bool m_recordingIndicator = true;
    int m_animationLevel = -1;
};
