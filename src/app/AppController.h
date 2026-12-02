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
    // D-065: the hardware behind "chosen automatically": logical processors, memory in GiB (0 when
    // unknown) and the graphics adapter name ("" until the window is first drawn, or when unknown).
    Q_PROPERTY(int cpuThreads READ cpuThreads CONSTANT)
    Q_PROPERTY(double memoryGiB READ memoryGiB CONSTANT)
    Q_PROPERTY(QString gpuName READ gpuName NOTIFY gpuNameChanged)
    // "Your text", shared by the main window and the edge panel: typed or dictated in one, seen in both.
    Q_PROPERTY(QString draft READ draft WRITE setDraft NOTIFY draftChanged)

public:
    AppController(AppSettings *settings, QQmlApplicationEngine *engine, QObject *parent = nullptr);

    QString version() const;
    int animationLevel() const { return m_level; }
    int recommendedAnimationLevel() const { return m_recommended; }
    bool trayAvailable() const;
    int cpuThreads() const;
    double memoryGiB() const;
    QString gpuName() const { return m_gpuName; }

    void attachWindow(QQuickWindow *window, bool startHidden);

    Q_INVOKABLE void showWindow();
    Q_INVOKABLE void hideToTray();
    Q_INVOKABLE void quit();
    Q_INVOKABLE void copy(const QString &text);
    QString draft() const { return m_draft; }
    void setDraft(const QString &t) { if (t != m_draft) { m_draft = t; emit draftChanged(); } }
    Q_INVOKABLE QVariantList microphones() const;
    // The recording indicator keeps animations running while the main window is hidden.
    Q_INVOKABLE void setOverlayVisible(bool v);
    // Red dot on the tray icon while recording: the indicator where there is none.
    Q_INVOKABLE void setTrayRecording(bool on);
    // The edge panel is on screen: animations keep running with the main window hidden.
    Q_INVOKABLE void setPanelVisible(bool v);

signals:
    void draftChanged();
    void animationLevelChanged();
    void gpuNameChanged();

private:
    void applyLanguage();
    void applyAnimationLevel();
    void setupTray();
    void applyAppIcon();

    AppSettings *m_settings;
    QQmlApplicationEngine *m_engine;
    QPointer<QQuickWindow> m_window;
    QSystemTrayIcon *m_tray = nullptr;
    QTranslator m_translator;
    int m_recommended = 3;
    int m_level = 3;
    bool m_trayHintShown = false;
    bool m_trayRecording = false;
    bool m_overlayVisible = false;
    bool m_panelVisible = false;
    QString m_draft;
    QString m_gpuName;
};
