#include "Spring.h"
#include "MotionClock.h"

Spring::Spring(QObject *parent)
    : QObject(parent)
{
    MotionClock::instance()->add(this);
}

Spring::~Spring()
{
    MotionClock::instance()->remove(this);
}

void Spring::setTo(double t)
{
    if (m_hasTarget && m_s.t == t)
        return;
    m_s.t = t;
    emit toChanged();
    // The first target is where the value starts: nothing flies in from zero on load.
    if (!m_hasTarget) {
        m_hasTarget = true;
        jump(t);
        return;
    }
    setMoving(true);
    MotionClock::instance()->wake();
}

void Spring::setStiffness(double k)
{
    if (m_s.k == k)
        return;
    m_s.k = k;
    emit paramsChanged();
}

void Spring::setDamping(double c)
{
    if (m_s.c == c)
        return;
    m_s.c = c;
    emit paramsChanged();
}

void Spring::jump(double x)
{
    m_s.x = x;
    m_s.v = 0;
    emit valueChanged();
    if (motion::moving(m_s)) {
        setMoving(true);
        MotionClock::instance()->wake();
    }
}

void Spring::kick(double v)
{
    m_s.v += v;
    emit valueChanged();
    setMoving(true);
    MotionClock::instance()->wake();
}

bool Spring::advance(double seconds, int level)
{
    if (!m_moving)
        return false;
    const bool still = motion::frame(m_s, seconds, level);
    emit valueChanged();
    if (!still) {
        setMoving(false);
        emit settled();
    }
    return still;
}

void Spring::setMoving(bool m)
{
    if (m_moving == m)
        return;
    m_moving = m;
    emit movingChanged();
}
