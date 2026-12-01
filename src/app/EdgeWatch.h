#pragma once

#include <QObject>
#include <QRect>
#include <QTimer>

#include <memory>

class QWindow;

// Tells when the cursor rests in the trigger zone at the screen edge (SPEC 7).
//   Windows   a low-level mouse hook on its own thread (no polling, nothing while the mouse is still)
//   X11       QCursor::pos() 20 times a second
//   Wayland   a 1 px layer-shell strip along the edge: programs cannot see the cursor outside their
//             own windows there, so the strip is that window
// The zone is in global screen coordinates (device independent pixels).
class EdgeWatch : public QObject
{
    Q_OBJECT
public:
    static std::unique_ptr<EdgeWatch> create(QObject *parent = nullptr);
    ~EdgeWatch() override = default;

    virtual bool available() const { return true; }
    // side: right, left, top, bottom, tr, tl, br, bl; zone: the strip or the corner square.
    virtual void setZone(const QString &side, const QRect &zone) = 0;
    virtual void setEnabled(bool on) = 0;

signals:
    void hotChanged(bool hot);

protected:
    using QObject::QObject;
};
