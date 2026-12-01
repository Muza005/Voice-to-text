#pragma once

#include <QMap>
#include <QObject>
#include <QString>

// System-wide hotkeys (SPEC 2, 5). Actions are "hold", "toggle" and "show"; keys are portable text
// as stored in the settings: "F9", "Ctrl+Shift+Space", "Mouse4", "Mouse5", "MouseMiddle".
//
//   Windows                   low-level keyboard and mouse hook (press and release, mouse buttons)
//   KDE Plasma                KGlobalAccel over D-Bus (press and release)
//   other Linux desktops      XDG portal GlobalShortcuts (press and release; the desktop asks once)
class Hotkeys : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString backend READ backend CONSTANT)
    Q_PROPERTY(bool available READ available NOTIFY availabilityChanged)
    Q_PROPERTY(bool mouseButtons READ mouseButtons CONSTANT)
    Q_PROPERTY(QString problem READ problem NOTIFY availabilityChanged)

public:
    using Bindings = QMap<QString, QString>; // action -> key

    static Hotkeys *create(QObject *parent);

    virtual QString backend() const = 0;
    virtual bool available() const { return m_available; }
    virtual bool mouseButtons() const { return false; }
    QString problem() const { return m_problem; }

    // Replaces all bindings; empty keys are skipped.
    virtual void bind(const Bindings &b) = 0;
    // While the settings capture a new key, global handling pauses so the key reaches the window.
    Q_INVOKABLE virtual void setPaused(bool paused) { m_paused = paused; }
    // For the settings: text for a pressed key, and whether two keys are the same binding.
    Q_INVOKABLE QString keyText(int qtKey, int modifiers) const;
    Q_INVOKABLE bool sameKey(const QString &a, const QString &b) const;

signals:
    void pressed(const QString &action);
    void released(const QString &action);
    void availabilityChanged();

protected:
    using QObject::QObject;
    void setAvailable(bool ok, const QString &problem = {});
    bool m_paused = false;

private:
    bool m_available = false;
    QString m_problem;
};

// Pure conversions, shared by the backends and tested on every system.
namespace hotkey {
struct Parsed {
    bool valid = false;
    bool ctrl = false, shift = false, alt = false, meta = false;
    int qtKey = 0;          // Qt::Key for keyboard keys
    int mouse = 0;          // 4, 5 or 3 (middle) for mouse buttons
};
Parsed parse(const QString &text);
// "Ctrl+Shift+F9" style text from a Qt key event, or empty when the key cannot be a hotkey.
QString fromKeyEvent(int qtKey, int qtModifiers);
// XDG shortcut trigger: "CTRL+SHIFT+F9", "LOGO+space".
QString toPortalTrigger(const QString &text);
// Two keys are the same binding regardless of spelling ("ctrl+f9" == "Ctrl+F9").
bool same(const QString &a, const QString &b);
} // namespace hotkey
