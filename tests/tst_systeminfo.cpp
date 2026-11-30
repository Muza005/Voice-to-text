#include "platform/SystemInfo.h"

#include <QTest>

class TstSystemInfo : public QObject
{
    Q_OBJECT
private slots:
    void levels()
    {
        using SystemInfo::recommendedAnimationLevel;
        QCOMPARE(recommendedAnimationLevel(8, 16, false, false), 3);   // ordinary laptop
        QCOMPARE(recommendedAnimationLevel(8, 8, false, false), 3);    // office laptop, integrated GPU
        QCOMPARE(recommendedAnimationLevel(4, 4, false, false), 2);    // weak
        QCOMPARE(recommendedAnimationLevel(2, 8, false, false), 2);    // two threads
        QCOMPARE(recommendedAnimationLevel(16, 32, true, false), 2);   // no GPU driver
        QCOMPARE(recommendedAnimationLevel(16, 32, false, true), 1);   // system asks for less motion
    }
};

QTEST_GUILESS_MAIN(TstSystemInfo)
#include "tst_systeminfo.moc"
