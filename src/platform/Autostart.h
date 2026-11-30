#pragma once

#include <QString>

// Start with the system: HKCU\...\Run on Windows, an XDG autostart .desktop file on Linux.
// The program starts hidden in the tray (--hidden).
namespace Autostart {
bool isEnabled();
bool setEnabled(bool on);
// The command that starts this build: the AppImage itself when running from one.
QString launchCommand();
} // namespace Autostart
