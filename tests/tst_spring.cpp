#include "motion/SpringMath.h"

#include <QTest>

class TstSpring : public QObject
{
    Q_OBJECT
private slots:
    void settlesOnTarget()
    {
        motion::SpringState s{0, 0, 1, 320, 18};
        int frames = 0;
        while (motion::frame(s, 1.0 / 60, 3) && frames < 600)
            ++frames;
        QCOMPARE(s.x, 1.0);
        QVERIFY(frames > 10 && frames < 120);
    }
    void maximumOvershoots()
    {
        // The toggle spring (320/18) is underdamped: at level 3 the knob passes its target.
        motion::SpringState s{0, 0, 1, 320, 18};
        double peak = 0;
        while (motion::frame(s, 1.0 / 60, 3))
            peak = std::max(peak, s.x);
        QVERIFY(peak > 1.05);
    }
    void partialNeverOvershoots()
    {
        motion::SpringState s{0, 0, 1, 320, 18};
        double peak = 0;
        while (motion::frame(s, 1.0 / 60, 1))
            peak = std::max(peak, s.x);
        QVERIFY(peak <= 1.0 + 1e-9);
    }
    void offJumps()
    {
        motion::SpringState s{0, 5, 1, 320, 18};
        QVERIFY(!motion::frame(s, 1.0 / 60, 0));
        QCOMPARE(s.x, 1.0);
        QCOMPARE(s.v, 0.0);
    }
    void longFrameIsClamped()
    {
        // A 1 s stall must not explode the spring (dt is capped at 1/30 like the prototype).
        motion::SpringState s{0, 0, 1, 620, 40};
        motion::frame(s, 1.0, 3);
        QVERIFY(std::isfinite(s.x));
        QVERIFY(s.x < 1.5);
    }
};

QTEST_GUILESS_MAIN(TstSpring)
#include "tst_spring.moc"
