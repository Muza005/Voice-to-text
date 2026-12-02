#include "AppController.h"

#include "app/IconProvider.h"

#include "audio/MicCapture.h"
#include "core/AppSettings.h"
#include "motion/MotionClock.h"
#include "platform/Autostart.h"
#include "platform/SystemInfo.h"

#include <QApplication>
#include <QClipboard>
#include <QIcon>
#include <QLocale>
#include <QMenu>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QSystemTrayIcon>
#include <rhi/qrhi.h>

AppController::AppController(AppSettings *settings, QQmlApplicationEngine *engine, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_engine(engine)
{
    applyLanguage();
    connect(m_settings, &AppSettings::languageChanged, this, &AppController::applyLanguage);
    connect(m_settings, &AppSettings::animationLevelChanged, this, &AppController::applyAnimationLevel);
    // B-010: the window, taskbar and tray icon follow the accent.
    connect(m_settings, &AppSettings::accentChanged, this, &AppController::applyAppIcon);
    applyAppIcon();
    connect(m_settings, &AppSettings::autostartChanged, this, [this] { Autostart::setEnabled(m_settings->autostart()); });
    // The file on disk wins: the user may have removed the autostart entry by hand.
    if (m_settings->autostart() != Autostart::isEnabled())
        m_settings->setAutostart(Autostart::isEnabled());
    m_recommended = SystemInfo::recommendedAnimationLevel(false);
    applyAnimationLevel();
}

QString AppController::version() const
{
    return QCoreApplication::applicationVersion();
}

int AppController::cpuThreads() const
{
    return SystemInfo::cpuThreads();
}

double AppController::memoryGiB() const
{
    return SystemInfo::memoryGiB();
}

bool AppController::trayAvailable() const
{
    return QSystemTrayIcon::isSystemTrayAvailable();
}

void AppController::applyLanguage()
{
    QString lang = m_settings->language();
    if (lang == QLatin1String("system"))
        lang = QLocale::system().language() == QLocale::Russian || QLocale::system().language() == QLocale::Uzbek ? QStringLiteral("ru") : QStringLiteral("en");
    QCoreApplication::removeTranslator(&m_translator);
    if (lang == QLatin1String("ru") && m_translator.load(QStringLiteral(":/i18n/voicetotext_ru.qm")))
        QCoreApplication::installTranslator(&m_translator);
    if (m_engine)
        m_engine->retranslate();
}

void AppController::applyAnimationLevel()
{
    const int chosen = m_settings->animationLevel();
    const int level = chosen < 0 ? m_recommended : chosen;
    if (level != m_level) {
        m_level = level;
        emit animationLevelChanged();
    }
    // A hidden window does no animation work: springs jump straight to their targets.
    const bool visible = m_window && m_window->isVisible() && m_window->visibility() != QWindow::Minimized;
    MotionClock::instance()->setLevel(visible || m_overlayVisible || m_panelVisible ? m_level : 0);
}

void AppController::setOverlayVisible(bool v)
{
    if (m_overlayVisible == v)
        return;
    m_overlayVisible = v;
    applyAnimationLevel();
}

void AppController::attachWindow(QQuickWindow *window, bool startHidden)
{
    m_window = window;
    connect(window, &QWindow::visibilityChanged, this, &AppController::applyAnimationLevel);
    // Drawn without a GPU (llvmpipe, WARP, software backend): pick the lighter level.
    connect(window, &QQuickWindow::sceneGraphInitialized, this, [this, window] {
        bool software = window->rendererInterface()->graphicsApi() == QSGRendererInterface::Software;
        if (QRhi *rhi = window->rhi()) {
            software = software || rhi->driverInfo().deviceType == QRhiDriverInfo::CpuDevice;
            const QString gpu = QString::fromUtf8(rhi->driverInfo().deviceName).trimmed();
            if (gpu != m_gpuName) {
                m_gpuName = gpu;
                emit gpuNameChanged();
            }
        }
        const int rec = SystemInfo::recommendedAnimationLevel(software);
        if (rec != m_recommended) {
            m_recommended = rec;
            applyAnimationLevel();
            emit animationLevelChanged();
        }
    }, Qt::QueuedConnection);
    setupTray();
    if (startHidden && trayAvailable())
        window->hide();
    else
        showWindow();
    applyAnimationLevel();
}

void AppController::applyAppIcon()
{
    const QIcon icon = AppIconProvider::icon(m_settings->accent());
    QApplication::setWindowIcon(icon);
    if (m_window)
        m_window->setIcon(icon);
    if (m_tray)
        m_tray->setIcon(AppIconProvider::icon(m_settings->accent(), m_trayRecording));
}

void AppController::setupTray()
{
    if (!QSystemTrayIcon::isSystemTrayAvailable() || m_tray)
        return;
    m_tray = new QSystemTrayIcon(AppIconProvider::icon(m_settings->accent(), m_trayRecording), this);
    m_tray->setToolTip(QStringLiteral("Voice to text"));
    auto *menu = new QMenu;
    connect(this, &QObject::destroyed, menu, &QObject::deleteLater);
    auto *show = menu->addAction(tr("Show window"));
    menu->addSeparator();
    auto *quit = menu->addAction(tr("Quit"));
    connect(show, &QAction::triggered, this, &AppController::showWindow);
    connect(quit, &QAction::triggered, this, &AppController::quit);
    connect(m_settings, &AppSettings::languageChanged, menu, [show, quit] {
        show->setText(tr("Show window"));
        quit->setText(tr("Quit"));
    });
    m_tray->setContextMenu(menu);
    connect(m_tray, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason r) {
        if (r != QSystemTrayIcon::Trigger)
            return;
        if (m_window && m_window->isVisible() && m_window->isActive())
            hideToTray();
        else
            showWindow();
    });
    m_tray->show();
}

void AppController::showWindow()
{
    if (!m_window)
        return;
    if (m_window->visibility() == QWindow::Minimized)
        m_window->showNormal();
    else
        m_window->show();
    m_window->raise();
    m_window->requestActivate();
}

void AppController::hideToTray()
{
    if (!m_window)
        return;
    if (!trayAvailable()) {
        m_window->showMinimized();
        return;
    }
    m_window->hide();
    if (!m_trayHintShown && m_tray) {
        m_trayHintShown = true;
        m_tray->showMessage(QStringLiteral("Voice to text"), tr("The program keeps working in the tray."), AppIconProvider::icon(m_settings->accent()), 4000);
    }
}

void AppController::quit()
{
    m_settings->sync();
    QApplication::quit();
}

void AppController::copy(const QString &text)
{
    if (!text.isEmpty())
        QGuiApplication::clipboard()->setText(text);
}

QVariantList AppController::microphones() const
{
    return MicCapture::devices();
}

void AppController::setTrayRecording(bool on)
{
    m_trayRecording = on;
    if (!m_tray)
        return;
    m_tray->setIcon(AppIconProvider::icon(m_settings->accent(), on));
    m_tray->setToolTip(on ? tr("Voice to text: recording") : QStringLiteral("Voice to text"));
}

void AppController::setPanelVisible(bool v)
{
    if (m_panelVisible == v)
        return;
    m_panelVisible = v;
    applyAnimationLevel();
}
