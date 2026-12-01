#include "app/Overlay.h"

#include <QGuiApplication>
#include <QLibrary>
#include <QMargins>
#include <QScreen>
#include <QWindow>

namespace {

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

enum { AnchorTop = 1, AnchorRight = 8, LayerOverlay = 3, KeyboardNone = 0 };

} // namespace

bool Overlay::layerShell() const
{
    return LayerShell::instance().ok;
}

bool Overlay::supported() const
{
    // On Wayland a plain window cannot stay on top, cannot be placed and may take the focus away
    // from the program the user dictates into, so without layer-shell there is no floating
    // indicator; the tray icon shows the recording instead.
    if (QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
        return layerShell();
    return true;
}

void Overlay::setup(QObject *obj, int right, int top)
{
    auto *w = qobject_cast<QWindow *>(obj);
    if (!w)
        return;
    m_offset = {right, top};
    LayerShell &ls = LayerShell::instance();
    if (qEnvironmentVariableIsSet("VT_DEBUG"))
        qInfo("overlay: %s on %s", ls.ok ? "layer-shell" : "plain window", qPrintable(QGuiApplication::platformName()));
    if (ls.ok) {
        if (QObject *s = ls.get(w)) {
            ls.setLayer(s, LayerOverlay);
            ls.setAnchors(s, AnchorTop | AnchorRight);
            ls.setKeyboard(s, KeyboardNone);
            ls.setExclusiveZone(s, -1);
            ls.setScope(s, QStringLiteral("voicetotext-indicator"));
            ls.setMargins(s, QMargins(0, top, right, 0));
        }
        return;
    }
    const QScreen *s = QGuiApplication::primaryScreen();
    if (s) {
        const QRect g = s->availableGeometry();
        w->setPosition(g.right() - right - w->width() + 1, g.top() + top);
    }
}

QPoint Overlay::dragBy(QObject *obj, int dx, int dy)
{
    auto *w = qobject_cast<QWindow *>(obj);
    if (!w)
        return m_offset;
    const QScreen *s = w->screen() ? w->screen() : QGuiApplication::primaryScreen();
    const QRect g = s ? s->availableGeometry() : QRect(0, 0, 1920, 1080);
    m_offset.rx() = qBound(0, m_offset.x() - dx, g.width() - w->width());
    m_offset.ry() = qBound(0, m_offset.y() + dy, g.height() - w->height());
    LayerShell &ls = LayerShell::instance();
    if (ls.ok) {
        if (QObject *sf = ls.get(w))
            ls.setMargins(sf, QMargins(0, m_offset.y(), m_offset.x(), 0));
        return m_offset;
    }
    w->setPosition(g.right() - m_offset.x() - w->width() + 1, g.top() + m_offset.y());
    return m_offset;
}

void Overlay::remember(QObject *obj)
{
    auto *w = qobject_cast<QWindow *>(obj);
    if (!w || LayerShell::instance().ok)
        return;
    const QScreen *s = w->screen() ? w->screen() : QGuiApplication::primaryScreen();
    if (!s)
        return;
    const QRect g = s->availableGeometry();
    m_offset = {g.right() - (w->x() + w->width() - 1), w->y() - g.top()};
}

QSize Overlay::screenSize(QObject *obj) const
{
    auto *w = qobject_cast<QWindow *>(obj);
    const QScreen *s = w && w->screen() ? w->screen() : QGuiApplication::primaryScreen();
    return s ? s->geometry().size() : QSize(1920, 1080);
}

QPoint Overlay::beginDrag(QObject *obj)
{
    auto *w = qobject_cast<QWindow *>(obj);
    LayerShell &ls = LayerShell::instance();
    if (!w || !ls.ok)
        return m_offset;
    m_small = w->size();
    if (QObject *s = ls.get(w)) {
        ls.setAnchors(s, AnchorTop | AnchorRight | 2 /*bottom*/ | 4 /*left*/);
        ls.setMargins(s, QMargins());
    }
    w->resize(screenSize(w));
    return m_offset;
}

void Overlay::endDrag(QObject *obj, QPoint offset)
{
    auto *w = qobject_cast<QWindow *>(obj);
    LayerShell &ls = LayerShell::instance();
    if (!w || !ls.ok)
        return;
    const QSize screen = screenSize(w);
    const QSize small = m_small.isValid() ? m_small : QSize(300, 76);
    m_offset = {qBound(0, offset.x(), screen.width() - small.width()), qBound(0, offset.y(), screen.height() - small.height())};
    if (QObject *s = ls.get(w)) {
        ls.setAnchors(s, AnchorTop | AnchorRight);
        ls.setMargins(s, QMargins(0, m_offset.y(), m_offset.x(), 0));
    }
    w->resize(small);
}
