#include "app/AnimIcon.h"
#include "motion/MotionClock.h"
#include "motion/SpringMath.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QPainter>
#include <QRegularExpression>
#include <QtMath>

#include <cmath>
#include <functional>
#include <map>

namespace {

// ---------------------------------------------------------------- definitions
const QJsonObject &library()
{
    static const QJsonObject lib = [] {
        QFile f(QStringLiteral(":/motion/icons.json"));
        if (!f.open(QIODevice::ReadOnly))
            return QJsonObject();
        return QJsonDocument::fromJson(f.readAll()).object();
    }();
    return lib;
}

// parseFloat of JavaScript: the leading number of "50deg", "-3px", "0.5".
double num(const QJsonValue &v)
{
    if (v.isDouble())
        return v.toDouble();
    if (v.isString()) {
        static const QRegularExpression lead(QStringLiteral("^\\s*[-+]?(\\d+\\.?\\d*|\\.\\d+)([eE][-+]?\\d+)?"));
        const auto m = lead.match(v.toString());
        return m.hasMatch() ? m.captured(0).toDouble() : 0;
    }
    return 0;
}

// ---------------------------------------------------------------- easing (kit bez / EASES)
using Ease = std::function<double(double)>;

Ease bez(double x1, double y1, double x2, double y2)
{
    const double cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
    const double cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
    return [=](double x) {
        if (x <= 0 || x >= 1)
            return x;
        auto sx = [&](double t) { return ((ax * t + bx) * t + cx) * t; };
        auto sy = [&](double t) { return ((ay * t + by) * t + cy) * t; };
        auto dx = [&](double t) { return (3 * ax * t + 2 * bx) * t + cx; };
        double t = x;
        for (int i = 0; i < 8; ++i) {
            const double e = sx(t) - x, d = dx(t);
            if (std::abs(e) < 1e-5 || d == 0)
                break;
            t -= e / d;
        }
        return sy(std::clamp(t, 0.0, 1.0));
    };
}

Ease easeOf(const QJsonValue &e)
{
    if (e.isArray()) {
        const QJsonArray a = e.toArray();
        if (a.size() == 4)
            return bez(num(a[0]), num(a[1]), num(a[2]), num(a[3]));
    }
    const QString n = e.toString();
    if (n == QLatin1String("linear")) return [](double t) { return t; };
    if (n == QLatin1String("easeIn")) return bez(.42, 0, 1, 1);
    if (n == QLatin1String("easeInOut")) return bez(.42, 0, .58, 1);
    if (n == QLatin1String("circOut")) return [](double t) { return std::sqrt(1 - (t - 1) * (t - 1)); };
    if (n == QLatin1String("backOut")) return bez(.33, 1.53, .69, .99);
    if (n == QLatin1String("anticipate")) return bez(.36, 0, .66, -.56);
    return bez(0, 0, .58, 1); // easeOut
}

// ---------------------------------------------------------------- numbers inside strings (lerpStr)
const QRegularExpression &numRe()
{
    static const QRegularExpression re(QStringLiteral("-?\\d*\\.?\\d+(e-?\\d+)?"));
    return re;
}

QList<double> numsOf(const QString &s)
{
    QList<double> out;
    auto it = numRe().globalMatch(s);
    while (it.hasNext())
        out << it.next().captured(0).toDouble();
    return out;
}

QString lerpStr(const QString &a, const QString &b, double t)
{
    const QList<double> na = numsOf(a), nb = numsOf(b);
    if (na.size() != nb.size())
        return t < .5 ? a : b;
    QString out;
    int last = 0, i = 0;
    auto it = numRe().globalMatch(b);
    while (it.hasNext()) {
        const auto m = it.next();
        out += b.mid(last, m.capturedStart() - last);
        const double v = na[i] + (nb[i] - na[i]) * t;
        out += QString::number(std::round(v * 1000) / 1000, 'g', 10);
        last = m.capturedEnd();
        ++i;
    }
    out += b.mid(last);
    return out;
}

// ---------------------------------------------------------------- SVG path data → QPainterPath
void arcToBeziers(QPainterPath &p, QPointF from, double rx, double ry, double phiDeg, bool large, bool sweep, QPointF to)
{
    if (rx == 0 || ry == 0) {
        p.lineTo(to);
        return;
    }
    rx = std::abs(rx);
    ry = std::abs(ry);
    const double phi = qDegreesToRadians(phiDeg), cs = std::cos(phi), sn = std::sin(phi);
    const double dx = (from.x() - to.x()) / 2, dy = (from.y() - to.y()) / 2;
    const double x1 = cs * dx + sn * dy, y1 = -sn * dx + cs * dy;
    double lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry);
    if (lambda > 1) {
        rx *= std::sqrt(lambda);
        ry *= std::sqrt(lambda);
    }
    const double num1 = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1;
    const double den = rx * rx * y1 * y1 + ry * ry * x1 * x1;
    double coef = den == 0 ? 0 : std::sqrt(std::max(0.0, num1 / den));
    if (large == sweep)
        coef = -coef;
    const double cxp = coef * rx * y1 / ry, cyp = -coef * ry * x1 / rx;
    const double cx = cs * cxp - sn * cyp + (from.x() + to.x()) / 2;
    const double cy = sn * cxp + cs * cyp + (from.y() + to.y()) / 2;
    auto angle = [](double ux, double uy, double vx, double vy) {
        const double a = std::atan2(ux * vy - uy * vx, ux * vx + uy * vy);
        return a;
    };
    const double th1 = angle(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry);
    double dth = angle((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry);
    if (!sweep && dth > 0)
        dth -= 2 * M_PI;
    else if (sweep && dth < 0)
        dth += 2 * M_PI;
    const int segs = int(std::ceil(std::abs(dth) / (M_PI / 2)));
    const double delta = dth / segs;
    const double t = 4.0 / 3.0 * std::tan(delta / 4);
    double th = th1;
    for (int i = 0; i < segs; ++i) {
        const double c1 = std::cos(th), s1 = std::sin(th), c2 = std::cos(th + delta), s2 = std::sin(th + delta);
        auto pt = [&](double ex, double ey) { return QPointF(cs * rx * ex - sn * ry * ey + cx, sn * rx * ex + cs * ry * ey + cy); };
        p.cubicTo(pt(c1 - t * s1, s1 + t * c1), pt(c2 + t * s2, s2 - t * c2), pt(c2, s2));
        th += delta;
    }
}

QPainterPath parsePath(const QString &d)
{
    QPainterPath p;
    static const QRegularExpression tok(QStringLiteral("[MmLlHhVvCcSsQqTtAaZz]|-?\\d*\\.?\\d+(?:e-?\\d+)?"));
    QStringList t;
    auto it = tok.globalMatch(d);
    while (it.hasNext())
        t << it.next().captured(0);
    int i = 0;
    QChar cmd;
    QPointF cur, start, lastCtrl;
    QChar lastCmd;
    auto isCmd = [&](int k) { return k < t.size() && t[k].size() == 1 && t[k][0].isLetter(); };
    auto n = [&]() { return i < t.size() ? t[i++].toDouble() : 0.0; };
    // Two numbers in order (the order of function arguments is not defined in C++).
    auto pt = [&]() { const double x = n(); const double y = n(); return QPointF(x, y); };
    // Arc flags may be written together ("a2 2 0 0 0 2-2" is fine; "011" is not used by Lucide).
    while (i < t.size()) {
        if (isCmd(i))
            cmd = t[i++][0];
        else if (cmd.isNull())
            break;
        const bool rel = cmd.isLower();
        const QChar C = cmd.toUpper();
        const QPointF base = rel ? cur : QPointF();
        if (C == 'Z') {
            p.closeSubpath();
            cur = start;
            lastCmd = C;
            continue;
        }
        if (C == 'M') {
            cur = base + pt();
            p.moveTo(cur);
            start = cur;
            cmd = rel ? 'l' : 'L'; // further pairs are lines
        } else if (C == 'L') {
            cur = base + pt();
            p.lineTo(cur);
        } else if (C == 'H') {
            cur.setX((rel ? cur.x() : 0) + n());
            p.lineTo(cur);
        } else if (C == 'V') {
            cur.setY((rel ? cur.y() : 0) + n());
            p.lineTo(cur);
        } else if (C == 'C') {
            const QPointF c1 = base + pt();
            const QPointF c2 = base + pt();
            const QPointF e = base + pt();
            p.cubicTo(c1, c2, e);
            lastCtrl = c2;
            cur = e;
        } else if (C == 'S') {
            const QPointF c1 = (lastCmd == 'C' || lastCmd == 'S') ? 2 * cur - lastCtrl : cur;
            const QPointF c2 = base + pt();
            const QPointF e = base + pt();
            p.cubicTo(c1, c2, e);
            lastCtrl = c2;
            cur = e;
        } else if (C == 'Q') {
            const QPointF c = base + pt();
            const QPointF e = base + pt();
            p.quadTo(c, e);
            lastCtrl = c;
            cur = e;
        } else if (C == 'T') {
            const QPointF c = (lastCmd == 'Q' || lastCmd == 'T') ? 2 * cur - lastCtrl : cur;
            const QPointF e = base + pt();
            p.quadTo(c, e);
            lastCtrl = c;
            cur = e;
        } else if (C == 'A') {
            const double rx = n();
            const double ry = n();
            const double rot = n();
            const bool large = n() != 0;
            const bool sweep = n() != 0;
            const QPointF e = base + pt();
            arcToBeziers(p, cur, rx, ry, rot, large, sweep, e);
            cur = e;
        } else {
            ++i;
        }
        lastCmd = C;
    }
    return p;
}

} // namespace

// ---------------------------------------------------------------- the tree
struct AnimIcon::Anim
{
    bool spring = false;
    motion::SpringState s;
    QJsonArray frames;
    QList<double> times;
    Ease ease;
    double dur = .3;
    double t = 0;
    double delay = 0;
    int repeat = 0; // -1 forever
    bool isNum = true;
};

struct AnimIcon::Node
{
    QString tag;
    QJsonObject a;   // attributes
    QJsonObject m;   // motion: transition, variants, initial
    std::map<QString, QJsonValue> val;
    std::map<QString, double> vel;
    std::map<QString, Anim> anims;
    std::vector<std::unique_ptr<Node>> kids;

    // Attributes; only these can be animated (kit ATTR). "x" and "y" of the motion are moves, not the
    // rect's own x and y.
    QString attr(const QString &k) const
    {
        static const QStringList animated{QStringLiteral("d"), QStringLiteral("x1"), QStringLiteral("x2"), QStringLiteral("y1"),
                                          QStringLiteral("y2"), QStringLiteral("fill")};
        auto it = animated.contains(k) ? val.find(k) : val.end();
        if (it != val.end())
            return it->second.isString() ? it->second.toString() : QString::number(it->second.toDouble());
        return a.value(k).isString() ? a.value(k).toString() : (a.contains(k) ? QString::number(a.value(k).toDouble()) : QString());
    }
    double attrNum(const QString &k) const { return attr(k).toDouble(); }

    QPainterPath shape() const
    {
        QPainterPath p;
        if (tag == QLatin1String("path")) {
            p = parsePath(attr(QStringLiteral("d")));
        } else if (tag == QLatin1String("line")) {
            p.moveTo(attrNum(QStringLiteral("x1")), attrNum(QStringLiteral("y1")));
            p.lineTo(attrNum(QStringLiteral("x2")), attrNum(QStringLiteral("y2")));
        } else if (tag == QLatin1String("circle")) {
            const double r = attrNum(QStringLiteral("r"));
            p.addEllipse(QPointF(attrNum(QStringLiteral("cx")), attrNum(QStringLiteral("cy"))), r, r);
        } else if (tag == QLatin1String("ellipse")) {
            p.addEllipse(QPointF(attrNum(QStringLiteral("cx")), attrNum(QStringLiteral("cy"))), attrNum(QStringLiteral("rx")), attrNum(QStringLiteral("ry")));
        } else if (tag == QLatin1String("rect")) {
            const QRectF r(attrNum(QStringLiteral("x")), attrNum(QStringLiteral("y")), attrNum(QStringLiteral("width")), attrNum(QStringLiteral("height")));
            double rx = attrNum(QStringLiteral("rx")), ry = a.contains(QStringLiteral("ry")) ? attrNum(QStringLiteral("ry")) : rx;
            if (!a.contains(QStringLiteral("rx")))
                rx = ry;
            if (rx > 0 || ry > 0)
                p.addRoundedRect(r, rx, ry);
            else
                p.addRect(r);
        } else if (tag == QLatin1String("polyline") || tag == QLatin1String("polygon")) {
            const QList<double> v = numsOf(attr(QStringLiteral("points")));
            for (int i = 0; i + 1 < v.size(); i += 2)
                i == 0 ? p.moveTo(v[i], v[i + 1]) : p.lineTo(v[i], v[i + 1]);
            if (tag == QLatin1String("polygon"))
                p.closeSubpath();
        }
        return p;
    }
    QRectF box() const
    {
        if (tag == QLatin1String("g") || tag == QLatin1String("svg")) {
            QRectF r;
            for (const auto &k : kids)
                r = r.united(k->box());
            return r;
        }
        return shape().boundingRect();
    }
    double v(const char *k, double fb) const
    {
        auto it = val.find(QLatin1String(k));
        return it == val.end() || it->second.isNull() ? fb : num(it->second);
    }
};

namespace {

using Node = AnimIcon::Node;
using Anim = AnimIcon::Anim;

const QStringList kTransforms{QStringLiteral("x"), QStringLiteral("y"), QStringLiteral("translateX"), QStringLiteral("translateY"),
                              QStringLiteral("rotate"), QStringLiteral("scale"), QStringLiteral("scaleX"), QStringLiteral("scaleY")};

std::unique_ptr<Node> build(const QJsonObject &d)
{
    auto n = std::make_unique<Node>();
    n->tag = d.value(QLatin1String("tag")).toString();
    n->a = d.value(QLatin1String("a")).toObject();
    n->m = d.value(QLatin1String("m")).toObject();
    const QJsonObject vars = n->m.value(QLatin1String("variants")).toObject();
    if (!vars.isEmpty()) {
        const QJsonValue initial = n->m.value(QLatin1String("initial"));
        const QJsonObject init = vars.value(initial.isString() ? initial.toString() : QStringLiteral("normal")).toObject();
        for (auto it = init.begin(); it != init.end(); ++it) {
            if (it.key() == QLatin1String("transition"))
                continue;
            n->val[it.key()] = it.value().isArray() ? it.value().toArray().last() : it.value();
        }
    }
    for (const QJsonValue &k : d.value(QLatin1String("k")).toArray())
        n->kids.push_back(build(k.toObject()));
    return n;
}

QJsonObject merged(QJsonObject a, const QJsonObject &b)
{
    for (auto it = b.begin(); it != b.end(); ++it)
        a.insert(it.key(), it.value());
    return a;
}

// iconAnim of the kit, line for line.
void animate(Node &node, const QString &state, double extraDelay = 0)
{
    const QJsonObject vars = node.m.value(QLatin1String("variants")).toObject();
    if (!vars.contains(state))
        return;
    const QJsonObject v = vars.value(state).toObject();
    const QJsonObject base = merged(node.m.value(QLatin1String("transition")).toObject(), v.value(QLatin1String("transition")).toObject());
    for (auto it = v.begin(); it != v.end(); ++it) {
        const QString k = it.key();
        if (k == QLatin1String("transition") || k == QLatin1String("originX") || k == QLatin1String("originY"))
            continue;
        const QJsonObject tr = base.value(k).isObject() ? merged(base, base.value(k).toObject()) : base;
        const QJsonValue target = it.value();
        const bool kf = target.isArray();
        auto cit = node.val.find(k);
        const QJsonValue cur = cit == node.val.end() ? QJsonValue() : cit->second;
        const double delay = num(tr.value(QLatin1String("delay"))) + extraDelay;
        const bool isNum = !(k == QLatin1String("d") || k == QLatin1String("fill"));
        const QString type = tr.value(QLatin1String("type")).toString();
        Anim a;
        a.delay = delay;
        a.isNum = isNum;
        if (!kf && isNum
            && (type == QLatin1String("spring")
                || (type.isEmpty() && !tr.contains(QLatin1String("duration")) && !tr.contains(QLatin1String("ease")) && kTransforms.contains(k)))) {
            double k1 = tr.contains(QLatin1String("stiffness")) ? num(tr.value(QLatin1String("stiffness"))) : 500;
            double c1 = tr.contains(QLatin1String("damping")) ? num(tr.value(QLatin1String("damping"))) : 25;
            const double mass = tr.contains(QLatin1String("mass")) ? num(tr.value(QLatin1String("mass"))) : 1;
            if (type == QLatin1String("spring") && tr.contains(QLatin1String("duration")) && !tr.contains(QLatin1String("stiffness"))) {
                k1 = std::pow(2 * M_PI / num(tr.value(QLatin1String("duration"))), 2);
                const double bounce = tr.contains(QLatin1String("bounce")) ? num(tr.value(QLatin1String("bounce"))) : .25;
                c1 = 2 * (1 - bounce) * std::sqrt(k1);
            }
            a.spring = true;
            a.s.x = cur.isUndefined() || cur.isNull() ? num(target) : num(cur);
            a.s.v = node.vel.count(k) ? node.vel[k] : 0;
            a.s.t = num(target);
            a.s.k = k1 / mass;
            a.s.c = c1 / mass;
        } else {
            QJsonArray frames;
            if (kf) {
                frames = target.toArray();
            } else {
                frames.append(cur.isUndefined() || cur.isNull() ? target : cur);
                frames.append(target);
            }
            if (frames[0].isNull() || frames[0].isUndefined())
                frames[0] = cur;
            a.dur = std::max(tr.contains(QLatin1String("duration")) ? num(tr.value(QLatin1String("duration"))) : (kf ? .8 : .3), .001);
            for (const QJsonValue &x : tr.value(QLatin1String("times")).toArray())
                a.times << num(x);
            a.ease = easeOf(tr.contains(QLatin1String("ease")) ? tr.value(QLatin1String("ease")) : QJsonValue(kf ? QStringLiteral("easeInOut") : QStringLiteral("easeOut")));
            a.repeat = int(num(tr.value(QLatin1String("repeat"))));
            a.frames = frames;
        }
        node.anims[k] = a;
    }
    if (base.contains(QLatin1String("staggerChildren")) || base.contains(QLatin1String("delayChildren"))) {
        int i = 0;
        for (auto &c : node.kids) {
            if (!c->m.isEmpty())
                animate(*c, state, num(base.value(QLatin1String("delayChildren"))) + i * num(base.value(QLatin1String("staggerChildren"))));
            ++i;
        }
    }
}

void animateAll(Node &n, const QString &state)
{
    if (!n.m.isEmpty())
        animate(n, state);
    for (auto &c : n.kids)
        animateAll(*c, state);
}

// iconStep of the kit.
void stepNode(Node &node, double dt, int level)
{
    for (auto it = node.anims.begin(); it != node.anims.end();) {
        Anim &a = it->second;
        const QString &k = it->first;
        if (a.delay > 0) {
            a.delay -= dt;
            ++it;
            continue;
        }
        if (a.spring) {
            motion::step(a.s, dt, level);
            node.val[k] = a.s.x;
            node.vel[k] = a.s.v;
            if (std::abs(a.s.x - a.s.t) < .001 && std::abs(a.s.v) < .01) {
                node.val[k] = a.s.t;
                node.vel[k] = 0;
                it = node.anims.erase(it);
                continue;
            }
            ++it;
            continue;
        }
        a.t += dt;
        double p = a.t / a.dur;
        if (p >= 1 && a.repeat != 0) {
            if (a.repeat > 0)
                --a.repeat;
            a.t = 0;
            p = 0;
        }
        p = std::clamp(p, 0.0, 1.0);
        const int n = int(a.frames.size()) - 1;
        if (n < 1) {
            node.val[k] = a.frames.isEmpty() ? QJsonValue() : a.frames[0];
            it = node.anims.erase(it);
            continue;
        }
        QList<double> times = a.times;
        if (times.size() != n + 1) {
            times.clear();
            for (int i = 0; i <= n; ++i)
                times << double(i) / n;
        }
        int i = 0;
        while (i < n - 1 && p > times[i + 1])
            ++i;
        const double lp = times[i + 1] == times[i] ? 1 : std::clamp((p - times[i]) / (times[i + 1] - times[i]), 0.0, 1.0);
        const double e = a.ease(lp);
        if (a.isNum)
            node.val[k] = num(a.frames[i]) + (num(a.frames[i + 1]) - num(a.frames[i])) * e;
        else
            node.val[k] = lerpStr(a.frames[i].toString(), a.frames[i + 1].toString(), e);
        if (p >= 1 && a.repeat == 0)
            it = node.anims.erase(it);
        else
            ++it;
    }
    for (auto &c : node.kids)
        stepNode(*c, dt, level);
}

QPointF originOf(const Node &n, const QRectF &box)
{
    const QJsonObject vars = n.m.value(QLatin1String("variants")).toObject();
    const QJsonValue initial = n.m.value(QLatin1String("initial"));
    const QJsonObject init = vars.value(initial.isString() ? initial.toString() : QStringLiteral("normal")).toObject();
    const QJsonObject normal = vars.value(QLatin1String("normal")).toObject();
    auto pick = [&](const char *k) { return init.contains(QLatin1String(k)) ? init.value(QLatin1String(k)) : normal.value(QLatin1String(k)); };
    auto axis = [](const QJsonValue &o, double from, double size) {
        if (o.isDouble())
            return from + o.toDouble() * size;
        if (o.isString()) {
            const QString s = o.toString();
            if (s.endsWith(QLatin1Char('%')))
                return from + s.chopped(1).toDouble() / 100 * size;
            if (s.endsWith(QLatin1String("px")))
                return from + s.chopped(2).toDouble();
            return from + s.toDouble();
        }
        return from + size / 2;
    };
    return QPointF(axis(pick("originX"), box.x(), box.width()), axis(pick("originY"), box.y(), box.height()));
}

void paintNode(QPainter *p, const Node &n, const QColor &color, double strokeW, bool filled)
{
    p->save();
    if (n.attr(QStringLiteral("stroke-width")).size())
        strokeW = n.attrNum(QStringLiteral("stroke-width"));
    if (!n.m.isEmpty()) {
        // CSS: translate(tx,ty) scale(sx,sy) rotate(r) about the fill-box origin.
        const double tx = n.v("x", 0) + n.v("translateX", 0), ty = n.v("y", 0) + n.v("translateY", 0);
        const double sc = n.v("scale", 1), sx = n.v("scaleX", 1) * sc, sy = n.v("scaleY", 1) * sc, r = n.v("rotate", 0);
        // The outer <svg> is a CSS box: it turns about its middle; inner elements about their fill-box.
        const QPointF o = n.tag == QLatin1String("svg") ? QPointF(12, 12) : originOf(n, n.box());
        QTransform t;
        t.translate(o.x(), o.y());
        t.translate(tx, ty);
        t.scale(sx, sy);
        t.rotate(r);
        t.translate(-o.x(), -o.y());
        p->setTransform(t, true);
        if (n.val.count(QStringLiteral("opacity")))
            p->setOpacity(p->opacity() * std::clamp(n.v("opacity", 1), 0.0, 1.0));
    }
    if (n.tag != QLatin1String("g") && n.tag != QLatin1String("svg")) {
        QPainterPath shape = n.shape();
        const QString fill = n.attr(QStringLiteral("fill"));
        const QString stroke = n.attr(QStringLiteral("stroke"));
        const bool doFill = filled || (!fill.isEmpty() && fill != QLatin1String("none") && fill != QLatin1String("transparent"));
        if (doFill)
            p->fillPath(shape, color);
        if (stroke != QLatin1String("none")) {
            QPen pen(color, strokeW, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
            bool draw = true;
            if (n.val.count(QStringLiteral("pathLength")) || n.val.count(QStringLiteral("pathOffset"))) {
                const double pl = std::clamp(n.v("pathLength", 1), 0.0, 1.0), po = n.v("pathOffset", 0);
                const double len = shape.length();
                if (pl <= .001) {
                    draw = false;
                } else if (pl < .999 || po != 0) {
                    // dasharray "pl 1" in units of the whole length, offset -po
                    pen.setDashPattern({std::max(1e-3, pl * len / strokeW), std::max(1e-3, len / strokeW)});
                    pen.setDashOffset(-po * len / strokeW);
                }
            }
            if (draw) {
                p->setPen(pen);
                p->setBrush(Qt::NoBrush);
                p->drawPath(shape);
            }
        }
    }
    for (const auto &c : n.kids)
        paintNode(p, *c, color, strokeW, filled);
    p->restore();
}

} // namespace

AnimIcon::AnimIcon(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    m_timer.setTimerType(Qt::PreciseTimer);
    m_timer.setInterval(16);
    connect(&m_timer, &QTimer::timeout, this, &AnimIcon::tick);
}

AnimIcon::~AnimIcon() = default;

bool AnimIcon::has(const QString &name)
{
    return library().contains(name);
}

void AnimIcon::setName(const QString &n)
{
    if (n == m_name)
        return;
    m_name = n;
    const QJsonObject d = library().value(n).toObject();
    m_root = d.isEmpty() ? nullptr : build(d);
    m_state = QStringLiteral("normal");
    emit nameChanged();
    update();
}

void AnimIcon::setColor(const QColor &c)
{
    if (c == m_color)
        return;
    m_color = c;
    emit colorChanged();
    update();
}

void AnimIcon::setFilled(bool f)
{
    if (f == m_filled)
        return;
    m_filled = f;
    emit filledChanged();
    update();
}

void AnimIcon::setActive(bool a)
{
    if (a == m_active)
        return;
    m_active = a;
    emit activeChanged();
    play(a ? QStringLiteral("animate") : QStringLiteral("normal"));
}

void AnimIcon::play(const QString &state)
{
    // As in the kit: nothing plays at levels 0 and 1.
    if (!m_root || state == m_state || MotionClock::instance()->level() < 2)
        return;
    m_state = state;
    animateAll(*m_root, state);
    m_clock.restart();
    if (!m_timer.isActive())
        m_timer.start();
}

bool AnimIcon::running(const Node &n) const
{
    if (!n.anims.empty())
        return true;
    for (const auto &c : n.kids)
        if (running(*c))
            return true;
    return false;
}

void AnimIcon::tick()
{
    if (!m_root) {
        m_timer.stop();
        return;
    }
    const double dt = std::min(m_clock.restart() / 1000.0, motion::kMaxFrame);
    const int level = MotionClock::instance()->level();
    for (int i = 0; i < motion::kSubsteps; ++i)
        stepNode(*m_root, dt / motion::kSubsteps, level);
    update();
    if (!running(*m_root))
        m_timer.stop();
}

void AnimIcon::paint(QPainter *p)
{
    if (!m_root)
        return;
    p->setRenderHint(QPainter::Antialiasing);
    const double k = std::min(width(), height()) / 24.0;
    p->translate((width() - 24 * k) / 2, (height() - 24 * k) / 2);
    p->scale(k, k);
    const double sw = m_root->a.contains(QStringLiteral("stroke-width")) ? num(m_root->a.value(QStringLiteral("stroke-width"))) : 2;
    paintNode(p, *m_root, m_color, sw, m_filled);
}


// ---------------------------------------------------------------- LineHeight
#include <QQuickTextDocument>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>

void LineHeight::setDocument(QQuickTextDocument *d)
{
    if (m_quickDoc == d)
        return;
    m_quickDoc = d;
    if (m_conn)
        disconnect(m_conn);
    m_doc = d ? d->textDocument() : nullptr;
    if (m_doc) {
        m_conn = connect(m_doc, &QTextDocument::contentsChange, this, [this](int pos, int, int added) {
            apply(pos, pos + added);
        }, Qt::QueuedConnection);   // not inside the signal: the edit has to finish first
        apply(0, m_doc->characterCount());
    }
    emit documentChanged();
}

void LineHeight::setPercent(qreal p)
{
    if (qFuzzyCompare(m_percent, p))
        return;
    m_percent = p;
    if (m_doc)
        apply(0, m_doc->characterCount());
    emit percentChanged();
}

void LineHeight::apply(int from, int to)
{
    if (m_busy || !m_doc)
        return;
    QTextBlock first = m_doc->findBlock(from);
    QTextBlock last = m_doc->findBlock(qMax(from, to));
    if (!first.isValid())
        return;
    if (!last.isValid())
        last = m_doc->lastBlock();
    // nothing to do when the edit stayed inside blocks that already have it
    bool need = false;
    for (QTextBlock b = first; b.isValid(); b = b.next()) {
        const QTextBlockFormat f = b.blockFormat();
        if (f.lineHeightType() != QTextBlockFormat::ProportionalHeight || !qFuzzyCompare(f.lineHeight(), m_percent)) {
            need = true;
            break;
        }
        if (b == last)
            break;
    }
    if (!need)
        return;
    m_busy = true;
    QTextCursor c(m_doc);
    c.setPosition(first.position());
    c.setPosition(last.position() + qMax(0, last.length() - 1), QTextCursor::KeepAnchor);
    QTextBlockFormat f;
    f.setLineHeight(m_percent, QTextBlockFormat::ProportionalHeight);
    c.joinPreviousEditBlock();
    c.mergeBlockFormat(f);
    c.endEditBlock();
    m_busy = false;
}