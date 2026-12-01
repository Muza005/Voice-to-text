#include "app/Overlay.h"

#include <QGuiApplication>
#include <QLibrary>
#include <QMargins>
#include <QScreen>
#include <QWindow>

#include "app/LayerShell.h"

using namespace layershell;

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
