#pragma once

#include <QObject>
#include <QPointer>
#include <QRect>
#include <QElapsedTimer>
#include <QTimer>

#include <memory>

class AppSettings;
class EdgeWatch;
class QQmlApplicationEngine;
class QQuickWindow;
class QRasterWindow;
class QScreen;
class QWindow;

// The panel's own look (SPEC 7): theme and accent may differ from the main window.
// It is the context property "look" of the panel's QML engine, read by Theme.qml.
class PanelLook : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString theme READ theme NOTIFY changed)
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
public:
    explicit PanelLook(AppSettings *s, QObject *parent = nullptr);
    QString theme() const;
    QString accent() const;
signals:
    void changed();
private:
    AppSettings *m_s;
};

// Shows the panel when the cursor rests at the chosen screen edge, hides it when the cursor leaves
// (SPEC 7). Edge = the outer side of the whole desktop: the right edge is the right monitor's.
class EdgeController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(QString problem READ problem CONSTANT)
    Q_PROPERTY(bool shown READ shown NOTIFY shownChanged)
    Q_PROPERTY(QString slide READ slide NOTIFY layoutChanged)   // right, left, top, bottom: where it comes from
    Q_PROPERTY(bool tall READ tall NOTIFY layoutChanged)
    // D-070: the cursor rests at the edge and the panel is about to come (the edgeDelay wait).
    Q_PROPERTY(bool arming READ arming NOTIFY armingChanged)
    // 0 -> 1 over that wait, linear; 0 when not arming.
    Q_PROPERTY(qreal armProgress READ armProgress NOTIFY armProgressChanged)
public:
    EdgeController(AppSettings *settings, QQmlApplicationEngine *mainEngine, QObject *parent = nullptr);
    ~EdgeController() override;

    bool available() const;
    QString problem() const;
    bool shown() const { return m_shown; }
    QString slide() const;
    bool tall() const { return slide() == QLatin1String("right") || slide() == QLatin1String("left"); }
    bool arming() const { return m_arming; }
    qreal armProgress() const { return m_armProgress; }

    Q_INVOKABLE void show();
    Q_INVOKABLE void hide();
    // Called by the panel when its slide-out animation is over.
    Q_INVOKABLE void hidden();
    // History, Settings or the editor in the main window; the panel keeps working.
    Q_INVOKABLE void openMain(const QString &page, const QString &section = {});
    // The grey panel of the real size while the size slider moves.
    Q_INVOKABLE void setPreview(bool on);

signals:
    void shownChanged();
    void layoutChanged();
    void armingChanged();
    void armProgressChanged();

private:
    void apply();
    void onHot(bool hot);
    void ensurePanel();
    void placeWindow(QWindow *w, bool keyboard);
    QRect panelRect() const;   // in global coordinates, for Windows and X11
    QScreen *edgeScreen() const;
    void setArming(bool on);
    void armTick();
    QRect stripRect() const;

    AppSettings *m_settings;
    QQmlApplicationEngine *m_main;
    std::unique_ptr<EdgeWatch> m_watch;
    std::unique_ptr<QQmlApplicationEngine> m_engine;
    QPointer<QQuickWindow> m_panel;
    std::unique_ptr<QRasterWindow> m_preview;
    std::unique_ptr<QRasterWindow> m_strip; // the arming strip along the edge
    QTimer m_armTimer;                      // ~60 fps while the strip grows or fades
    QElapsedTimer m_armClock;
    bool m_arming = false;
    qreal m_armProgress = 0;
    qreal m_stripFade = 0;                  // 1 shown .. 0 gone; fades in .15 s after arming ends
    PanelLook m_look;
    QTimer m_delay;
    QTimer m_hideTimer;
    bool m_shown = false;
};
