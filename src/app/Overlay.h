#pragma once

#include <QObject>
#include <QPoint>
#include <QSize>

class QWindow;

// Places small always-on-top windows (the recording indicator) in the top right corner and lets
// the user drag them. On Wayland a program cannot place its own windows, so there it uses
// LayerShellQt, loaded at run time when the system has it (KDE, Sway, Hyprland); on Windows and X11
// a plain frameless tool window.
class Overlay : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool layerShell READ layerShell CONSTANT)
    Q_PROPERTY(bool supported READ supported CONSTANT)
public:
    using QObject::QObject;

    bool layerShell() const;
    // Whether a floating indicator can work here at all (not on Wayland without layer-shell).
    bool supported() const;
    // Call once before the window is shown for the first time. offset is from the top right corner.
    Q_INVOKABLE void setup(QObject *window, int right, int top);
    // Moves by a drag delta in pixels and returns the new offset from the top right corner.
    Q_INVOKABLE QPoint dragBy(QObject *window, int dx, int dy);
    // Wayland layer-shell drag: the surface covers the whole screen while the pill is dragged inside
    // it (smooth, no compositor round trip per move), then shrinks back at the new place.
    Q_INVOKABLE QPoint beginDrag(QObject *window);
    Q_INVOKABLE void endDrag(QObject *window, QPoint offset);
    Q_INVOKABLE QSize screenSize(QObject *window) const;
    // After the system moved the window (Windows, X11), remember where it is now.
    Q_INVOKABLE void remember(QObject *window);

private:
    QPoint m_offset{16, 16};
    QSize m_small;
};
