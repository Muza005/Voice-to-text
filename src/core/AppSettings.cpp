#include "AppSettings.h"

#include <QDir>
#include <QStandardPaths>

namespace {
const QStringList kThemes{QStringLiteral("system"), QStringLiteral("light"), QStringLiteral("dark")};
const QStringList kAccents{QStringLiteral("indigo"), QStringLiteral("coral"), QStringLiteral("teal"), QStringLiteral("plum")};
const QStringList kLanguages{QStringLiteral("system"), QStringLiteral("ru"), QStringLiteral("en")};
const QStringList kSpeech{QStringLiteral("auto"), QStringLiteral("ru"), QStringLiteral("en"), QStringLiteral("tr"), QStringLiteral("uz")};
const QStringList kScripts{QStringLiteral("latin"), QStringLiteral("cyrillic")};
const QList<int> kChunks{60, 30, 120, 300};

int pickInt(int value, const QList<int> &allowed)
{
    return allowed.contains(value) ? value : allowed.first();
}

QString pick(const QString &value, const QStringList &allowed)
{
    return allowed.contains(value) ? value : allowed.first();
}
} // namespace

AppSettings::AppSettings(const QString &filePath, QObject *parent)
    : QObject(parent)
    , m_store(filePath, QSettings::IniFormat)
{
    m_store.beginGroup(QStringLiteral("general"));
    m_theme = pick(m_store.value("theme").toString(), kThemes);
    m_accent = pick(m_store.value("accent").toString(), kAccents);
    m_language = pick(m_store.value("language").toString(), kLanguages);
    m_autostart = m_store.value("autostart", false).toBool();
    m_closeToTray = m_store.value("closeToTray", true).toBool();
    m_sound = m_store.value("sound", true).toBool();
    m_recordingIndicator = m_store.value("recordingIndicator", true).toBool();
    m_animationLevel = std::clamp(m_store.value("animationLevel", -1).toInt(), -1, 3);
    m_speechLanguage = pick(m_store.value("speechLanguage").toString(), kSpeech);
    m_uzScript = pick(m_store.value("uzScript").toString(), kScripts);
    m_micId = m_store.value("micId").toString();
    m_chunkSeconds = pickInt(m_store.value("chunkSeconds", 60).toInt(), kChunks);
    m_holdKey = m_store.value("holdKey", QStringLiteral("F9")).toString();
    m_toggleKey = m_store.value("toggleKey", QStringLiteral("F8")).toString();
    m_showKey = m_store.value("showKey", QStringLiteral("Ctrl+Alt+Space")).toString();
    m_holdOn = m_store.value("holdOn", true).toBool();
    m_toggleOn = m_store.value("toggleOn", true).toBool();
    m_showOn = m_store.value("showOn", false).toBool();
    m_store.endGroup();
}

QString AppSettings::defaultFilePath()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/settings.ini");
}

template<typename T, typename Sig>
void AppSettings::write(T &field, const T &value, const char *key, Sig signal)
{
    if (field == value)
        return;
    field = value;
    m_store.setValue(QStringLiteral("general/") + QLatin1String(key), value);
    emit(this->*signal)();
}

void AppSettings::setTheme(const QString &v) { write(m_theme, pick(v, kThemes), "theme", &AppSettings::themeChanged); }
void AppSettings::setAccent(const QString &v) { write(m_accent, pick(v, kAccents), "accent", &AppSettings::accentChanged); }
void AppSettings::setLanguage(const QString &v) { write(m_language, pick(v, kLanguages), "language", &AppSettings::languageChanged); }
void AppSettings::setAutostart(bool v) { write(m_autostart, v, "autostart", &AppSettings::autostartChanged); }
void AppSettings::setCloseToTray(bool v) { write(m_closeToTray, v, "closeToTray", &AppSettings::closeToTrayChanged); }
void AppSettings::setSound(bool v) { write(m_sound, v, "sound", &AppSettings::soundChanged); }
void AppSettings::setRecordingIndicator(bool v) { write(m_recordingIndicator, v, "recordingIndicator", &AppSettings::recordingIndicatorChanged); }
void AppSettings::setAnimationLevel(int v) { write(m_animationLevel, std::clamp(v, -1, 3), "animationLevel", &AppSettings::animationLevelChanged); }
void AppSettings::setSpeechLanguage(const QString &v) { write(m_speechLanguage, pick(v, kSpeech), "speechLanguage", &AppSettings::speechLanguageChanged); }
void AppSettings::setUzScript(const QString &v) { write(m_uzScript, pick(v, kScripts), "uzScript", &AppSettings::uzScriptChanged); }
void AppSettings::setMicId(const QString &v) { write(m_micId, v, "micId", &AppSettings::micIdChanged); }
void AppSettings::setChunkSeconds(int v) { write(m_chunkSeconds, pickInt(v, kChunks), "chunkSeconds", &AppSettings::chunkSecondsChanged); }
void AppSettings::setHoldKey(const QString &v) { write(m_holdKey, v.trimmed(), "holdKey", &AppSettings::hotkeysChanged); }
void AppSettings::setToggleKey(const QString &v) { write(m_toggleKey, v.trimmed(), "toggleKey", &AppSettings::hotkeysChanged); }
void AppSettings::setShowKey(const QString &v) { write(m_showKey, v.trimmed(), "showKey", &AppSettings::hotkeysChanged); }
void AppSettings::setHoldOn(bool v) { write(m_holdOn, v, "holdOn", &AppSettings::hotkeysChanged); }
void AppSettings::setToggleOn(bool v) { write(m_toggleOn, v, "toggleOn", &AppSettings::hotkeysChanged); }
void AppSettings::setShowOn(bool v) { write(m_showOn, v, "showOn", &AppSettings::hotkeysChanged); }
