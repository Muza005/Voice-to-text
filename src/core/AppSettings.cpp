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
const QList<int> kArchiveDays{30, 7, 14, 90, 0};
const QStringList kSides{QStringLiteral("right"), QStringLiteral("left"), QStringLiteral("top"), QStringLiteral("bottom"),
                         QStringLiteral("tr"), QStringLiteral("tl"), QStringLiteral("br"), QStringLiteral("bl")};
const QStringList kFrom{QStringLiteral("side"), QStringLiteral("end")};
const QList<int> kDelays{500, 300, 1000};
const QStringList kPanelThemes{QStringLiteral("app"), QStringLiteral("light"), QStringLiteral("dark")};
const QStringList kPanelAccents{QStringLiteral("app"), QStringLiteral("indigo"), QStringLiteral("coral"), QStringLiteral("teal"), QStringLiteral("plum")};

QString order(const QString &v)
{
    // All four blocks, each once; anything else falls back to the default order.
    const QStringList want{QStringLiteral("modes"), QStringLiteral("input"), QStringLiteral("action"), QStringLiteral("result")};
    QStringList got = v.split(QLatin1Char(','), Qt::SkipEmptyParts);
    QStringList sorted = got;
    sorted.sort();
    QStringList w = want;
    w.sort();
    return sorted == w ? got.join(QLatin1Char(',')) : want.join(QLatin1Char(','));
}

const QStringList kModes{QStringLiteral("paraphrase"), QStringLiteral("translate"), QStringLiteral("fix")};
const QStringList kStrengths{QStringLiteral("notable"), QStringLiteral("light"), QStringLiteral("retell")};
const QStringList kTargets{QStringLiteral("en"), QStringLiteral("ru"), QStringLiteral("tr"), QStringLiteral("uz")};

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
    // Settings live in [app]. Earlier builds used a group named "general", which QSettings writes
    // as its special [%General] section and reads back as "General": on Linux (case-sensitive keys)
    // nothing was found after a restart. Read the old place once and move everything over.
    QVariantMap legacy;
    for (const QString &old : {QStringLiteral("General"), QStringLiteral("general")}) {
        m_store.beginGroup(old);
        const QStringList keys = m_store.childKeys();
        for (const QString &k : keys)
            legacy.insert(k, m_store.value(k));
        m_store.endGroup();
        if (!keys.isEmpty())
            m_store.remove(old);
    }
    for (auto it = legacy.cbegin(); it != legacy.cend(); ++it)
        if (!m_store.contains(QStringLiteral("app/") + it.key()))
            m_store.setValue(QStringLiteral("app/") + it.key(), it.value());
    m_store.beginGroup(QStringLiteral("app"));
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
    m_mode = pick(m_store.value("mode").toString(), kModes);
    m_paraLength = std::clamp(m_store.value("paraLength", 100).toInt() / 5 * 5, 25, 175);
    m_paraAuto = m_store.value("paraAuto", false).toBool();
    m_paraStrength = pick(m_store.value("paraStrength").toString(), kStrengths);
    m_target = pick(m_store.value("target").toString(), kTargets);
    m_targetScript = pick(m_store.value("targetScript").toString(), kScripts);
    m_fontPx = std::clamp(m_store.value("fontPx", 17).toInt(), 12, 28);
    m_autoCopyVoice = m_store.value("autoCopyVoice", true).toBool();
    m_autoCopyResult = m_store.value("autoCopyResult", false).toBool();
    m_copyToast = m_store.value("copyToast", true).toBool();
    m_saveAfterVoice = m_store.value("saveAfterVoice", true).toBool();
    m_saveAfterProcess = m_store.value("saveAfterProcess", true).toBool();
    m_saveAfterCopy = m_store.value("saveAfterCopy", false).toBool();
    m_archiveDays = pickInt(m_store.value("archiveDays", 30).toInt(), kArchiveDays);
    m_edgeOn = m_store.value("edgeOn", true).toBool();
    m_autoUpdate = m_store.value("autoUpdate", true).toBool();
    m_edgeSide = pick(m_store.value("edgeSide").toString(), kSides);
    m_edgeFrom = pick(m_store.value("edgeFrom").toString(), kFrom);
    m_edgeDelay = pickInt(m_store.value("edgeDelay", 500).toInt(), kDelays);
    m_edgeWidth = std::clamp(m_store.value("edgeWidth", 440).toInt(), 320, 640);
    m_edgeHeight = std::clamp(m_store.value("edgeHeight", 380).toInt(), 280, 520);
    m_panelPinned = m_store.value("panelPinned", false).toBool();
    m_panelTheme = pick(m_store.value("panelTheme").toString(), kPanelThemes);
    m_panelAccent = pick(m_store.value("panelAccent").toString(), kPanelAccents);
    m_panelOrder = order(m_store.value("panelOrder").toString());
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
    m_store.setValue(QStringLiteral("app/") + QLatin1String(key), value);
    emit(this->*signal)();
}

void AppSettings::setTheme(const QString &v) { write(m_theme, pick(v, kThemes), "theme", &AppSettings::themeChanged); }
QString AppSettings::accentColor(const QString &accent)
{
    if (accent == QLatin1String("coral")) return QStringLiteral("#c2410c");
    if (accent == QLatin1String("teal")) return QStringLiteral("#0f766e");
    if (accent == QLatin1String("plum")) return QStringLiteral("#9333ea");
    return QStringLiteral("#4f46e5");
}

QString AppSettings::accentSoftColor(const QString &accent)
{
    if (accent == QLatin1String("coral")) return QStringLiteral("#ff9e78");
    if (accent == QLatin1String("teal")) return QStringLiteral("#5edcc8");
    if (accent == QLatin1String("plum")) return QStringLiteral("#d2a8ff");
    return QStringLiteral("#a5a8ff");
}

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
void AppSettings::setMode(const QString &v) { write(m_mode, pick(v, kModes), "mode", &AppSettings::textChanged); }
void AppSettings::setParaLength(int v) { write(m_paraLength, std::clamp(v / 5 * 5, 25, 175), "paraLength", &AppSettings::textChanged); }
void AppSettings::setParaAuto(bool v) { write(m_paraAuto, v, "paraAuto", &AppSettings::textChanged); }
void AppSettings::setParaStrength(const QString &v) { write(m_paraStrength, pick(v, kStrengths), "paraStrength", &AppSettings::textChanged); }
void AppSettings::setTarget(const QString &v) { write(m_target, pick(v, kTargets), "target", &AppSettings::textChanged); }
void AppSettings::setTargetScript(const QString &v) { write(m_targetScript, pick(v, kScripts), "targetScript", &AppSettings::textChanged); }
void AppSettings::setFontPx(int v) { write(m_fontPx, std::clamp(v, 12, 28), "fontPx", &AppSettings::textChanged); }
void AppSettings::setAutoCopyVoice(bool v) { write(m_autoCopyVoice, v, "autoCopyVoice", &AppSettings::historyChanged); }
void AppSettings::setAutoCopyResult(bool v) { write(m_autoCopyResult, v, "autoCopyResult", &AppSettings::historyChanged); }
void AppSettings::setCopyToast(bool v) { write(m_copyToast, v, "copyToast", &AppSettings::historyChanged); }
void AppSettings::setSaveAfterVoice(bool v) { write(m_saveAfterVoice, v, "saveAfterVoice", &AppSettings::historyChanged); }
void AppSettings::setSaveAfterProcess(bool v) { write(m_saveAfterProcess, v, "saveAfterProcess", &AppSettings::historyChanged); }
void AppSettings::setSaveAfterCopy(bool v) { write(m_saveAfterCopy, v, "saveAfterCopy", &AppSettings::historyChanged); }
void AppSettings::setArchiveDays(int v) { write(m_archiveDays, pickInt(v, kArchiveDays), "archiveDays", &AppSettings::historyChanged); }
void AppSettings::setAutoUpdate(bool v) { write(m_autoUpdate, v, "autoUpdate", &AppSettings::updatesChanged); }
void AppSettings::setEdgeOn(bool v) { write(m_edgeOn, v, "edgeOn", &AppSettings::edgeChanged); }
void AppSettings::setEdgeSide(const QString &v) { write(m_edgeSide, pick(v, kSides), "edgeSide", &AppSettings::edgeChanged); }
void AppSettings::setEdgeFrom(const QString &v) { write(m_edgeFrom, pick(v, kFrom), "edgeFrom", &AppSettings::edgeChanged); }
void AppSettings::setEdgeDelay(int v) { write(m_edgeDelay, pickInt(v, kDelays), "edgeDelay", &AppSettings::edgeChanged); }
void AppSettings::setEdgeWidth(int v) { write(m_edgeWidth, std::clamp(v, 320, 640), "edgeWidth", &AppSettings::edgeChanged); }
void AppSettings::setEdgeHeight(int v) { write(m_edgeHeight, std::clamp(v, 280, 520), "edgeHeight", &AppSettings::edgeChanged); }
void AppSettings::setPanelPinned(bool v) { write(m_panelPinned, v, "panelPinned", &AppSettings::edgeChanged); }
void AppSettings::setPanelTheme(const QString &v) { write(m_panelTheme, pick(v, kPanelThemes), "panelTheme", &AppSettings::edgeChanged); }
void AppSettings::setPanelAccent(const QString &v) { write(m_panelAccent, pick(v, kPanelAccents), "panelAccent", &AppSettings::edgeChanged); }
void AppSettings::setPanelOrder(const QString &v) { write(m_panelOrder, order(v), "panelOrder", &AppSettings::edgeChanged); }
