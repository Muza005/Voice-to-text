#include "Autostart.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>

namespace {
const QString kName = QStringLiteral("VoiceToText");

#ifndef Q_OS_WIN
QString desktopFile()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
        + QStringLiteral("/autostart/voicetotext.desktop");
}
#endif
} // namespace

QString Autostart::launchCommand()
{
    QString exe = qEnvironmentVariable("APPIMAGE");
    if (exe.isEmpty())
        exe = QCoreApplication::applicationFilePath();
    return QLatin1Char('"') + QDir::toNativeSeparators(exe) + QStringLiteral("\" --hidden");
}

#ifdef Q_OS_WIN
bool Autostart::isEnabled()
{
    QSettings run(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"), QSettings::NativeFormat);
    return run.contains(kName);
}

bool Autostart::setEnabled(bool on)
{
    QSettings run(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"), QSettings::NativeFormat);
    if (on)
        run.setValue(kName, launchCommand());
    else
        run.remove(kName);
    run.sync();
    return run.status() == QSettings::NoError;
}
#else
bool Autostart::isEnabled()
{
    return QFile::exists(desktopFile());
}

bool Autostart::setEnabled(bool on)
{
    const QString path = desktopFile();
    if (!on)
        return !QFile::exists(path) || QFile::remove(path);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
        return false;
    f.write("[Desktop Entry]\n"
            "Type=Application\n"
            "Name=Voice to text\n"
            "Icon=voicetotext\n"
            "X-GNOME-Autostart-enabled=true\n");
    f.write(("Exec=" + launchCommand() + "\n").toUtf8());
    return true;
}
#endif
