#include "app/EdgeWatch.h"
#include "app/LayerShell.h"

#include <QCursor>
#include <QGuiApplication>
#include <QMetaObject>
#include <QPainter>
#include <QRasterWindow>
#include <QScreen>

#include <functional>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <atomic>
#include <future>
#include <thread>
#endif

namespace {

// ---------------------------------------------------------------- polling (X11 and others)
class PollWatch final : public EdgeWatch
{
public:
    explicit PollWatch(QObject *parent)
        : EdgeWatch(parent)
    {
        m_timer.setInterval(50);
        connect(&m_timer, &QTimer::timeout, this, [this] {
            const bool hot = m_zone.contains(QCursor::pos());
            if (hot != m_hot) {
                m_hot = hot;
                emit hotChanged(hot);
            }
        });
    }
    void setZone(const QString &, const QRect &zone) override { m_zone = zone; }
    void setEnabled(bool on) override
    {
        if (on) m_timer.start(); else { m_timer.stop(); m_hot = false; }
    }

private:
    QTimer m_timer;
    QRect m_zone;
    bool m_hot = false;
};

#ifdef Q_OS_WIN
// ---------------------------------------------------------------- Windows: mouse hook thread
class HookWatch;
std::atomic<HookWatch *> g_watch{nullptr};
std::atomic<int> g_x1{0}, g_y1{0}, g_x2{-1}, g_y2{-1};
std::atomic<bool> g_on{false}, g_hot{false};

class HookWatch final : public EdgeWatch
{
public:
    explicit HookWatch(QObject *parent)
        : EdgeWatch(parent)
    {
        g_watch = this;
        std::promise<void> ready;
        auto r = ready.get_future();
        m_thread = std::thread([this, &ready] {
            m_tid = GetCurrentThreadId();
            HHOOK h = SetWindowsHookExW(WH_MOUSE_LL, &HookWatch::proc, GetModuleHandleW(nullptr), 0);
            ready.set_value();
            MSG msg;
            while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            if (h) UnhookWindowsHookEx(h);
        });
        r.wait();
    }
    ~HookWatch() override
    {
        g_watch = nullptr;
        if (m_thread.joinable()) {
            PostThreadMessageW(m_tid, WM_QUIT, 0, 0);
            m_thread.join();
        }
    }
    void setZone(const QString &, const QRect &zone) override
    {
        // The hook sees physical pixels; convert the zone through the screen it lies on.
        QRect z = zone;
        if (const QScreen *s = QGuiApplication::screenAt(zone.center())) {
            const qreal r = s->devicePixelRatio();
            const QPoint o = s->geometry().topLeft();
            z = QRect(o + (zone.topLeft() - o) * r, zone.size() * r);
        }
        g_x1 = z.left(); g_y1 = z.top(); g_x2 = z.right(); g_y2 = z.bottom();
    }
    void setEnabled(bool on) override { g_on = on; if (!on) g_hot = false; }

private:
    static LRESULT CALLBACK proc(int code, WPARAM w, LPARAM l)
    {
        if (code == HC_ACTION && w == WM_MOUSEMOVE && g_on) {
            const auto *m = reinterpret_cast<const MSLLHOOKSTRUCT *>(l);
            const bool hot = m->pt.x >= g_x1 && m->pt.x <= g_x2 && m->pt.y >= g_y1 && m->pt.y <= g_y2;
            if (hot != g_hot.exchange(hot))
                if (HookWatch *self = g_watch)
                    QMetaObject::invokeMethod(self, [self, hot] { emit self->hotChanged(hot); }, Qt::QueuedConnection);
        }
        return CallNextHookEx(nullptr, code, w, l);
    }

    std::thread m_thread;
    DWORD m_tid = 0;
};
#endif

// ---------------------------------------------------------------- Wayland: a 1 px strip
// A transparent raster window: it must draw a buffer to be mapped and to receive the pointer.
class StripWindow final : public QRasterWindow
{
public:
    StripWindow()
    {
        QSurfaceFormat f = format();
        f.setAlphaBufferSize(8);
        setFormat(f);
    }
    std::function<void(bool)> onHover;
protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRect(QPoint(), size()), Qt::transparent);
    }
    bool event(QEvent *e) override
    {
        if (e->type() == QEvent::Enter && onHover) onHover(true);
        if (e->type() == QEvent::Leave && onHover) onHover(false);
        return QRasterWindow::event(e); // QPaintDeviceWindow sets up painting here
    }
};

class StripWatch final : public EdgeWatch
{
public:
    explicit StripWatch(QObject *parent)
        : EdgeWatch(parent)
    {
        m_win.setFlags(Qt::FramelessWindowHint | Qt::WindowDoesNotAcceptFocus);
        m_win.onHover = [this](bool h) { if (h != m_hot) { m_hot = h; emit hotChanged(h); } };
    }
    bool available() const override { return layershell::LayerShell::instance().ok; }
    void setZone(const QString &side, const QRect &zone) override
    {
        using namespace layershell;
        LayerShell &ls = LayerShell::instance();
        if (!ls.ok)
            return;
        const bool wasVisible = m_win.isVisible();
        if (wasVisible)
            m_win.hide();
        int anchors = 0;
        if (side.contains(QLatin1String("right")) || side == QLatin1String("tr") || side == QLatin1String("br")) anchors |= AnchorRight;
        if (side.contains(QLatin1String("left")) || side == QLatin1String("tl") || side == QLatin1String("bl")) anchors |= AnchorLeft;
        if (side == QLatin1String("top") || side == QLatin1String("tr") || side == QLatin1String("tl")) anchors |= AnchorTop;
        if (side == QLatin1String("bottom") || side == QLatin1String("br") || side == QLatin1String("bl")) anchors |= AnchorBottom;
        // A side strip spans its edge: anchor both ends of it too.
        if (side == QLatin1String("right") || side == QLatin1String("left")) anchors |= AnchorTop | AnchorBottom;
        if (side == QLatin1String("top") || side == QLatin1String("bottom")) anchors |= AnchorLeft | AnchorRight;
        if (QScreen *s = QGuiApplication::screenAt(zone.center()))
            m_win.setScreen(s);
        m_win.resize(zone.size().expandedTo(QSize(1, 1)));
        if (QObject *o = ls.get(&m_win)) {
            ls.setLayer(o, LayerOverlay);
            ls.setAnchors(o, anchors);
            ls.setKeyboard(o, KeyboardNone);
            ls.setExclusiveZone(o, -1);
            ls.setScope(o, QStringLiteral("voicetotext-edge"));
            ls.setMargins(o, QMargins());
        }
        if (wasVisible || m_enabled)
            m_win.show();
    }
    void setEnabled(bool on) override
    {
        m_enabled = on;
        if (!available())
            return;
        if (on) m_win.show(); else { m_win.hide(); m_hot = false; }
    }

private:
    StripWindow m_win;
    bool m_enabled = false;
    bool m_hot = false;
};

} // namespace

std::unique_ptr<EdgeWatch> EdgeWatch::create(QObject *parent)
{
#ifdef Q_OS_WIN
    return std::make_unique<HookWatch>(parent);
#else
    if (QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
        return std::make_unique<StripWatch>(parent);
    return std::make_unique<PollWatch>(parent);
#endif
}
