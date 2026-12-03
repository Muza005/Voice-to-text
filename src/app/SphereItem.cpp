#include "app/SphereItem.h"
#include "motion/MotionClock.h"

#include <QFont>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QPainter>
#include <QSGGeometryNode>
#include <QSGVertexColorMaterial>
#include <QQuickWindow>
#include <QRandomGenerator>

#include <algorithm>
#include <cmath>
#include <numeric>

namespace {
double clampd(double v, double a, double b) { return std::max(a, std::min(b, v)); }
double lerp(double a, double b, double t) { return a + (b - a) * t; }
double rnd() { return QRandomGenerator::global()->generateDouble(); }
constexpr int kSeg = 12;                 // segments of one dot
constexpr int kVerts = 1 + 2 * kSeg;      // centre, inner ring, rim
constexpr int kIdx = kSeg * 3 + kSeg * 6; // centre fan + the soft band
} // namespace

SphereItem::SphereItem(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents);
    setAcceptedMouseButtons(Qt::LeftButton);
    auto fill = [](QVector<float> &a) { a.resize(N); a.fill(0); };
    for (auto *a : {&bx, &by, &bz, &s, &v, &dl, &tx, &ty, &jx, &jy, &sw, &bd})
        fill(*a);
    nS.resize(N * 8);
    const double GA = M_PI * (3 - std::sqrt(5.0));
    for (int i = 0; i < N; ++i) {
        const double y = 1 - (double(i) / (N - 1)) * 2, r = std::sqrt(1 - y * y), th = GA * i;
        bx[i] = std::cos(th) * r;
        by[i] = y;
        bz[i] = std::sin(th) * r;
        jx[i] = (rnd() - .5) * 70;
        jy[i] = 40 + rnd() * 60;
        sw[i] = .7 + rnd() * .6;
        bd[i] = 1.6 + rnd() * 2.4;
        const double a1 = bx[i] * 2.3, a2 = by[i] * 2.9 + 1.3, a3 = bz[i] * 2.1 + .5, a4 = bx[i] * 5.1 + by[i] * 3.7;
        const int o = i * 8;
        nS[o] = std::sin(a1); nS[o + 1] = std::cos(a1); nS[o + 2] = std::sin(a2); nS[o + 3] = std::cos(a2);
        nS[o + 4] = std::sin(a3); nS[o + 5] = std::cos(a3); nS[o + 6] = std::sin(a4); nS[o + 7] = std::cos(a4);
    }
    m_dots.reserve(N);
    m_clock.start();
    m_timer.setTimerType(Qt::PreciseTimer);
    m_timer.setInterval(16);
    connect(&m_timer, &QTimer::timeout, this, &SphereItem::tick);
    // The timer runs only while there is something to move: shown, in a shown window, and above
    // level 0 (level 0 draws one still frame). A window in the tray wakes nothing.
    connect(this, &QQuickItem::visibleChanged, this, &SphereItem::syncTimer);
    connect(this, &QQuickItem::windowChanged, this, [this](QQuickWindow *w) {
        if (w)
            connect(w, &QWindow::visibilityChanged, this, &SphereItem::syncTimer, Qt::UniqueConnection);
        syncTimer();
    });
    connect(MotionClock::instance(), &MotionClock::levelChanged, this, [this] { m_drawnStill = false; syncTimer(); });
    connect(this, &SphereItem::textChanged, this, [this] { m_targetsDirty = true; });
    // A sphere that is only a picture (the launch screen over the whole window) must not take
    // the pointer at all: an accepted hover would stop it from reaching everything under it.
    connect(this, &SphereItem::changed, this, [this] {
        setAcceptedMouseButtons(m_interactive ? Qt::LeftButton : Qt::NoButton);
        if (!m_interactive) { hoverOn = false; dragging = false; }
    });
    syncTimer();
}

void SphereItem::syncTimer()
{
    const QWindow *w = window();
    const bool run = isVisible() && w && w->isVisible() && w->visibility() != QWindow::Minimized
        && !(MotionClock::instance()->level() == 0 && m_drawnStill);
    if (run && !m_timer.isActive()) {
        m_last = m_clock.elapsed();
        m_timer.start();
    } else if (!run && m_timer.isActive()) {
        m_timer.stop();
    }
}

void SphereItem::setPhase(const QString &p)
{
    if (p == m_phase)
        return;
    if (p == QLatin1String("idle")) {
        burst = 0;
        userAt = t;
    }
    m_phase = p;
    m_drawnStill = false;
    syncTimer();
    emit phaseChanged();
}

void SphereItem::setColor(const QColor &c)
{
    if (c == m_color)
        return;
    m_color = c;
    m_drawnStill = false;
    syncTimer();
    emit colorChanged();
}

double SphereItem::progress() const
{
    double a = 0;
    for (int i = 0; i < N; ++i)
        a += clampd(s[i], 0, 1);
    return a / N;
}

double SphereItem::restRadius() const
{
    return std::min({92.0, width() * .24, height() * .26});
}

void SphereItem::control(bool on) { ctl = on; if (!on) ctlHasC = false; }
void SphereItem::setMode(int m) { modeTo(m); }

void SphereItem::moveTo(double x, double y, double r, double k, double c)
{
    ctl = true;
    ctlHasC = true;
    ctlC[0] = x; ctlC[1] = y; ctlC[2] = r;
    if (k > 0) { CX.k = CY.k = RR.k = k; CX.c = CY.c = RR.c = c; }
}

void SphereItem::jump(double x, double y, double r)
{
    CX.x = CX.t = x; CY.x = CY.t = y; RR.x = RR.t = r;
    CX.v = CY.v = RR.v = 0; CX.on = 1;
    ctl = true; ctlHasC = true; ctlC[0] = x; ctlC[1] = y; ctlC[2] = r;
}

QVariantMap SphereItem::snapshot() const
{
    return {{QStringLiteral("t"), t}, {QStringLiteral("yaw"), yaw}, {QStringLiteral("yawV"), yawV}, {QStringLiteral("pitch"), pitch.x}};
}

void SphereItem::adopt(const QVariantMap &o)
{
    t = o.value(QStringLiteral("t")).toDouble();
    yaw = o.value(QStringLiteral("yaw")).toDouble();
    yawV = o.value(QStringLiteral("yawV")).toDouble();
    pitch.x = pitch.t = o.value(QStringLiteral("pitch")).toDouble();
    userAt = t;
}

void SphereItem::geometryChange(const QRectF &n, const QRectF &o)
{
    QQuickItem::geometryChange(n, o);
    if (n.size() != o.size()) {
        m_targetsDirty = true;
        m_drawnStill = false;
        syncTimer();
    }
}

// The dots of the word: the text drawn white, sampled on a grid fine enough for at most N dots.
void SphereItem::targets()
{
    m_targetsDirty = false;
    const int W = int(std::ceil(width())), H = int(std::ceil(height()));
    if (W < 2 || H < 2)
        return;
    QImage o(W, H, QImage::Format_ARGB32_Premultiplied);
    o.fill(Qt::transparent);
    {
        QPainter x(&o);
        x.setRenderHint(QPainter::Antialiasing);
        x.setRenderHint(QPainter::TextAntialiasing);
        const int fs = m_fs > 0 ? m_fs : int(std::round(clampd(W * .19, 52, 70)));
        QFont f = QGuiApplication::font();
        f.setPixelSize(fs);
        f.setWeight(QFont::DemiBold);
        f.setLetterSpacing(QFont::AbsoluteSpacing, -fs * .036);
        x.setFont(f);
        x.setPen(Qt::white);
        const QFontMetricsF fm(f);
        const double tw = fm.horizontalAdvance(m_text);
        x.drawText(QPointF(W / 2.0 - tw / 2, H / 2.0 + 2 + (fm.ascent() - fm.descent()) / 2), m_text);
    }
    QVector<double> list;
    for (double g = 1.2; g < 4; g += .08) {
        list.clear();
        for (double y = 0; y < H; y += g)
            for (double xx = 0; xx < W; xx += g)
                if (qAlpha(o.pixel(int(xx), int(y))) > 140)
                    list << xx << y;
        if (list.size() / 2 <= N)
            break;
    }
    const int M = list.size() / 2;
    if (!M)
        return;
    QVector<int> idx(M);
    std::iota(idx.begin(), idx.end(), 0);
    for (int i = M - 1; i > 0; --i)
        std::swap(idx[i], idx[int(rnd() * (i + 1))]);
    minx = 1e9; maxx = -1e9;
    for (int i = 0; i < N; ++i) {
        const int k = idx[i % M];
        tx[i] = list[k * 2] - W / 2.0;
        ty[i] = list[k * 2 + 1] - H / 2.0;
        minx = std::min(minx, double(tx[i]));
        maxx = std::max(maxx, double(tx[i]));
    }
}

void SphereItem::modeTo(int m)
{
    mode = m;
    modeAt = t;
    const double span = std::max(1.0, maxx - minx);
    for (int i = 0; i < N; ++i)
        dl[i] = m ? t + .12 + (tx[i] - minx) / span * .85 + rnd() * .16 : t + rnd() * .42;
}

void SphereItem::tick()
{
    // nothing to move while the window is hidden in the tray or minimized
    if (!isVisible() || width() < 2 || !window() || !window()->isExposed()) {
        m_last = m_clock.elapsed();
        return;
    }
    const int L = MotionClock::instance()->level();
    const qint64 now = m_clock.elapsed();
    // level 0 one still frame, level 1 15 times a second, level 2 30
    if ((L == 0 && m_drawnStill) || (L == 1 && now - m_last < 66) || (L == 2 && now - m_last < 32))
        return;
    double dt = std::min((now - m_last) / 1000.0, L == 1 ? .1 : L == 2 ? .05 : 1.0 / 30);
    m_last = now;
    if (L == 0) { dt = 0; m_drawnStill = true; QTimer::singleShot(0, this, &SphereItem::syncTimer); } else m_drawnStill = false;
    t += dt;
    step(dt);
    update();
}

void SphereItem::step(double dt)
{
    if (m_targetsDirty)
        targets();
    const double W = width(), H = height();
    const bool idle = m_phase == QLatin1String("idle");
    const bool autoMode = idle && !ctl && t - userAt > 8;
    if (autoMode) {
        if (!wasAuto) { aStart = t; if (mode) modeTo(0); }
        const double p = std::fmod(t - aStart, 7.6);
        if (p > 3.2 && p < 5.6 && !mode) modeTo(1);
        if ((p < 3.2 || p >= 5.6) && mode && t - modeAt > 1) modeTo(0);
    }
    wasAuto = autoMode;
    if (!idle && mode)
        modeTo(0);

    speed.t = 1; amp.t = 1;
    st(speed, dt); st(amp, dt);
    if (m_phase == QLatin1String("burst")) burst = std::min(1.0, burst + dt / .75);
    else burst = std::max(0.0, burst - dt / .4);

    const double base = .38 * speed.x;
    if (!dragging) {
        yawV += (base - yawV) * (1 - std::exp(-dt * 1.4));
        pitch.t += (.32 - pitch.t) * (1 - std::exp(-dt * .8));
    }
    yaw += yawV * dt;
    if (ctl && ctlHasC) { CX.t = ctlC[0]; CY.t = ctlC[1]; RR.t = ctlC[2]; }
    else { CX.t = W / 2; CY.t = H / 2; RR.t = restRadius(); }
    if (!CX.on) { CX.x = CX.t; CY.x = CY.t; RR.x = RR.t; CX.on = 1; }
    st(CX, dt); st(CY, dt); st(RR, dt);
    const double cx = CX.x, cy = CY.x, R = RR.x;
    hov.t = hoverOn && !dragging ? 1 : 0; st(hov, dt);
    hx.t = hoverOn ? clampd((mx - cx) / W, -.5, .5) : 0;
    hy.t = hoverOn ? clampd((my - cy) / H, -.5, .5) : 0;
    st(hx, dt); st(hy, dt); st(pitch, dt);
    const double ry = yaw + hx.x * .5, rx = pitch.x + hy.x * .4;
    const double cyw = std::cos(ry), syw = std::sin(ry), cxp = std::cos(rx), sxp = std::sin(rx);
    const double tsp = 1 + (speed.x - 1) * .45;
    const double tt = t * tsp, gb = .025 * amp.x * std::sin(t * 1.7 * tsp);
    const double F = 520, zf = R * .75, k = 72, c = 11;
    const double be = burst * burst * (3 - 2 * burst);
    const int L = MotionClock::instance()->level();
    const int K = L == 3 ? 1 : L == 2 ? 2 : 3; // fewer dots on lighter levels
    const double s1 = std::sin(tt * .9), c1 = std::cos(tt * .9), s2 = std::sin(-tt * .7), c2 = std::cos(-tt * .7);
    const double s3 = std::sin(tt * 1.1), c3 = std::cos(tt * 1.1), s4 = std::sin(-tt * 1.3), c4 = std::cos(-tt * 1.3);
    m_dots.clear();
    for (int i = 0; i < N; i += K) {
        const double px = bx[i], py = by[i], pz = bz[i];
        const int o = i * 8;
        const double nz = (.1 * (nS[o] * c1 + nS[o + 1] * s1) * (nS[o + 2] * c2 + nS[o + 3] * s2) * (nS[o + 4] * c3 + nS[o + 5] * s3)
                           + .018 * (nS[o + 6] * c4 + nS[o + 7] * s4)) * amp.x;
        const double r = R * (1 + nz + gb);
        double x = (px * cyw - pz * syw) * r, z = (px * syw + pz * cyw) * r, y = py * r;
        const double y2 = y * cxp - z * sxp;
        z = y * sxp + z * cxp;
        y = y2;
        const double sc = F / (F - z);
        double sx = cx + x * sc, sy = cy + y * sc;
        const double front = clampd((z / R + 1) / 2, 0, 1);
        if (hov.x > .01) {
            const double dx = sx - mx, dy = sy - my, d = std::hypot(dx, dy) + .001;
            if (d < 64) {
                const double f = std::pow(1 - d / 64, 2) * 18 * hov.x * (.3 + .7 * front) * (1 - s[i]);
                sx += dx / d * f; sy += dy / d * f;
            }
        }
        const double blur = clampd(std::abs(z - zf) / (R * 1.5), 0, 1);
        double size = (1.35 + .7 * front) * sc + blur * blur * 6.5;
        double al = (.16 + .84 * front) * (1 - blur * .45) / (1 + blur * blur * 2.2);
        double soft = blur;
        const double tg = t >= dl[i] ? mode : 1 - mode;
        if (s[i] != tg || v[i] != 0) {
            const double h = dt / 2;
            for (int n = 0; n < 2; ++n) { v[i] += (-k * (s[i] - tg) - c * v[i]) * h; s[i] += v[i] * h; }
            if (std::abs(s[i] - tg) < 1e-4 && std::abs(v[i]) < 1e-3) { s[i] = tg; v[i] = 0; }
        }
        double X = sx, Y = sy;
        const double u = clampd(s[i], 0, 1);
        if (s[i] > 0) {
            const double ox = sx - cx, oy = sy - cy, ol = std::hypot(ox, oy) + .001;
            const double p1x = sx - oy / ol * 80 * sw[i], p1y = sy + ox / ol * 80 * sw[i] - 20;
            const double TX = cx + tx[i], TY = cy + ty[i];
            const double p2x = TX + jx[i], p2y = TY - jy[i];
            const double e = 1 - u, b0 = e * e * e, b1 = 3 * e * e * u, b2 = 3 * e * u * u, b3 = u * u * u;
            X = b0 * sx + b1 * p1x + b2 * p2x + b3 * TX;
            Y = b0 * sy + b1 * p1y + b2 * p2y + b3 * TY;
            if (s[i] > 1) { const double oo = (s[i] - 1) * 1.2; X += (TX - p2x) * oo; Y += (TY - p2y) * oo; }
            const double fly = std::sin(u * M_PI);
            size = lerp(size, 2.1, u) + fly * .6;
            al = lerp(al, 1, u);
            soft = lerp(soft, 0, std::min(1.0, u * 1.6));
        }
        if (be > 0) {
            const double ox = X - cx, oy = Y - cy;
            X = cx + ox * (1 + be * bd[i]) + jx[i] * be * .6;
            Y = cy + oy * (1 + be * bd[i]) - jy[i] * be * .3;
            al *= 1 - be; size *= 1 + be * .8; soft = lerp(soft, 1, be);
        }
        m_dots.push_back({float(X), float(Y), float(size), float(clampd(al, 0, 1)), float(soft * .85)});
    }
    // the colour follows its target (1 − e^(−6 dt))
    const double target[3] = {m_color.redF(), m_color.greenF(), m_color.blueF()};
    for (int j = 0; j < 3; ++j)
        m_col[j] += (target[j] - m_col[j]) * (dt > 0 ? (1 - std::exp(-dt * 6)) : 1);
}

// Every dot: a fan from the centre to an inner ring at full alpha, then a band to the rim where the
// alpha falls to 0, which is the canvas shader's 1 − smoothstep(1 − e, 1, r) with a straight ramp
// (the same to the eye on discs of 2 to 10 px). The shader keeps at least a 1.8 px soft edge.
QSGNode *SphereItem::updatePaintNode(QSGNode *old, UpdatePaintNodeData *)
{
    auto *node = static_cast<QSGGeometryNode *>(old);
    if (!node) {
        node = new QSGGeometryNode;
        auto *g = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0, 0, QSGGeometry::UnsignedIntType);
        g->setDrawingMode(QSGGeometry::DrawTriangles);
        node->setGeometry(g);
        node->setFlag(QSGNode::OwnsGeometry);
        node->setMaterial(new QSGVertexColorMaterial);
        node->setFlag(QSGNode::OwnsMaterial);
    }
    if (m_dots.isEmpty())
        step(0);
    static float cs[kSeg], sn[kSeg];
    static bool table = false;
    if (!table) {
        for (int k = 0; k < kSeg; ++k) { cs[k] = float(std::cos(2 * M_PI * k / kSeg)); sn[k] = float(std::sin(2 * M_PI * k / kSeg)); }
        table = true;
    }
    int n = 0;
    for (const Dot &d : m_dots)
        if (d.a > 0.003f && d.size > 0.1f)
            ++n;
    QSGGeometry *g = node->geometry();
    if (g->vertexCount() != n * kVerts)
        g->allocate(n * kVerts, n * kIdx);
    auto *vx = g->vertexDataAsColoredPoint2D();
    quint32 *ix = g->indexDataAsUInt();
    const float R = float(m_col[0]), G = float(m_col[1]), B = float(m_col[2]);
    quint32 base = 0;
    for (const Dot &d : m_dots) {
        if (d.a <= 0.003f || d.size <= 0.1f)
            continue;
        const float soft = std::max(d.soft, 1.8f / d.size);
        const float ro = d.size / 2, ri = ro * (1 - std::min(1.f, soft));
        const uchar a = uchar(std::clamp(d.a, 0.f, 1.f) * 255 + .5f);
        const uchar r = uchar(R * a + .5f), gg = uchar(G * a + .5f), b = uchar(B * a + .5f);   // premultiplied
        vx[0].set(d.x, d.y, r, gg, b, a);
        for (int k = 0; k < kSeg; ++k) {
            vx[1 + k].set(d.x + cs[k] * ri, d.y + sn[k] * ri, r, gg, b, a);
            vx[1 + kSeg + k].set(d.x + cs[k] * ro, d.y + sn[k] * ro, 0, 0, 0, 0);
        }
        for (int k = 0; k < kSeg; ++k) {
            const quint32 i0 = base + 1 + k, i1 = base + 1 + (k + 1) % kSeg;
            const quint32 o0 = i0 + kSeg, o1 = i1 + kSeg;
            *ix++ = base; *ix++ = i0; *ix++ = i1;
            *ix++ = i0; *ix++ = o0; *ix++ = o1;
            *ix++ = i0; *ix++ = o1; *ix++ = i1;
        }
        vx += kVerts;
        base += kVerts;
    }
    node->markDirty(QSGNode::DirtyGeometry);
    return node;
}

// ---- pointer: hover push, drag to spin, tap
void SphereItem::mousePressEvent(QMouseEvent *e)
{
    if (!m_interactive) { e->ignore(); return; }
    userAt = t;
    dragging = true;
    drag = {e->position().x(), e->position().y(), e->position().x(), e->position().y(), double(m_clock.elapsed()), false, 0};
}

void SphereItem::mouseMoveEvent(QMouseEvent *e)
{
    const double x = e->position().x(), y = e->position().y();
    mx = x; my = y;
    if (!dragging) return;
    const double dx = x - drag.x, dy = y - drag.y, dt = std::max(1.0 / 60, (m_clock.elapsed() - drag.ms) / 1000.0);
    if (std::hypot(x - drag.x0, y - drag.y0) > 6) drag.moved = true;
    if (drag.moved) {
        yaw += dx * .011;
        drag.vx = lerp(drag.vx, dx * .011 / dt, .5);
        yawV = clampd(drag.vx, -4, 4);
        pitch.t = clampd(pitch.t + dy * .006, -.6, 1.1);
    }
    drag.x = x; drag.y = y; drag.ms = m_clock.elapsed();
}

void SphereItem::mouseReleaseEvent(QMouseEvent *)
{
    if (!dragging) return;
    if (!drag.moved) {
        if (m_phase == QLatin1String("idle")) {
            // a tap: the screen may use it (run); otherwise the dots spell the word
            if (isSignalConnected(QMetaMethod::fromSignal(&SphereItem::tapped))) { if (mode) modeTo(0); emit tapped(); }
            else modeTo(mode ? 0 : 1);
        }
    } else {
        pitch.t = clampd(pitch.t, -.2, .8);
    }
    dragging = false;
    userAt = t;
}
