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
    // Voice and microphone (SPEC 5, 8). speechLanguage: auto, ru, en, tr, uz.
    Q_PROPERTY(QString speechLanguage READ speechLanguage WRITE setSpeechLanguage NOTIFY speechLanguageChanged)
    Q_PROPERTY(QString uzScript READ uzScript WRITE setUzScript NOTIFY uzScriptChanged)
    Q_PROPERTY(QString micId READ micId WRITE setMicId NOTIFY micIdChanged)
    Q_PROPERTY(int chunkSeconds READ chunkSeconds WRITE setChunkSeconds NOTIFY chunkSecondsChanged)
    // Hotkeys as portable text ("F9", "Ctrl+Shift+Space", "Mouse4"); empty means none.
    Q_PROPERTY(QString holdKey READ holdKey WRITE setHoldKey NOTIFY hotkeysChanged)
    Q_PROPERTY(QString toggleKey READ toggleKey WRITE setToggleKey NOTIFY hotkeysChanged)
    Q_PROPERTY(QString showKey READ showKey WRITE setShowKey NOTIFY hotkeysChanged)
    Q_PROPERTY(bool holdOn READ holdOn WRITE setHoldOn NOTIFY hotkeysChanged)
    Q_PROPERTY(bool toggleOn READ toggleOn WRITE setToggleOn NOTIFY hotkeysChanged)
    Q_PROPERTY(bool showOn READ showOn WRITE setShowOn NOTIFY hotkeysChanged)
    // Text work (SPEC 4), remembered between runs.
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY textChanged)
    Q_PROPERTY(int paraLength READ paraLength WRITE setParaLength NOTIFY textChanged)
    Q_PROPERTY(bool paraAuto READ paraAuto WRITE setParaAuto NOTIFY textChanged)
    Q_PROPERTY(QString paraStrength READ paraStrength WRITE setParaStrength NOTIFY textChanged)
    Q_PROPERTY(QString target READ target WRITE setTarget NOTIFY textChanged)
    Q_PROPERTY(QString targetScript READ targetScript WRITE setTargetScript NOTIFY textChanged)
    Q_PROPERTY(int fontPx READ fontPx WRITE setFontPx NOTIFY textChanged)
    // Copying and history (SPEC 6, 8).
    Q_PROPERTY(bool autoCopyVoice READ autoCopyVoice WRITE setAutoCopyVoice NOTIFY historyChanged)
    Q_PROPERTY(bool autoCopyResult READ autoCopyResult WRITE setAutoCopyResult NOTIFY historyChanged)
    Q_PROPERTY(bool copyToast READ copyToast WRITE setCopyToast NOTIFY historyChanged)
    Q_PROPERTY(bool saveAfterVoice READ saveAfterVoice WRITE setSaveAfterVoice NOTIFY historyChanged)
    Q_PROPERTY(bool saveAfterProcess READ saveAfterProcess WRITE setSaveAfterProcess NOTIFY historyChanged)
    Q_PROPERTY(bool saveAfterCopy READ saveAfterCopy WRITE setSaveAfterCopy NOTIFY historyChanged)
    Q_PROPERTY(int archiveDays READ archiveDays WRITE setArchiveDays NOTIFY historyChanged) // 7, 14, 30, 90 or 0 = never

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
    QString speechLanguage() const { return m_speechLanguage; }
    QString uzScript() const { return m_uzScript; }
    QString micId() const { return m_micId; }
    int chunkSeconds() const { return m_chunkSeconds; }
    QString holdKey() const { return m_holdKey; }
    QString toggleKey() const { return m_toggleKey; }
    QString showKey() const { return m_showKey; }
    bool holdOn() const { return m_holdOn; }
    bool toggleOn() const { return m_toggleOn; }
    bool showOn() const { return m_showOn; }
    QString mode() const { return m_mode; }
    int paraLength() const { return m_paraLength; }
    bool paraAuto() const { return m_paraAuto; }
    QString paraStrength() const { return m_paraStrength; }
    QString target() const { return m_target; }
    QString targetScript() const { return m_targetScript; }
    int fontPx() const { return m_fontPx; }
    bool autoCopyVoice() const { return m_autoCopyVoice; }
    bool autoCopyResult() const { return m_autoCopyResult; }
    bool copyToast() const { return m_copyToast; }
    bool saveAfterVoice() const { return m_saveAfterVoice; }
    bool saveAfterProcess() const { return m_saveAfterProcess; }
    bool saveAfterCopy() const { return m_saveAfterCopy; }
    int archiveDays() const { return m_archiveDays; }

    void setTheme(const QString &v);
    void setAccent(const QString &v);
    void setLanguage(const QString &v);
    void setAutostart(bool v);
    void setCloseToTray(bool v);
    void setSound(bool v);
    void setRecordingIndicator(bool v);
    void setAnimationLevel(int v);
    void setSpeechLanguage(const QString &v);
    void setUzScript(const QString &v);
    void setMicId(const QString &v);
    void setChunkSeconds(int v);
    void setHoldKey(const QString &v);
    void setToggleKey(const QString &v);
    void setShowKey(const QString &v);
    void setHoldOn(bool v);
    void setToggleOn(bool v);
    void setShowOn(bool v);
    void setMode(const QString &v);
    void setParaLength(int v);
    void setParaAuto(bool v);
    void setParaStrength(const QString &v);
    void setTarget(const QString &v);
    void setTargetScript(const QString &v);
    void setFontPx(int v);
    void setAutoCopyVoice(bool v);
    void setAutoCopyResult(bool v);
    void setCopyToast(bool v);
    void setSaveAfterVoice(bool v);
    void setSaveAfterProcess(bool v);
    void setSaveAfterCopy(bool v);
    void setArchiveDays(int v);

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
    void speechLanguageChanged();
    void uzScriptChanged();
    void micIdChanged();
    void chunkSecondsChanged();
    void hotkeysChanged();
    void textChanged();
    void historyChanged();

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
    QString m_speechLanguage;
    QString m_uzScript;
    QString m_micId;
    int m_chunkSeconds = 60;
    QString m_holdKey;
    QString m_toggleKey;
    QString m_showKey;
    bool m_holdOn = true;
    bool m_toggleOn = true;
    bool m_showOn = false;
    QString m_mode;
    int m_paraLength = 100;
    bool m_paraAuto = false;
    QString m_paraStrength;
    QString m_target;
    QString m_targetScript;
    int m_fontPx = 17;
    bool m_autoCopyVoice = true;
    bool m_autoCopyResult = false;
    bool m_copyToast = true;
    bool m_saveAfterVoice = true;
    bool m_saveAfterProcess = true;
    bool m_saveAfterCopy = false;
    int m_archiveDays = 30;
};
