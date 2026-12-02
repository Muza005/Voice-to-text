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
#include <QStyleHints>

#include <algorithm>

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

// D-070: a 4 px strip along the edge that grows while the cursor waits there (EdgePanels:111-114).
class ArmStrip final : public QRasterWindow
{
public:
    QColor color;
    qreal grow = 0;      // 0..1 of the length
    qreal fade = 1;      // 0..1 opacity factor
    bool vertical = true;
    int anchor = 0;      // 0 grows from the middle, -1 from the top/left end, 1 from the bottom/right end

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRect(QPoint(), size()), Qt::transparent);
        const int full = vertical ? height() : width();
        const int len = qRound(full * std::clamp(grow, 0.0, 1.0));
        if (len <= 0 || fade <= 0)
            return;
        const int at = anchor < 0 ? 0 : anchor > 0 ? full - len : (full - len) / 2;
        QColor c = color;
        c.setAlphaF(float(0.85 * std::clamp(fade, 0.0, 1.0)));
        p.fillRect(vertical ? QRect(0, at, width(), len) : QRect(at, 0, len, height()), c);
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
    m_armTimer.setInterval(16);
    connect(&m_armTimer, &QTimer::timeout, this, &EdgeController::armTick);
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
        setArming(false);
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
    // the grey preview follows the size slider while it moves
    if (m_preview && m_preview->isVisible()) {
        placeWindow(m_preview.get(), false);
        m_preview->update();
    }
}

void EdgeController::onHot(bool hot)
{
    if (hot && !m_shown) {
        m_delay.start(m_settings->edgeDelay());
        setArming(true);
    } else if (!hot) {
        m_delay.stop();
        setArming(false);
    }
}

QRect EdgeController::stripRect() const
{
    QScreen *s = edgeScreen();
    if (!s)
        return {};
    constexpr int kThick = 4, kCorner = 120;
    const QRect g = s->geometry();
    const QString side = m_settings->edgeSide();
    if (side == QLatin1String("right")) return QRect(g.right() - kThick + 1, g.top(), kThick, g.height());
    if (side == QLatin1String("left")) return QRect(g.left(), g.top(), kThick, g.height());
    if (side == QLatin1String("top")) return QRect(g.left(), g.top(), g.width(), kThick);
    if (side == QLatin1String("bottom")) return QRect(g.left(), g.bottom() - kThick + 1, g.width(), kThick);
    // Corners: a short strip on the side the panel comes from, starting in the corner.
    const bool right = side.endsWith(QLatin1Char('r')), top = side.startsWith(QLatin1Char('t'));
    if (tall())
        return QRect(right ? g.right() - kThick + 1 : g.left(), top ? g.top() : g.bottom() - kCorner + 1, kThick, kCorner);
    return QRect(right ? g.right() - kCorner + 1 : g.left(), top ? g.top() : g.bottom() - kThick + 1, kCorner, kThick);
}

void EdgeController::setArming(bool on)
{
    if (m_arming == on)
        return;
    m_arming = on;
    if (on) {
        m_armClock.restart();
        m_stripFade = 1;
        // Wayland needs a layer-shell surface for this; there the QML side can use arming/armProgress.
        if (!isWayland()) {
            if (!m_strip) {
                m_strip = std::make_unique<ArmStrip>();
                QSurfaceFormat f = m_strip->format();
                f.setAlphaBufferSize(8);
                m_strip->setFormat(f);
                m_strip->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint
                                  | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus | Qt::NoDropShadowWindowHint);
            }
            auto *strip = static_cast<ArmStrip *>(m_strip.get());
            const QString theme = m_settings->panelTheme() == QLatin1String("app") ? m_settings->theme() : m_settings->panelTheme();
            const bool dark = theme == QLatin1String("dark")
                || (theme == QLatin1String("system") && QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Dark);
            const QString accent = m_settings->panelAccent() == QLatin1String("app") ? m_settings->accent() : m_settings->panelAccent();
            // Theme.qml accentText: the soft accent on dark, the fill on light.
            strip->color = QColor(dark ? AppSettings::accentSoftColor(accent) : AppSettings::accentColor(accent));
            const QRect r = stripRect();
            const QString side = m_settings->edgeSide();
            strip->vertical = r.height() > r.width();
            strip->anchor = side.size() != 2 ? 0
                : strip->vertical ? (side.startsWith(QLatin1Char('t')) ? -1 : 1)
                                  : (side.endsWith(QLatin1Char('r')) ? 1 : -1);
            strip->grow = 0;
            strip->fade = 1;
            m_strip->setGeometry(r);
            m_strip->show();
            m_strip->update();
        }
        m_armTimer.start();
    } else if (m_armProgress != 0) {
        m_armProgress = 0;
        emit armProgressChanged();
    }
    emit armingChanged();
}

void EdgeController::armTick()
{
    auto *strip = static_cast<ArmStrip *>(m_strip.get());
    if (m_arming) {
        const int delay = m_settings->edgeDelay();
        const qreal p = delay <= 0 ? 1.0 : std::min<qreal>(1.0, qreal(m_armClock.elapsed()) / delay);
        if (p != m_armProgress) {
            m_armProgress = p;
            emit armProgressChanged();
        }
        if (strip) {
            strip->grow = p;
            strip->update();
        }
        return;
    }
    // Arming is over (the panel came or the cursor left): the strip fades out in .15 s.
    m_stripFade -= 16.0 / 150.0;
    if (strip) {
        strip->fade = m_stripFade;
        strip->update();
    }
    if (m_stripFade <= 0) {
        m_armTimer.stop();
        if (m_strip)
            m_strip->hide();
    }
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
    setArming(false);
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
