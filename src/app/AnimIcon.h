#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QJsonObject>
#include <QPainterPath>
#include <QQuickPaintedItem>
#include <QTimer>
#include <QVariantMap>

#include <memory>
#include <vector>

// Lucide Animated icons, as played by the canvas motion kit (motion/kit.js "Lucide Animated icons",
// definitions in resources/motion/icons.json, converted from motion/icons.js):
// hovering the button around the icon plays the "animate" variants, leaving plays "normal".
// Kit defaults kept: a single number target on a transform is a 500/25 spring, keyframes are a
// 0.8 s tween, other single targets a 0.3 s tween; cubic-bezier easings; delays and repeats;
// pathLength and pathOffset draw the stroke partly; "d" and line ends morph number by number.
// Only at animation levels 2 and 3, as in the kit.
class AnimIcon : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QString name READ name WRITE setName NOTIFY nameChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool filled READ filled WRITE setFilled NOTIFY filledChanged)
    Q_PROPERTY(bool valid READ valid NOTIFY nameChanged)
public:
    explicit AnimIcon(QQuickItem *parent = nullptr);
    ~AnimIcon() override;

    QString name() const { return m_name; }
    void setName(const QString &n);
    QColor color() const { return m_color; }
    void setColor(const QColor &c);
    bool active() const { return m_active; }
    void setActive(bool a);
    bool filled() const { return m_filled; }
    void setFilled(bool f);
    bool valid() const { return m_root != nullptr; }

    // Is there an animated version of this icon?
    Q_INVOKABLE static bool has(const QString &name);

    void paint(QPainter *p) override;

    struct Anim;
    struct Node;

signals:
    void nameChanged();
    void colorChanged();
    void activeChanged();
    void filledChanged();

private:
    void play(const QString &state);
    void tick();
    bool running(const Node &n) const;

    QString m_name;
    QColor m_color = Qt::black;
    bool m_active = false;
    bool m_filled = false;
    QString m_state = QStringLiteral("normal");
    std::unique_ptr<Node> m_root;
    QTimer m_timer;
    QElapsedTimer m_clock;
};
