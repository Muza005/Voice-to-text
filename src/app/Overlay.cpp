#include "app/Overlay.h"

#include <QGuiApplication>
#include <QScreen>
#include <QWindow>

#ifdef VT_HAVE_LAYERSHELL
#include <LayerShellQt/Window>
#endif

bool Overlay::layerShell() const
{
#ifdef VT_HAVE_LAYERSHELL
    return QGuiApplication::platformName().startsWith(QLatin1String("wayland"));
#else
    return false;
#endif
}

void Overlay::setup(QObject *obj, int right, int top)
{
    auto *w = qobject_cast<QWindow *>(obj);
    if (!w)
        return;
    m_offset = {right, top};
#ifdef VT_HAVE_LAYERSHELL
    if (layerShell()) {
        if (auto *ls = LayerShellQt::Window::get(w)) {
            ls->setLayer(LayerShellQt::Window::LayerOverlay);
            ls->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorRight));
            ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
            ls->setExclusiveZone(-1);
            ls->setScope(QStringLiteral("voicetotext-indicator"));
            ls->setMargins(QMargins(0, top, right, 0));
        }
        return;
    }
#endif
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
#ifdef VT_HAVE_LAYERSHELL
    if (layerShell()) {
        if (auto *ls = LayerShellQt::Window::get(w))
            ls->setMargins(QMargins(0, m_offset.y(), m_offset.x(), 0));
        return m_offset;
    }
#endif
    w->setPosition(g.right() - m_offset.x() - w->width() + 1, g.top() + m_offset.y());
    return m_offset;
}
