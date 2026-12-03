#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QQuickItem>
#include <QTimer>
#include <QVector>

// Thinking Sphere of the canvas (motion/sphere.js, from DesignBookmark thinking-sphere.html):
// 1600 dots on a Fibonacci sphere with a moving surface, depth of field, a push away from the
// pointer, drag to spin, and the flight of every dot into a word ("Ready.") and back. Phases:
// "idle", "thinking" (the same motion, the colour comes from outside), "burst" (the dots scatter
// and fade before the result shows). Levels: 0 one still frame, 1 15 fps, 2 30 fps, 3 every frame;
// fewer dots on the lighter levels. Drawn with soft round sprites (one per softness step) so it
// is drawn by the GPU: every dot is a small fan of triangles whose alpha falls off at the rim like
// the canvas shader, all in one geometry node, so the CPU only moves the dots (a painted image of
// 1600 sprites cost half a core at 60 fps).
class SphereItem : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(QString phase READ phase WRITE setPhase NOTIFY phaseChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)
    Q_PROPERTY(QString text MEMBER m_text NOTIFY textChanged)       // what the dots spell
    Q_PROPERTY(int fontSize MEMBER m_fs NOTIFY textChanged)          // 0: from the width
    Q_PROPERTY(bool interactive MEMBER m_interactive NOTIFY changed)
    Q_PROPERTY(double progress READ progress NOTIFY changed)          // how far into the word
    // The pointer, fed from a HoverHandler: the sphere takes no hover events itself, so the windows
    // and panels around it keep knowing the pointer is over them.
    Q_PROPERTY(bool pointerIn MEMBER hoverOn NOTIFY changed)
    Q_PROPERTY(QPointF pointer READ pointer WRITE setPointer NOTIFY changed)
public:
    explicit SphereItem(QQuickItem *parent = nullptr);

    QString phase() const { return m_phase; }
    void setPhase(const QString &p);
    QColor color() const { return m_color; }
    void setColor(const QColor &c);
    double progress() const;
    QPointF pointer() const { return QPointF(mx, my); }
    void setPointer(const QPointF &p) { mx = p.x(); my = p.y(); }

    // Driven from outside (the launch screen): centre and radius on springs.
    Q_INVOKABLE void control(bool on);
    Q_INVOKABLE void setMode(int m);
    Q_INVOKABLE void moveTo(double x, double y, double r, double k = 0, double c = 0);
    Q_INVOKABLE void jump(double x, double y, double r);
    Q_INVOKABLE QVariantMap snapshot() const;
    Q_INVOKABLE void adopt(const QVariantMap &o);
    Q_INVOKABLE double restRadius() const;


signals:
    void phaseChanged();
    void colorChanged();
    void textChanged();
    void changed();
    void tapped();

protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override;
    void mousePressEvent(QMouseEvent *e) override;
    void mouseMoveEvent(QMouseEvent *e) override;
    void mouseReleaseEvent(QMouseEvent *e) override;

private:
    struct S { double x = 0, v = 0, t = 0, k = 0, c = 0, on = 0; };
    static void st(S &s, double dt) { s.v += (-s.k * (s.x - s.t) - s.c * s.v) * dt; s.x += s.v * dt; }
    void tick();
    void syncTimer();
    void step(double dt);
    void targets();
    void modeTo(int m);

    static constexpr int N = 1600;
    QVector<float> bx, by, bz, s, v, dl, tx, ty, jx, jy, sw, bd, nS;
    // per frame, for drawing
    struct Dot { float x, y, size, a, soft; };
    QVector<Dot> m_dots;

    QString m_phase = QStringLiteral("idle");
    QColor m_color = Qt::white;
    double m_col[3] = {1, 1, 1};
    QString m_text = QStringLiteral("Ready.");
    int m_fs = 0;
    bool m_interactive = true;

    double t = 0, modeAt = -10, yaw = 0, yawV = .38, userAt = -100, aStart = 0, burst = 0;
    int mode = 0;
    bool wasAuto = false, hoverOn = false, ctl = false, ctlHasC = false;
    double ctlC[3] = {0, 0, 0};
    double mx = 0, my = 0, minx = 0, maxx = 1;
    S speed{1, 0, 1, 60, 14}, amp{1, 0, 1, 60, 14};
    S CX{0, 0, 0, 170, 26}, CY{0, 0, 0, 170, 26}, RR{0, 0, 0, 170, 26};
    S pitch{.32, 0, .32, 90, 14}, hx{0, 0, 0, 120, 16}, hy{0, 0, 0, 120, 16}, hov{0, 0, 0, 200, 26};
    struct Drag { double x0, y0, x, y, ms; bool moved; double vx; };
    bool dragging = false;
    Drag drag{};

    QTimer m_timer;
    QElapsedTimer m_clock;
    qint64 m_last = 0;
    bool m_drawnStill = false;
    bool m_targetsDirty = true;
};
