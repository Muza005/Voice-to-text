#pragma once

#include <QGuiApplication>
#include <QLibrary>
#include <QMargins>
#include <QWindow>

namespace layershell {

// LayerShellQt is loaded while the program runs, not linked at build time: the same binary then
// works on KDE (which always has it), on Sway and Hyprland when it is installed, and still starts
// on desktops without it. Only the handful of calls the indicator needs are looked up.
struct LayerShell {
    using Get = QObject *(*)(QWindow *);
    using SetInt = void (*)(QObject *, int);
    using SetMargins = void (*)(QObject *, const QMargins &);
    using SetScope = void (*)(QObject *, const QString &);

    Get get = nullptr;
    SetInt setAnchors = nullptr, setLayer = nullptr, setKeyboard = nullptr, setExclusiveZone = nullptr;
    SetMargins setMargins = nullptr;
    SetScope setScope = nullptr;
    bool ok = false;

    static LayerShell &instance()
    {
        static LayerShell ls;
        return ls;
    }

private:
    LayerShell()
    {
#ifdef Q_OS_LINUX
        if (!QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
            return;
        static QLibrary lib(QStringLiteral("LayerShellQtInterface"), 6);
        if (!lib.load())
            return;
        get = reinterpret_cast<Get>(lib.resolve("_ZN12LayerShellQt6Window3getEP7QWindow"));
        setAnchors = reinterpret_cast<SetInt>(lib.resolve("_ZN12LayerShellQt6Window10setAnchorsE6QFlagsINS0_6AnchorEE"));
        setLayer = reinterpret_cast<SetInt>(lib.resolve("_ZN12LayerShellQt6Window8setLayerENS0_5LayerE"));
        setKeyboard = reinterpret_cast<SetInt>(lib.resolve("_ZN12LayerShellQt6Window24setKeyboardInteractivityENS0_21KeyboardInteractivityE"));
        setExclusiveZone = reinterpret_cast<SetInt>(lib.resolve("_ZN12LayerShellQt6Window16setExclusiveZoneEi"));
        setMargins = reinterpret_cast<SetMargins>(lib.resolve("_ZN12LayerShellQt6Window10setMarginsERK8QMargins"));
        setScope = reinterpret_cast<SetScope>(lib.resolve("_ZN12LayerShellQt6Window8setScopeERK7QString"));
        ok = get && setAnchors && setLayer && setKeyboard && setExclusiveZone && setMargins && setScope;
#endif
    }
};

enum { AnchorTop = 1, AnchorBottom = 2, AnchorLeft = 4, AnchorRight = 8 };
enum { LayerBackground = 0, LayerBottom = 1, LayerTop = 2, LayerOverlay = 3 };
enum { KeyboardNone = 0, KeyboardExclusive = 1, KeyboardOnDemand = 2 };

} // namespace layershell
