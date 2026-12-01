#pragma once

#include <QObject>
#include <QPointer>
#include <QTranslator>
#include <QVariant>

class AppSettings;
class QQmlApplicationEngine;
class QQuickWindow;
class QSystemTrayIcon;

// Glue between the window, the tray and the settings: close to tray, start hidden, language,
// autostart and the animation level actually in use.
class AppController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(int animationLevel READ animationLevel NOTIFY animationLevelChanged)
    Q_PROPERTY(int recommendedAnimationLevel READ recommendedAnimationLevel NOTIFY animationLevelChanged)
    Q_PROPERTY(bool trayAvailable READ trayAvailable CONSTANT)

public:
    AppController(AppSettings *settings, QQmlApplicationEngine *engine, QObject *parent = nullptr);

    QString version() const;
    int animationLevel() const { return m_level; }
    int recommendedAnimationLevel() const { return m_recommended; }
    bool trayAvailable() const;

    void attachWindow(QQuickWindow *window, bool startHidden);

    Q_INVOKABLE void showWindow();
    Q_INVOKABLE void hideToTray();
    Q_INVOKABLE void quit();
    Q_INVOKABLE void copy(const QString &text);
    Q_INVOKABLE QVariantList microphones() const;
    // The recording indicator keeps animations running while the main window is hidden.
    Q_INVOKABLE void setOverlayVisible(bool v);
    // Red dot on the tray icon while recording: the indicator where there is none.
    Q_INVOKABLE void setTrayRecording(bool on);
    // The edge panel is on screen: animations keep running with the main window hidden.
    Q_INVOKABLE void setPanelVisible(bool v);

signals:
    void animationLevelChanged();

private:
    void applyLanguage();
    void applyAnimationLevel();
    void setupTray();

    AppSettings *m_settings;
    QQmlApplicationEngine *m_engine;
    QPointer<QQuickWindow> m_window;
    QSystemTrayIcon *m_tray = nullptr;
    QTranslator m_translator;
    int m_recommended = 3;
    int m_level = 3;
    bool m_trayHintShown = false;
    bool m_overlayVisible = false;
    bool m_panelVisible = false;
};
