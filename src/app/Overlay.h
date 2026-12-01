#pragma once

#include <QObject>
#include <QPoint>

class QWindow;

// Places small always-on-top windows (the recording indicator) in the top right corner and lets
// the user drag them. On Wayland a program cannot place its own windows, so there it uses
// LayerShellQt when the build has it (KDE, Sway, Hyprland); elsewhere a plain frameless tool window.
class Overlay : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool layerShell READ layerShell CONSTANT)
public:
    using QObject::QObject;

    bool layerShell() const;
    // Call once before the window is shown for the first time. offset is from the top right corner.
    Q_INVOKABLE void setup(QObject *window, int right, int top);
    // Moves by a drag delta in pixels and returns the new offset from the top right corner.
    Q_INVOKABLE QPoint dragBy(QObject *window, int dx, int dy);

private:
    QPoint m_offset{16, 16};
};
