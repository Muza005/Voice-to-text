#include "app/AppController.h"
#include "app/IconProvider.h"
#include "app/SingleInstance.h"
#include "core/AppSettings.h"
#include "infra/Database.h"
#include "infra/KeyChecker.h"
#include "infra/SecretStore.h"
#include "motion/MotionClock.h"
#include "motion/Spring.h"

#include <QApplication>
#include <QCommandLineParser>
#include <QFontDatabase>
#include <QIcon>
#include <QMessageBox>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    QApplication::setOrganizationName(QStringLiteral("VoiceToText"));
    QApplication::setApplicationName(QStringLiteral("VoiceToText"));
    QApplication::setApplicationDisplayName(QStringLiteral("Voice to text"));
    QApplication::setApplicationVersion(QStringLiteral(VT_VERSION));
    QApplication::setDesktopFileName(QStringLiteral("voicetotext"));
    QApplication::setWindowIcon(QIcon(QStringLiteral(":/icons/app.svg")));
    QApplication::setQuitOnLastWindowClosed(false);

    QCommandLineParser args;
    args.addHelpOption();
    args.addVersionOption();
    QCommandLineOption hidden(QStringLiteral("hidden"), QStringLiteral("Start in the tray (used by autostart)."));
    args.addOption(hidden);
    args.process(app);

    SingleInstance single;
    if (!single.claim())
        return 0;

    const int fontId = QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/Onest.ttf"));
    if (fontId >= 0) {
        QFont f(QFontDatabase::applicationFontFamilies(fontId).value(0));
        f.setPixelSize(14);
        QApplication::setFont(f);
    }
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    AppSettings settings(AppSettings::defaultFilePath());
    Database db(Database::defaultFilePath());
    if (!db.open()) {
        QMessageBox::critical(nullptr, QStringLiteral("Voice to text"),
                              QObject::tr("Could not open the history database.\n%1").arg(db.error()));
        return 1;
    }
    SecretStore secrets;
    KeyChecker keyChecker;

    QQmlApplicationEngine engine;
    AppController controller(&settings, &engine);
    QObject::connect(&single, &SingleInstance::showRequested, &controller, &AppController::showWindow);

    qmlRegisterSingletonInstance("VoiceToText.Core", 1, 0, "Settings", &settings);
    qmlRegisterSingletonInstance("VoiceToText.Core", 1, 0, "Secrets", &secrets);
    qmlRegisterSingletonInstance("VoiceToText.Core", 1, 0, "KeyCheck", &keyChecker);
    qmlRegisterSingletonInstance("VoiceToText.Core", 1, 0, "App", &controller);
    qmlRegisterSingletonInstance("VoiceToText.Core", 1, 0, "Motion", MotionClock::instance());
    qmlRegisterType<Spring>("VoiceToText.Core", 1, 0, "Spring");
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("VoiceToText", "Main");
    auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;
    controller.attachWindow(window, args.isSet(hidden));
    secrets.load();

    // Development aid: VT_SCREENSHOT=file.png [VT_PAGE=settings] [VT_SECTION=key] grabs the window and quits.
    if (qEnvironmentVariableIsSet("VT_SCREENSHOT")) {
        if (qEnvironmentVariableIsSet("VT_PAGE"))
            window->setProperty("page", qEnvironmentVariable("VT_PAGE"));
        if (qEnvironmentVariableIsSet("VT_SECTION"))
            if (auto *sp = window->findChild<QObject *>(QStringLiteral("settingsPage")))
                sp->setProperty("section", qEnvironmentVariable("VT_SECTION"));
        QTimer::singleShot(1500, window, [window] {
            window->grabWindow().save(qEnvironmentVariable("VT_SCREENSHOT"));
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
