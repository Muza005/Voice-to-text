#include "app/EdgeController.h"
#include "app/EdgeWatch.h"
#include "app/IconProvider.h"
#include "app/LayerShell.h"
#include "core/AppSettings.h"

#include <QGuiApplication>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QRasterWindow>
#include <QScreen>

using namespace layershell;

namespace {
constexpr int kWideWidth = 980; // top and bottom panels (canvas EdgePanels)

bool isWayland() { return QGuiApplication::platformName().startsWith(QLatin1String("wayland")); }

class PreviewWindow final : public QRasterWindow
{
protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRect(QPoint(), size()), QColor(128, 128, 140, 90));
    }
};
} // namespace

PanelLook::PanelLook(AppSettings *s, QObject *parent)
    : QObject(parent)
    , m_s(s)
{
    connect(s, &AppSettings::edgeChanged, this, &PanelLook::changed);
}
QString PanelLook::theme() const { return m_s->panelTheme(); }
QString PanelLook::accent() const { return m_s->panelAccent(); }

EdgeController::EdgeController(AppSettings *settings, QQmlApplicationEngine *mainEngine, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_main(mainEngine)
    , m_watch(EdgeWatch::create())
    , m_look(settings)
{
    m_delay.setSingleShot(true);
    connect(&m_delay, &QTimer::timeout, this, &EdgeController::show);
    m_hideTimer.setSingleShot(true);
    m_hideTimer.setInterval(450); // the slide-out takes 340 ms
    connect(&m_hideTimer, &QTimer::timeout, this, &EdgeController::hidden);
    connect(m_watch.get(), &EdgeWatch::hotChanged, this, &EdgeController::onHot);
    connect(settings, &AppSettings::edgeChanged, this, &EdgeController::apply);
    for (QScreen *s : QGuiApplication::screens())
        connect(s, &QScreen::geometryChanged, this, &EdgeController::apply);
    connect(qGuiApp, &QGuiApplication::screenAdded, this, &EdgeController::apply);
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, &EdgeController::apply);
    apply();
}

EdgeController::~EdgeController() = default;

bool EdgeController::available() const
{
    return m_watch->available();
}

QString EdgeController::problem() const
{
    return available() ? QString() : tr("This desktop cannot show a panel at the screen edge. Use the hotkeys or the window.");
}

QString EdgeController::slide() const
{
    const QString s = m_settings->edgeSide();
    if (s.size() != 2)
        return s;
    // Corners: from the left or right side, or from the top or bottom end.
    if (m_settings->edgeFrom() == QLatin1String("end"))
        return s.startsWith(QLatin1Char('t')) ? QStringLiteral("top") : QStringLiteral("bottom");
    return s.endsWith(QLatin1Char('r')) ? QStringLiteral("right") : QStringLiteral("left");
}

QScreen *EdgeController::edgeScreen() const
{
    // The outer monitor along the chosen edge of the whole desktop.
    const QList<QScreen *> screens = QGuiApplication::screens();
    if (screens.isEmpty())
        return nullptr;
    QRect all;
    for (QScreen *s : screens)
        all = all.united(s->geometry());
    const QString side = m_settings->edgeSide();
    QScreen *best = screens.first();
    auto score = [&](QScreen *s) {
        const QRect g = s->geometry();
        int v = 0;
        if (side.contains(QLatin1Char('r')) && !side.startsWith(QLatin1String("top"))) v += g.right() == all.right() ? 1000 : 0;
        if (side == QLatin1String("left") || side.endsWith(QLatin1Char('l'))) v += g.left() == all.left() ? 1000 : 0;
        if (side == QLatin1String("top") || side.startsWith(QLatin1Char('t'))) v += g.top() == all.top() ? 1000 : 0;
        if (side == QLatin1String("bottom") || side.startsWith(QLatin1Char('b'))) v += g.bottom() == all.bottom() ? 1000 : 0;
        return v + (s == QGuiApplication::primaryScreen() ? 1 : 0);
    };
    for (QScreen *s : screens)
        if (score(s) > score(best))
            best = s;
    return best;
}

void EdgeController::apply()
{
    emit layoutChanged();
    QScreen *s = edgeScreen();
    if (!s || !m_settings->edgeOn() || !available()) {
        m_watch->setEnabled(false);
        return;
    }
    const QRect g = s->geometry();
    const QString side = m_settings->edgeSide();
    QRect zone;
    if (side == QLatin1String("right")) zone = QRect(g.right(), g.top(), 1, g.height());
    else if (side == QLatin1String("left")) zone = QRect(g.left(), g.top(), 1, g.height());
    else if (side == QLatin1String("top")) zone = QRect(g.left(), g.top(), g.width(), 1);
    else if (side == QLatin1String("bottom")) zone = QRect(g.left(), g.bottom(), g.width(), 1);
    else {
        // Corners trigger only in the very corner (SPEC 7): a 2 px square.
        const int x = side.endsWith(QLatin1Char('r')) ? g.right() - 1 : g.left();
        const int y = side.startsWith(QLatin1Char('t')) ? g.top() : g.bottom() - 1;
        zone = QRect(x, y, 2, 2);
    }
    m_watch->setZone(side, zone);
    m_watch->setEnabled(true);
    if (m_panel && m_panel->isVisible())
        placeWindow(m_panel, true);
}

void EdgeController::onHot(bool hot)
{
    if (hot && !m_shown)
        m_delay.start(m_settings->edgeDelay());
    else if (!hot)
        m_delay.stop();
}

QRect EdgeController::panelRect() const
{
    QScreen *s = edgeScreen();
    const QRect a = s ? s->availableGeometry() : QRect(0, 0, 1280, 800);
    const QString from = slide();
    const int w = std::min(m_settings->edgeWidth(), a.width());
    const int h = std::min(m_settings->edgeHeight(), a.height());
    const int ww = std::min(kWideWidth, a.width() - 40);
    if (from == QLatin1String("right")) return QRect(a.right() - w + 1, a.top(), w, a.height());
    if (from == QLatin1String("left")) return QRect(a.left(), a.top(), w, a.height());
    if (from == QLatin1String("top")) return QRect(a.center().x() - ww / 2, a.top(), ww, h);
    return QRect(a.center().x() - ww / 2, a.bottom() - h + 1, ww, h);
}

void EdgeController::placeWindow(QWindow *w, bool keyboard)
{
    const QRect r = panelRect();
    LayerShell &ls = LayerShell::instance();
    if (isWayland() && ls.ok) {
        const QString from = slide();
        int anchors = 0;
        if (from == QLatin1String("right")) anchors = AnchorRight | AnchorTop | AnchorBottom;
        else if (from == QLatin1String("left")) anchors = AnchorLeft | AnchorTop | AnchorBottom;
        else if (from == QLatin1String("top")) anchors = AnchorTop;
        else anchors = AnchorBottom;
        if (QScreen *s = edgeScreen())
            w->setScreen(s);
        w->resize(r.size());
        if (QObject *o = ls.get(w)) {
            ls.setLayer(o, LayerTop);
            ls.setAnchors(o, anchors);
            ls.setKeyboard(o, keyboard ? KeyboardOnDemand : KeyboardNone);
            ls.setExclusiveZone(o, 0); // 0: stays clear of the taskbar and other panels
            ls.setScope(o, keyboard ? QStringLiteral("voicetotext-panel") : QStringLiteral("voicetotext-preview"));
            ls.setMargins(o, QMargins());
        }
        return;
    }
    w->setGeometry(r);
}

void EdgeController::ensurePanel()
{
    if (m_panel)
        return;
    m_engine = std::make_unique<QQmlApplicationEngine>();
    m_engine->addImageProvider(QStringLiteral("icon"), new IconProvider);
    m_engine->rootContext()->setContextProperty(QStringLiteral("look"), &m_look);
    m_engine->loadFromModule("VoiceToText", "EdgePanel");
    if (m_engine->rootObjects().isEmpty())
        return;
    m_panel = qobject_cast<QQuickWindow *>(m_engine->rootObjects().first());
    if (!m_panel)
        return;
    m_panel->setColor(Qt::transparent);
    m_panel->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint | Qt::NoDropShadowWindowHint);
}

void EdgeController::show()
{
    if (m_shown || !m_settings->edgeOn())
        return;
    ensurePanel();
    if (!m_panel)
        return;
    m_hideTimer.stop();
    placeWindow(m_panel, true);
    m_panel->show();
    m_shown = true;
    emit shownChanged();
}

void EdgeController::hide()
{
    if (!m_shown)
        return;
    m_shown = false;
    emit shownChanged();       // the panel slides out
    m_hideTimer.start();
}

void EdgeController::hidden()
{
    if (!m_shown && m_panel)
        m_panel->hide();
}

void EdgeController::openMain(const QString &page, const QString &section)
{
    const auto roots = m_main->rootObjects();
    if (roots.isEmpty())
        return;
    QObject *win = roots.first();
    if (!section.isEmpty())
        if (QObject *sp = win->findChild<QObject *>(QStringLiteral("settingsPage")))
            sp->setProperty("section", section);
    win->setProperty("page", page.isEmpty() ? QStringLiteral("main") : page);
    if (auto *w = qobject_cast<QWindow *>(win)) {
        if (w->visibility() == QWindow::Minimized || !w->isVisible())
            w->showNormal();
        w->raise();
        w->requestActivate();
    }
}

void EdgeController::setPreview(bool on)
{
    if (!on) {
        if (m_preview)
            m_preview->hide();
        return;
    }
    if (!m_preview) {
        m_preview = std::make_unique<PreviewWindow>();
        QSurfaceFormat f = m_preview->format();
        f.setAlphaBufferSize(8);
        m_preview->setFormat(f);
        m_preview->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint | Qt::WindowTransparentForInput
                            | Qt::WindowDoesNotAcceptFocus);
    }
    placeWindow(m_preview.get(), false);
    m_preview->show();
    m_preview->update();
}
