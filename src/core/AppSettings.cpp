#include "AppSettings.h"

#include <QDir>
#include <QStandardPaths>

namespace {
const QStringList kThemes{QStringLiteral("system"), QStringLiteral("light"), QStringLiteral("dark")};
const QStringList kAccents{QStringLiteral("indigo"), QStringLiteral("coral"), QStringLiteral("teal"), QStringLiteral("plum")};
const QStringList kLanguages{QStringLiteral("system"), QStringLiteral("ru"), QStringLiteral("en")};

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
