#pragma once

#include <QAbstractAnimation>
#include <QObject>
#include <QSet>

class Spring;

// Drives every Spring from Qt's animation timer (vsync in Qt Quick). It runs only while some
// spring is moving, so an idle window does no animation work at all (SPEC 10).
class MotionClock : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int level READ level WRITE setLevel NOTIFY levelChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)

public:
    static MotionClock *instance();

    int level() const { return m_level; }
    void setLevel(int level);
    bool running() const;

    void add(Spring *s);
    void remove(Spring *s);
    void wake();

signals:
    void levelChanged();
    void runningChanged();

private:
    class Ticker;
    explicit MotionClock(QObject *parent = nullptr);
    void tick(int ms);

    QSet<Spring *> m_springs;
    Ticker *m_ticker;
    int m_level = 3;
    int m_lastMs = 0;
    bool m_reduce = false;
};
