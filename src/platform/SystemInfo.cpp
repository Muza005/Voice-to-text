#include "SystemInfo.h"

#include <QFile>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QThread>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

int SystemInfo::cpuThreads()
{
    return QThread::idealThreadCount();
}

double SystemInfo::memoryGiB()
{
#ifdef Q_OS_WIN
    MEMORYSTATUSEX st{};
    st.dwLength = sizeof(st);
    if (GlobalMemoryStatusEx(&st))
        return double(st.ullTotalPhys) / (1024.0 * 1024 * 1024);
    return 0;
#else
    QFile f(QStringLiteral("/proc/meminfo"));
    if (!f.open(QIODevice::ReadOnly))
        return 0;
    while (!f.atEnd()) {
        const QByteArray line = f.readLine();
        if (line.startsWith("MemTotal:"))
            return line.mid(9).trimmed().split(' ').value(0).toDouble() / (1024.0 * 1024);
    }
    return 0;
#endif
}

bool SystemInfo::reduceMotion()
{
#ifdef Q_OS_WIN
    BOOL on = TRUE;
    if (SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &on, 0))
        return !on;
    return false;
#else
    // KDE: "Animation speed" slider at instant.
    const QString kdeglobals = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("kdeglobals"));
    if (!kdeglobals.isEmpty()) {
        QSettings kde(kdeglobals, QSettings::IniFormat);
        if (kde.contains(QStringLiteral("KDE/AnimationDurationFactor"))
            && kde.value(QStringLiteral("KDE/AnimationDurationFactor")).toDouble() == 0.0)
            return true;
    }
    // GNOME and friends.
    if (!QStandardPaths::findExecutable(QStringLiteral("gsettings")).isEmpty()) {
        QProcess p;
        p.start(QStringLiteral("gsettings"), {QStringLiteral("get"), QStringLiteral("org.gnome.desktop.interface"), QStringLiteral("enable-animations")});
        if (p.waitForFinished(500) && p.exitCode() == 0)
            return p.readAllStandardOutput().trimmed() == "false";
    }
    return false;
#endif
}

int SystemInfo::recommendedAnimationLevel(int threads, double memGiB, bool softwareRendering, bool reduce)
{
    if (reduce)
        return 1;
    const bool weak = softwareRendering || threads <= 2 || (threads <= 4 && memGiB > 0 && memGiB <= 4.5);
    return weak ? 2 : 3;
}

int SystemInfo::recommendedAnimationLevel(bool softwareRendering)
{
    return recommendedAnimationLevel(cpuThreads(), memoryGiB(), softwareRendering, reduceMotion());
}
