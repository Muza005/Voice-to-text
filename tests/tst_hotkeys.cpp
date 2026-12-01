#include "platform/Hotkeys.h"

#include <QTest>

class TstHotkeys : public QObject
{
    Q_OBJECT
private slots:
    void parse()
    {
        auto p = hotkey::parse("F9");
        QVERIFY(p.valid);
        QCOMPARE(p.qtKey, int(Qt::Key_F9));
        QVERIFY(!p.ctrl && !p.shift && !p.alt && !p.meta);

        p = hotkey::parse("Ctrl+Alt+Space");
        QVERIFY(p.valid && p.ctrl && p.alt && !p.shift);
        QCOMPARE(p.qtKey, int(Qt::Key_Space));

        p = hotkey::parse("Mouse4");
        QVERIFY(p.valid);
        QCOMPARE(p.mouse, 4);
        QCOMPARE(hotkey::parse("Shift+MouseMiddle").mouse, 3);

        QVERIFY(!hotkey::parse("").valid);
        QVERIFY(!hotkey::parse("Ctrl+").valid);
        QVERIFY(!hotkey::parse("Hyper+F9").valid);
        QVERIFY(!hotkey::parse("NotAKey").valid);
    }

    void fromKeyEvent()
    {
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_F8, Qt::NoModifier), QString("F8"));
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_Space, Qt::ControlModifier | Qt::AltModifier), QString("Ctrl+Alt+Space"));
        // A lone modifier or a plain letter cannot be a global hotkey.
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_Control, Qt::ControlModifier), QString());
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_A, Qt::NoModifier), QString());
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_A, Qt::ShiftModifier), QString());
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_A, Qt::ControlModifier | Qt::ShiftModifier), QString("Ctrl+Shift+A"));
        // Keypad flag is dropped: the same key on the keypad is the same hotkey.
        QCOMPARE(hotkey::fromKeyEvent(Qt::Key_F2, Qt::KeypadModifier), QString("F2"));
        // Round trip.
        QVERIFY(hotkey::same(hotkey::fromKeyEvent(Qt::Key_F12, Qt::MetaModifier), "Meta+F12"));
    }

    void portalTrigger()
    {
        QCOMPARE(hotkey::toPortalTrigger("F9"), QString("F9"));
        QCOMPARE(hotkey::toPortalTrigger("Ctrl+Alt+Space"), QString("CTRL+ALT+space"));
        QCOMPARE(hotkey::toPortalTrigger("Meta+Shift+A"), QString("SHIFT+LOGO+a"));
        QCOMPARE(hotkey::toPortalTrigger("Mouse4"), QString());
    }

    void same()
    {
        QVERIFY(hotkey::same("ctrl+f9", "Ctrl+F9"));
        QVERIFY(hotkey::same("Alt+Ctrl+X", "Ctrl+Alt+X"));
        QVERIFY(!hotkey::same("F9", "F8"));
        QVERIFY(!hotkey::same("F9", "Ctrl+F9"));
        QVERIFY(!hotkey::same("", ""));
    }
};

QTEST_GUILESS_MAIN(TstHotkeys)
#include "tst_hotkeys.moc"
