#include "MotionClock.h"
#include "Spring.h"
#include "platform/SystemInfo.h"

#include <algorithm>

class MotionClock::Ticker : public QAbstractAnimation
{
public:
    explicit Ticker(MotionClock *clock)
        : QAbstractAnimation(clock)
        , m_clock(clock)
    {
    }
    int duration() const override { return -1; }

protected:
    void updateCurrentTime(int ms) override { m_clock->tick(ms); }

private:
    MotionClock *m_clock;
};

MotionClock *MotionClock::instance()
{
    static MotionClock *clock = new MotionClock;
    return clock;
}

MotionClock::MotionClock(QObject *parent)
    : QObject(parent)
    , m_ticker(new Ticker(this))
    , m_reduce(SystemInfo::reduceMotion())
{
    connect(m_ticker, &QAbstractAnimation::stateChanged, this, &MotionClock::runningChanged);
}

bool MotionClock::running() const
{
    return m_ticker->state() == QAbstractAnimation::Running;
}

void MotionClock::setLevel(int level)
{
    level = std::clamp(level, 0, 3);
    // The system "reduce motion" always wins, also over a level picked by hand (D-002): springs
    // damp critically and the endless loops (pulses, shine, waves) stop, as with the canvas
    // @media (prefers-reduced-motion) and kit Motion.reduce.
    if (m_reduce)
        level = std::min(level, 1);
    if (m_level == level)
        return;
    m_level = level;
    emit levelChanged();
    wake();
}

void MotionClock::add(Spring *s)
{
    m_springs.insert(s);
}

void MotionClock::remove(Spring *s)
{
    m_springs.remove(s);
}

void MotionClock::wake()
{
    if (running())
        return;
    m_lastMs = 0;
    m_ticker->start();
}

void MotionClock::tick(int ms)
{
    const double dt = (ms - m_lastMs) / 1000.0;
    m_lastMs = ms;
    if (dt <= 0)
        return;
    bool any = false;
    // Copy: a spring may be destroyed by a binding that reacts to another spring's value.
    const auto springs = m_springs;
    for (Spring *s : springs) {
        if (m_springs.contains(s) && s->advance(dt, m_level))
            any = true;
    }
    if (!any)
        m_ticker->stop();
}
