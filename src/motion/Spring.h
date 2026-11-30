#pragma once

#include "SpringMath.h"

#include <QObject>

// A value that follows its target on a spring. QML: Spring { id: s; to: open ? 1 : 0; stiffness: 320; damping: 18 }
// then bind to s.value. Stiffness and damping are the k and c numbers from design/motion.
class Spring : public QObject
{
    Q_OBJECT
    Q_PROPERTY(double to READ to WRITE setTo NOTIFY toChanged)
    Q_PROPERTY(double value READ value WRITE jump NOTIFY valueChanged)
    Q_PROPERTY(double velocity READ velocity WRITE kick NOTIFY valueChanged)
    Q_PROPERTY(double stiffness READ stiffness WRITE setStiffness NOTIFY paramsChanged)
    Q_PROPERTY(double damping READ damping WRITE setDamping NOTIFY paramsChanged)
    Q_PROPERTY(bool moving READ isMoving NOTIFY movingChanged)

public:
    explicit Spring(QObject *parent = nullptr);
    ~Spring() override;

    double to() const { return m_s.t; }
    double value() const { return m_s.x; }
    double velocity() const { return m_s.v; }
    double stiffness() const { return m_s.k; }
    double damping() const { return m_s.c; }
    bool isMoving() const { return m_moving; }

    void setTo(double t);
    void setStiffness(double k);
    void setDamping(double c);
    // Puts the value somewhere without animating (first layout, level "off").
    Q_INVOKABLE void jump(double x);
    // Adds velocity, for flings and the toggle's squash.
    Q_INVOKABLE void kick(double v);

    // Called by MotionClock. Returns true while still moving.
    bool advance(double seconds, int level);

signals:
    void toChanged();
    void valueChanged();
    void paramsChanged();
    void movingChanged();
    void settled();

private:
    void setMoving(bool m);

    motion::SpringState m_s;
    bool m_moving = false;
    bool m_hasTarget = false;
};
