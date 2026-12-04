#include "app/AppController.h"
#include "app/IconProvider.h"
#include "app/Overlay.h"
#include "app/EdgeController.h"
#include "app/AnimIcon.h"
#include "app/GooItem.h"
#include "app/DustItem.h"
#include "app/SphereItem.h"
#include "update/Updater.h"
#include "app/SingleInstance.h"
#include "audio/AudioFileReader.h"
#include "audio/MicCapture.h"
#include "dictation/ChunkStore.h"
#include "dictation/Dictation.h"
#include "core/AppSettings.h"
#include "infra/Database.h"
#include "infra/KeyChecker.h"
#include "infra/SecretStore.h"
#include "infra/Store.h"
#include "history/History.h"
#include "history/HistoryModel.h"
#include "files/FileBrowser.h"
#include "text/TextJob.h"
#include "text/TextTools.h"
#include "motion/MotionClock.h"
#include "motion/Spring.h"
#include "platform/Hotkeys.h"

#include <QApplication>
#include <QCommandLineParser>
#include <QFontDatabase>
#include <QIcon>
#include <QMessageBox>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQmlComponent>
#include <QJsonDocument>
#include <QJsonObject>
#include <QFile>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>

namespace {
// The same C++ object as a QML singleton in every engine: the main window and the edge panel run
// in two engines and must share settings, dictation and text work. qmlRegisterSingletonInstance
// serves one engine only.
template<typename T>
void registerShared(const char *name, T *obj)
{
    qmlRegisterSingletonType<T>("VoiceToText.Core", 1, 0, name, [obj](QQmlEngine *, QJSEngine *) -> T * {
        QQmlEngine::setObjectOwnership(obj, QQmlEngine::CppOwnership);
        return obj;
    });
}
} // namespace

namespace {
// Every item on screen, through the visual tree (list delegates have no QObject parent).
QList<QQuickItem *> visualItems(QQuickItem *root)
{
    QList<QQuickItem *> out;
    QList<QQuickItem *> todo{root};
    while (!todo.isEmpty()) {
        QQuickItem *it = todo.takeFirst();
        out << it;
        todo += it->childItems();
    }
    return out;
}
} // namespace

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
    QCommandLineOption afterUpdate(QStringLiteral("after-update"), QStringLiteral("Started by the updater: wait for the old copy to close."));
    args.addOption(afterUpdate);
    args.process(app);

    // Development screenshots run beside a working copy and must not wake it.
    SingleInstance single;
    if (!qEnvironmentVariableIsSet("VT_SCREENSHOT") && !single.claim(args.isSet(afterUpdate) ? 15000 : 0))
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

    ChunkStore chunkStore(ChunkStore::defaultRoot());
    Dictation dictation(&chunkStore, [&secrets] { return secrets.key(); });
    dictation.setInputFactory([&settings, &dictation] {
        auto *mic = new MicCapture(&dictation);
        mic->setDeviceId(QByteArray::fromBase64(settings.micId().toLatin1()));
        return mic;
    });
    dictation.setConfigProvider([&settings] {
        Dictation::Config c;
        c.chunkMs = settings.chunkSeconds() * 1000;
        const QString lang = settings.speechLanguage();
        c.language = lang == QLatin1String("auto") ? QString() : lang;
        // The prompt steers the script of the first part; later parts follow the text before them.
        if (lang == QLatin1String("uz"))
            c.hint = settings.uzScript() == QLatin1String("cyrillic") ? QStringLiteral("Ўзбекча матн.")
                                                                      : QStringLiteral("Oʻzbekcha matn.");
        return c;
    });
    AudioFileReader audioFiles;

    // History (SPEC 6): limits and archive expiry now and every hour.
    History history(db.handle());
    HistoryModel historyModel(&history);
    history.enforceLimits(settings.archiveDays());
    QTimer historyTimer;
    historyTimer.setInterval(60 * 60 * 1000);
    QObject::connect(&historyTimer, &QTimer::timeout, &history, [&] { history.enforceLimits(settings.archiveDays()); });
    QObject::connect(&settings, &AppSettings::historyChanged, &history, [&] { history.enforceLimits(settings.archiveDays()); });
    historyTimer.start();

    // Text work and what it costs (SPEC 3, 4).
    Store store(db.handle());
    TextJob textJob([&secrets] { return secrets.key(); });
    textJob.setUsageSink([&store](const QString &kind, const QString &model, double units, double usd) {
        store.logUsage(kind, model, units, usd);
    });
    QObject::connect(&dictation, &Dictation::partRecognized, &store, [&store](qint64 ms) {
        const double minutes = double(ms) / 60000.0;
        store.logUsage(QStringLiteral("voice"), QStringLiteral("gpt-transcribe"), minutes, minutes * text::kTranscribePerMinute);
    });

    // Global hotkeys (SPEC 5): hold to record, press to start and stop, show the window.
    Hotkeys *hotkeys = Hotkeys::create(&app);
    auto rebind = [&settings, hotkeys] {
        hotkeys->bind({{QStringLiteral("hold"), settings.holdOn() ? settings.holdKey() : QString()},
                       {QStringLiteral("toggle"), settings.toggleOn() ? settings.toggleKey() : QString()},
                       {QStringLiteral("show"), settings.showOn() ? settings.showKey() : QString()}});
    };
    QObject::connect(&settings, &AppSettings::hotkeysChanged, hotkeys, rebind);
    bool holding = false;
    QObject::connect(hotkeys, &Hotkeys::pressed, &dictation, [&dictation, &holding](const QString &action) {
        if (action == QLatin1String("hold")) {
            if (dictation.state() == Dictation::Recording)
                dictation.stop();
            else
                holding = dictation.start(QStringLiteral("hotkey"));
        } else if (action == QLatin1String("toggle")) {
            holding = false;
            dictation.toggle(QStringLiteral("hotkey"));
        }
    });
    QObject::connect(hotkeys, &Hotkeys::released, &dictation, [&dictation, &holding](const QString &action) {
        if (action == QLatin1String("hold") && holding) {
            holding = false;
            dictation.stop();
        }
    });
    Overlay overlay;

    QQmlApplicationEngine engine;
    AppController controller(&settings, &engine);
    QObject::connect(&single, &SingleInstance::showRequested, &controller, &AppController::showWindow);

    registerShared("Settings", &settings);
    registerShared("Secrets", &secrets);
    registerShared("KeyCheck", &keyChecker);
    registerShared("App", &controller);
    registerShared("Dictation", &dictation);
    registerShared("AudioFiles", &audioFiles);
    registerShared("Hotkeys", hotkeys);
    registerShared("Overlay", &overlay);
    registerShared("TextJob", &textJob);
    registerShared("Store", &store);
    registerShared("History", &history);
    // Panel at the screen edge (SPEC 7): its own window and QML engine, created on first show.
    EdgeController edge(&settings, &engine);
    registerShared("Edge", &edge);
    Updater updater(&settings);
    registerShared("Updates", &updater);
    registerShared("HistoryList", &historyModel);
    // The glass file dialog (GlassFileDialog.qml): folders, places, path completion, recent files.
    FileBrowser fileBrowser;
    registerShared("Files", &fileBrowser);
    QObject::connect(&audioFiles, &AudioFileReader::done, &dictation,
                     [&dictation, &audioFiles](const QVector<float> &s, const QString &) { dictation.transcribeSamples(s, audioFiles.source()); });
    registerShared("Motion", MotionClock::instance());
    qmlRegisterType<Spring>("VoiceToText.Core", 1, 0, "Spring");
    qmlRegisterType<AnimIcon>("VoiceToText.Core", 1, 0, "AnimIcon");
    qmlRegisterType<GooItem>("VoiceToText.Core", 1, 0, "Goo");
    qmlRegisterType<DustItem>("VoiceToText.Core", 1, 0, "Dust");
    qmlRegisterType<SphereItem>("VoiceToText.Core", 1, 0, "Sphere");
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider);
    // The program icon in the accent colour, for the header: image://appicon/<Settings.accent>.
    engine.addImageProvider(QStringLiteral("appicon"), new AppIconProvider);

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("VoiceToText", "Main");
    auto *window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;
    controller.attachWindow(window, args.isSet(hidden));
    // The launch screen plays when the window opens at start (not when started into the tray,
    // not in development screenshots unless VT_SPLASH asks for it).
    if (!args.isSet(hidden) && (!qEnvironmentVariableIsSet("VT_SCREENSHOT") || qEnvironmentVariableIsSet("VT_SPLASH")))
        QTimer::singleShot(0, window, [window] { QMetaObject::invokeMethod(window, "startSplash"); });
    QObject::connect(hotkeys, &Hotkeys::pressed, &controller, [&controller](const QString &action) {
        if (action == QLatin1String("show"))
            controller.showWindow();
    });
    // Screenshots for development must not grab keys on the developer's desktop.
    // (VT_HOTKEY_APP binds them under another name, for testing the hotkeys themselves.)
    if (!qEnvironmentVariableIsSet("VT_SCREENSHOT") || qEnvironmentVariableIsSet("VT_HOTKEY_APP"))
        rebind();
    // Development screenshots never read the user's real key from the system store.
    if (!qEnvironmentVariableIsSet("VT_SCREENSHOT"))
        secrets.load();
    dictation.scanPending();

    // Development aid: VT_SCREENSHOT=file.png [VT_PAGE=settings] [VT_SECTION=key] grabs the window and quits.
    if (qEnvironmentVariableIsSet("VT_SCREENSHOT")) {
        if (qEnvironmentVariableIsSet("VT_PAGE"))
            window->setProperty("page", qEnvironmentVariable("VT_PAGE"));
        if (qEnvironmentVariableIsSet("VT_SECTION"))
            if (auto *sp = window->findChild<QObject *>(QStringLiteral("settingsPage")))
                sp->setProperty("section", qEnvironmentVariable("VT_SECTION"));
        // VT_RECORD=seconds: record from the real microphone that long before the shot. Parts go to a
        // closed local port, never to OpenAI, and no stored key is used.
        int shotMs = qEnvironmentVariableIsSet("VT_SHOT_MS") ? int(qEnvironmentVariable("VT_SHOT_MS").toDouble() * 1000) : 1500;
        if (qEnvironmentVariableIsSet("VT_RECORD")) {
            shotMs = int(qEnvironmentVariable("VT_RECORD").toDouble() * 1000);
            dictation.setKeyProvider([] { return QStringLiteral("dev-no-key"); });
            dictation.transcriber()->setBaseUrl(QUrl(QStringLiteral("http://127.0.0.1:9")));
            dictation.setRetryDelays({});
            QTimer::singleShot(200, &dictation, [&dictation] { dictation.start(qEnvironmentVariable("VT_SOURCE", QStringLiteral("window"))); });
        }
        // VT_API_BASE=url VT_INPUT=text [VT_RUN=1]: put text in the left field and run the current
        // mode against a local stand-in for OpenAI, never the real one, with no stored key.
        if (qEnvironmentVariableIsSet("VT_API_BASE")) {
            const QUrl base(qEnvironmentVariable("VT_API_BASE"));
            textJob.setBaseUrl(base);
            dictation.transcriber()->setBaseUrl(base);
            static auto fakeKey = [] { return QStringLiteral("sk-dev-local"); };
            textJob.setKeyProvider(fakeKey);
            dictation.setKeyProvider(fakeKey);
            QTimer::singleShot(300, window, [window] {
                if (auto *in = window->findChild<QObject *>(QStringLiteral("dictationInput")))
                    in->setProperty("text", qEnvironmentVariable("VT_INPUT"));
                if (qEnvironmentVariableIsSet("VT_RUN"))
                    if (auto *page = window->findChild<QObject *>(QStringLiteral("mainPage")))
                        QMetaObject::invokeMethod(page, "run");
            });
        }
        // VT_HISTORY=state: put the history screen into a state (see HistoryPage.devState).
        if (qEnvironmentVariableIsSet("VT_HISTORY"))
            QTimer::singleShot(400, window, [window] {
                if (auto *h = window->findChild<QObject *>(QStringLiteral("historyPage")))
                    QMetaObject::invokeMethod(h, "devState", Q_ARG(QVariant, qEnvironmentVariable("VT_HISTORY")));
            });
        // VT_PANEL=state: show the edge panel (state: "", "edit", "para", "tr") and grab it into VT_SHOT_PANEL.
        if (qEnvironmentVariableIsSet("VT_PANEL")) {
            QTimer::singleShot(200, &edge, [&edge] { edge.show(); });
            QTimer::singleShot(700, &edge, [] {
                for (QWindow *tw : QGuiApplication::topLevelWindows())
                    if (tw->objectName() == QLatin1String("edgePanel"))
                        QMetaObject::invokeMethod(tw, "devState", Q_ARG(QVariant, qEnvironmentVariable("VT_PANEL")));
            });
        }
        // VT_ICON_GRID=seconds: every animated icon in a grid, playing from the start for that long,
        // grabbed into VT_SHOT_ICONS (compared with the canvas icons).
        if (qEnvironmentVariableIsSet("VT_ICON_GRID")) {
            auto *comp = new QQmlComponent(&engine, &app);
            comp->setData(R"(import QtQuick
import VoiceToText.Core
Window {
    width: 760; height: 420; visible: true; color: "#0f1115"
    property bool play: false
    Grid { x: 20; y: 20; columns: 11; spacing: 22
        Repeater { model: names
            Column { spacing: 4; width: 46
                AnimIcon { width: 36; height: 36; name: modelData; color: "#eceef2"; active: play }
                Text { text: modelData; color: "#9aa1ad"; font.pixelSize: 7; width: 46; elide: Text.ElideRight } } } }
})", QUrl());
            QStringList names;
            QFile f(QStringLiteral(":/motion/icons.json"));
            if (f.open(QIODevice::ReadOnly))
                names = QJsonDocument::fromJson(f.readAll()).object().keys();
            engine.rootContext()->setContextProperty(QStringLiteral("names"), names);
            QObject *gw = comp->create();
            const int playMs = int(qEnvironmentVariable("VT_ICON_GRID").toDouble() * 1000);
            QTimer::singleShot(600, gw, [gw] { gw->setProperty("play", true); });
            QTimer::singleShot(600 + playMs, gw, [gw] {
                if (auto *w = qobject_cast<QQuickWindow *>(gw))
                    w->grabWindow().save(qEnvironmentVariable("VT_SHOT_ICONS"));
            });
        }
        // VT_INVOKE="start@800,complete@1400": call the method on the first visible item that has it,
        // at that time in ms (presses, holds and other interactions for screenshots).
        if (qEnvironmentVariableIsSet("VT_INVOKE"))
            for (const QString &part : qEnvironmentVariable("VT_INVOKE").split(QLatin1Char(','), Qt::SkipEmptyParts)) {
                const QString method = part.section(QLatin1Char('@'), 0, 0);
                const int at = part.section(QLatin1Char('@'), 1, 1).toInt();
                QTimer::singleShot(at, window, [window, method] {
                    const QByteArray sig = method.toLatin1() + "()";
                    for (QQuickItem *it : visualItems(window->contentItem()))
                        if (it->metaObject()->indexOfMethod(sig.constData()) >= 0 && it->isVisible()) {
                            QMetaObject::invokeMethod(it, method.toLatin1().constData());
                            return;
                        }
                    // popups are not items of the scene
                    for (QObject *o : window->findChildren<QObject *>())
                        if (!qobject_cast<QQuickItem *>(o) && o->metaObject()->indexOfMethod(sig.constData()) >= 0) {
                            QMetaObject::invokeMethod(o, method.toLatin1().constData());
                            return;
                        }
                });
            }
        // VT_FILE=path: read and recognize an audio file as if it was dropped on the window.
        if (qEnvironmentVariableIsSet("VT_FILE"))
            QTimer::singleShot(800, &audioFiles, [&audioFiles] { audioFiles.read(QUrl::fromLocalFile(qEnvironmentVariable("VT_FILE"))); });
        // VT_OPEN_DROPDOWN=n: open the n-th visible drop-down list of the page (0 = first).
        if (qEnvironmentVariableIsSet("VT_OPEN_DROPDOWN"))
            QTimer::singleShot(900, window, [window] {
                int n = qEnvironmentVariableIntValue("VT_OPEN_DROPDOWN");
                const auto all = visualItems(window->contentItem());
                for (QQuickItem *it : all)
                    if (it->metaObject()->indexOfMethod("openMenu()") >= 0 && it->isVisible()
                        && n-- == 0) {
                        QMetaObject::invokeMethod(it, "openMenu");
                        break;
                    }
            });
        // VT_UPDATES=new|old: open the update dialog (with VT_RELEASES_URL pointing at a list).
        if (qEnvironmentVariableIsSet("VT_UPDATES"))
            QTimer::singleShot(900, window, [window] {
                if (QObject *d = window->findChild<QObject *>(QStringLiteral("updateDialog")))
                    QMetaObject::invokeMethod(d, "openList", Q_ARG(QVariant, qEnvironmentVariable("VT_UPDATES") == QLatin1String("old")));
            });
        // VT_INDICATOR=done|err: show the indicator in that state for the shot.
        if (qEnvironmentVariableIsSet("VT_INDICATOR")) {
            QTimer::singleShot(300, window, [window] {
                for (QWindow *tw : QGuiApplication::topLevelWindows())
                    if (tw != window && tw->property("flash").isValid()) {
                        tw->setProperty("flashTitle", QObject::tr("No OpenAI key"));
                        tw->setProperty("flashSub", QStringLiteral("Подробности в окне программы"));
                        tw->setProperty("flash", qEnvironmentVariable("VT_INDICATOR"));
                    }
            });
        }
        QTimer::singleShot(shotMs, window, [window] {
            window->grabWindow().save(qEnvironmentVariable("VT_SCREENSHOT"));
            if (qEnvironmentVariableIsSet("VT_SHOT_PANEL"))
                for (QWindow *tw : QGuiApplication::topLevelWindows())
                    if (auto *w = qobject_cast<QQuickWindow *>(tw); w && tw->objectName() == QLatin1String("edgePanel"))
                        w->grabWindow().save(qEnvironmentVariable("VT_SHOT_PANEL"));
            if (qEnvironmentVariableIsSet("VT_SHOT_INDICATOR"))
                for (QWindow *tw : QGuiApplication::topLevelWindows())
                    if (auto *w = qobject_cast<QQuickWindow *>(tw); w && w != window && w->isVisible())
                        w->grabWindow().save(qEnvironmentVariable("VT_SHOT_INDICATOR"));
            QCoreApplication::quit();
        });
    }

    return app.exec();
}
