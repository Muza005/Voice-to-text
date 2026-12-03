#include "platform/Hotkeys.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDir>
#include <QFileInfo>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeySequence>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUuid>

namespace {

// Development tests register under another name so they do not take the keys of a running copy.
const QString kAppId = qEnvironmentVariableIsSet("VT_SCREENSHOT") && qEnvironmentVariableIsSet("VT_HOTKEY_APP")
    ? qEnvironmentVariable("VT_HOTKEY_APP") : QStringLiteral("voicetotext");

QString actionTitle(const QString &action)
{
    if (action == QLatin1String("hold")) return Hotkeys::tr("Hold to record");
    if (action == QLatin1String("toggle")) return Hotkeys::tr("Press to start and stop recording");
    return Hotkeys::tr("Show the window");
}

// ---------------------------------------------------------------- KDE Wayland: mouse buttons
// A Wayland program cannot see mouse buttons outside its windows, and KGlobalAccel takes only keys.
// KWin can turn a mouse button into a key ([ButtonRebinds][Mouse] in kcminputrc, Plasma 6.1+), so a
// bound button becomes a rare key that the default keymap has (XF86Launch5..7 on FK14..FK16) and
// that key is registered like any other. The rebinds are ours only while the program runs: they are
// written down in a journal, put back on exit, while a key is being captured in the settings, and on
// the next start after a crash. A rebind somebody else made is never touched.
class MouseRemap
{
public:
    struct Button { int mouse; const char *name; QStringList aliases; Qt::Key key; };
    static const QList<Button> &buttons()
    {
        static const QList<Button> b{
            {4, "BackButton", {QStringLiteral("XButton1"), QStringLiteral("ExtraButton1")}, Qt::Key_Launch5},
            {5, "ForwardButton", {QStringLiteral("XButton2"), QStringLiteral("ExtraButton2")}, Qt::Key_Launch6},
            {3, "MiddleButton", {}, Qt::Key_Launch7},
        };
        return b;
    }
    static const Button *find(int mouse)
    {
        for (const Button &b : buttons())
            if (b.mouse == mouse)
                return &b;
        return nullptr;
    }
    static QString value(const Button &b)
    {
        return QStringLiteral("Key,") + QKeySequence(b.key).toString(QKeySequence::PortableText);
    }

    static bool supported()
    {
        static const bool ok = QGuiApplication::platformName() == QLatin1String("wayland")
            && !QStandardPaths::findExecutable(QStringLiteral("kwriteconfig6")).isEmpty()
            && !QStandardPaths::findExecutable(QStringLiteral("kreadconfig6")).isEmpty();
        return ok;
    }

    MouseRemap() { m_owned = loadJournal(); }

    // After a crash: put back what we wrote and nobody changed since.
    void recover() { apply({}); }

    // Makes exactly these buttons ours. Returns the buttons another rebind already occupies.
    QStringList apply(const QList<int> &mice)
    {
        QStringList busy;
        QMap<QString, QString> next;
        for (int m : mice) {
            const Button *b = find(m);
            if (!b)
                continue;
            const QString key = QString::fromLatin1(b->name);
            bool free = true;
            for (const QString &k : QStringList{key} + b->aliases) {
                const QString cur = read(k);
                if (!cur.isEmpty() && m_owned.value(k) != cur)
                    free = false;
            }
            if (!free) {
                busy << key;
                continue;
            }
            next.insert(key, value(*b));
        }
        // give back what is no longer wanted, unless somebody changed it in the meantime
        for (auto it = m_owned.cbegin(); it != m_owned.cend(); ++it)
            if (!next.contains(it.key()) && read(it.key()) == it.value())
                write(it.key(), {});
        for (auto it = next.cbegin(); it != next.cend(); ++it)
            if (read(it.key()) != it.value())
                write(it.key(), it.value());
        m_owned = next;
        saveJournal();
        return busy;
    }

private:
    static QStringList base() { return {QStringLiteral("--file"), QStringLiteral("kcminputrc"), QStringLiteral("--group"),
                                        QStringLiteral("ButtonRebinds"), QStringLiteral("--group"), QStringLiteral("Mouse"),
                                        QStringLiteral("--key")}; }
    static QString read(const QString &key)
    {
        QProcess p;
        p.start(QStringLiteral("kreadconfig6"), base() << key);
        p.waitForFinished(2000);
        return QString::fromUtf8(p.readAllStandardOutput()).trimmed();
    }
    static void write(const QString &key, const QString &value)
    {
        QStringList args = QStringList{QStringLiteral("--notify")} + base() << key;
        if (value.isEmpty())
            args << QStringLiteral("--delete");
        else
            args << value;
        QProcess::execute(QStringLiteral("kwriteconfig6"), args);
    }
    static bool known(const QString &key)
    {
        for (const Button &b : buttons())
            if (key == QLatin1String(b.name))
                return true;
        return false;
    }
    static QString journalPath()
    {
        return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/mouse-remap.json");
    }
    static QMap<QString, QString> loadJournal()
    {
        QFile f(journalPath());
        QMap<QString, QString> m;
        if (!f.open(QIODevice::ReadOnly))
            return m;
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        for (auto it = o.begin(); it != o.end(); ++it)
            if (known(it.key()) && it.value().isString())
                m.insert(it.key(), it.value().toString());
        return m;
    }
    void saveJournal() const
    {
        if (m_owned.isEmpty()) {
            QFile::remove(journalPath());
            return;
        }
        QDir().mkpath(QFileInfo(journalPath()).absolutePath());
        QJsonObject o;
        for (auto it = m_owned.cbegin(); it != m_owned.cend(); ++it)
            o.insert(it.key(), it.value());
        QSaveFile f(journalPath());
        if (f.open(QIODevice::WriteOnly)) {
            f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
            f.commit();
        }
    }

    QMap<QString, QString> m_owned;   // kcminputrc key -> the value we wrote
};

// ---------------------------------------------------------------- KDE: KGlobalAccel
class KdeHotkeys final : public Hotkeys
{
    Q_OBJECT
public:
    explicit KdeHotkeys(QObject *parent)
        : Hotkeys(parent)
    {
        setAvailable(true);
        if (MouseRemap::supported()) {
            m_remap.recover();
            connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { m_remap.apply({}); });
        }
    }

    QString backend() const override { return QStringLiteral("kde"); }
    bool mouseButtons() const override { return MouseRemap::supported(); }

    // While a key is captured the buttons are mouse buttons again, so the settings can see them.
    void setPaused(bool paused) override
    {
        Hotkeys::setPaused(paused);
        if (!MouseRemap::supported())
            return;
        if (paused)
            m_remap.apply({});
        else
            bind(m_last);
    }

    void bind(const Bindings &b) override
    {
        m_last = b;
        QList<int> mice;
        for (auto it = b.begin(); it != b.end(); ++it) {
            const hotkey::Parsed p = hotkey::parse(it.value());
            if (p.valid && p.mouse)
                mice << p.mouse;
        }
        QStringList busy;
        if (MouseRemap::supported() && !m_paused)
            busy = m_remap.apply(mice);
        QDBusConnection bus = QDBusConnection::sessionBus();
        // Forget actions that are no longer bound so KDE's settings do not list stale ones.
        for (const QString &old : std::as_const(m_bound))
            if (b.value(old).isEmpty())
                call(QStringLiteral("unregister"), {kAppId, old});
        m_bound.clear();

        QStringList conflicts;
        for (auto it = b.begin(); it != b.end(); ++it) {
            const hotkey::Parsed p = hotkey::parse(it.value());
            if (!p.valid)
                continue;
            const MouseRemap::Button *mb = p.mouse ? MouseRemap::find(p.mouse) : nullptr;
            // a button that cannot be ours now: drop the action's old key too, so it does not linger
            if (p.mouse && (!mb || !MouseRemap::supported() || busy.contains(QString::fromLatin1(mb->name)))) {
                call(QStringLiteral("unregister"), {kAppId, it.key()});
                continue;
            }
            const QStringList id{kAppId, it.key(), QStringLiteral("Voice to text"), actionTitle(it.key())};
            call(QStringLiteral("doRegister"), {id});
            int mods = 0;
            if (p.ctrl) mods |= Qt::ControlModifier;
            if (p.shift) mods |= Qt::ShiftModifier;
            if (p.alt) mods |= Qt::AltModifier;
            if (p.meta) mods |= Qt::MetaModifier;
            const QList<int> keys{mb ? int(mb->key) : (p.qtKey | mods)};
            // 2 = SetPresent, 4 = NoAutoloading: use exactly this key, not one KDE remembered.
            const QDBusMessage reply = call(QStringLiteral("setShortcut"), {id, QVariant::fromValue(keys), uint(2 | 4)});
            const QList<int> got = reply.arguments().isEmpty() ? QList<int>() : qdbus_cast<QList<int>>(reply.arguments().first());
            if (got.isEmpty() || got.first() != keys.first())
                conflicts << it.value();
            m_bound << it.key();
        }

        if (!m_connected) {
            const QDBusMessage r = call(QStringLiteral("getComponent"), {kAppId});
            const QString path = r.arguments().value(0).value<QDBusObjectPath>().path();
            if (!path.isEmpty()) {
                const QString svc = QStringLiteral("org.kde.kglobalaccel");
                const QString ifc = QStringLiteral("org.kde.kglobalaccel.Component");
                bus.connect(svc, path, ifc, QStringLiteral("globalShortcutPressed"), this, SLOT(onPressed(QString,QString,qlonglong)));
                bus.connect(svc, path, ifc, QStringLiteral("globalShortcutReleased"), this, SLOT(onReleased(QString,QString,qlonglong)));
                m_connected = true;
            }
        }
        if (!m_connected)
            setAvailable(false, tr("KDE did not accept the hotkeys."));
        else if (!busy.isEmpty())
            setAvailable(true, tr("This mouse button already has another action in the system settings (Mouse, Configure buttons). Clear it there or choose another key."));
        else if (!mice.isEmpty() && !MouseRemap::supported())
            setAvailable(true, tr("Mouse buttons work as hotkeys only in a Plasma Wayland session. Choose a keyboard key."));
        else if (!conflicts.isEmpty())
            setAvailable(true, tr("Already used by another program: %1. Choose another key or free it in the system settings.")
                                   .arg(conflicts.join(QStringLiteral(", "))));
        else
            setAvailable(true);
    }

private slots:
    void onPressed(const QString &component, const QString &action, qlonglong)
    {
        if (component == kAppId && !m_paused)
            emit pressed(action);
    }
    void onReleased(const QString &component, const QString &action, qlonglong)
    {
        if (component == kAppId && !m_paused)
            emit released(action);
    }

private:
    static QDBusMessage call(const QString &method, const QVariantList &args)
    {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/kglobalaccel"),
                                                        QStringLiteral("org.kde.KGlobalAccel"), method);
        m.setArguments(args);
        return QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
    }

    QStringList m_bound;
    bool m_connected = false;
    Bindings m_last;
    MouseRemap m_remap;
};

// ---------------------------------------------------------------- XDG portal GlobalShortcuts
struct PortalShortcut {
    QString id;
    QVariantMap options;
};

QDBusArgument &operator<<(QDBusArgument &a, const PortalShortcut &s)
{
    a.beginStructure();
    a << s.id << s.options;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, PortalShortcut &s)
{
    a.beginStructure();
    a >> s.id >> s.options;
    a.endStructure();
    return a;
}

} // namespace

Q_DECLARE_METATYPE(PortalShortcut)

namespace {

class PortalHotkeys final : public Hotkeys
{
    Q_OBJECT
public:
    explicit PortalHotkeys(QObject *parent)
        : Hotkeys(parent)
    {
        qDBusRegisterMetaType<PortalShortcut>();
        qDBusRegisterMetaType<QList<PortalShortcut>>();
        QDBusConnection bus = QDBusConnection::sessionBus();
        // Programs outside Flatpak tell the portal who they are; GNOME needs it for shortcuts.
        QDBusMessage reg = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"),
                                                          QStringLiteral("org.freedesktop.host.portal.Registry"), QStringLiteral("Register"));
        reg.setArguments({kAppId, QVariantMap()});
        bus.call(reg, QDBus::Block, 2000);
        const QString portal = QStringLiteral("org.freedesktop.portal.Desktop");
        const QString path = QStringLiteral("/org/freedesktop/portal/desktop");
        const QString ifc = QStringLiteral("org.freedesktop.portal.GlobalShortcuts");
        bus.connect(portal, path, ifc, QStringLiteral("Activated"), this, SLOT(onActivated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
        bus.connect(portal, path, ifc, QStringLiteral("Deactivated"), this, SLOT(onDeactivated(QDBusObjectPath,QString,qulonglong,QVariantMap)));
        setAvailable(true);
    }

    QString backend() const override { return QStringLiteral("portal"); }

    void bind(const Bindings &b) override
    {
        m_wanted = b;
        closeSession();
        createSession();
    }

private slots:
    void onActivated(const QDBusObjectPath &session, const QString &id, qulonglong, const QVariantMap &)
    {
        if (session.path() == m_session && !m_paused)
            emit pressed(id);
    }
    void onDeactivated(const QDBusObjectPath &session, const QString &id, qulonglong, const QVariantMap &)
    {
        if (session.path() == m_session && !m_paused)
            emit released(id);
    }
    void onSessionResponse(uint code, const QVariantMap &results)
    {
        disconnectRequest();
        if (code != 0) {
            setAvailable(false, tr("The desktop did not allow global hotkeys."));
            return;
        }
        m_session = results.value(QStringLiteral("session_handle")).toString();
        bindShortcuts();
    }
    void onBindResponse(uint code, const QVariantMap &)
    {
        disconnectRequest();
        if (code == 1)
            setAvailable(false, tr("Global hotkeys were declined. You can allow them in the system settings."));
        else if (code != 0)
            setAvailable(false, tr("The desktop did not allow global hotkeys."));
        else
            setAvailable(true);
    }

private:
    QString requestPath(const QString &token) const
    {
        QString sender = QDBusConnection::sessionBus().baseService().mid(1);
        sender.replace(QLatin1Char('.'), QLatin1Char('_'));
        return QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(sender, token);
    }
    void watchRequest(const QString &token, const char *slot)
    {
        disconnectRequest();
        m_request = requestPath(token);
        m_requestSlot = slot;
        QDBusConnection::sessionBus().connect(QStringLiteral("org.freedesktop.portal.Desktop"), m_request,
                                              QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"), this, slot);
    }
    void disconnectRequest()
    {
        if (m_request.isEmpty())
            return;
        QDBusConnection::sessionBus().disconnect(QStringLiteral("org.freedesktop.portal.Desktop"), m_request,
                                                 QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"), this, m_requestSlot);
        m_request.clear();
    }
    static QString token() { return QStringLiteral("vt") + QUuid::createUuid().toString(QUuid::Id128).left(10); }

    QDBusMessage portalCall(const QString &method, const QVariantList &args)
    {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"),
                                                        QStringLiteral("org.freedesktop.portal.GlobalShortcuts"), method);
        m.setArguments(args);
        return m;
    }

    void createSession()
    {
        const QString t = token();
        watchRequest(t, SLOT(onSessionResponse(uint,QVariantMap)));
        const QVariantMap opts{{QStringLiteral("handle_token"), t}, {QStringLiteral("session_handle_token"), token()}};
        const QDBusMessage r = QDBusConnection::sessionBus().call(portalCall(QStringLiteral("CreateSession"), {opts}), QDBus::Block, 5000);
        if (r.type() == QDBusMessage::ErrorMessage) {
            disconnectRequest();
            setAvailable(false, tr("This desktop has no global hotkeys. Use the button in the window."));
        }
    }

    void bindShortcuts()
    {
        QList<PortalShortcut> list;
        for (auto it = m_wanted.begin(); it != m_wanted.end(); ++it) {
            const QString trigger = hotkey::toPortalTrigger(it.value());
            if (trigger.isEmpty())
                continue;
            list.append({it.key(), {{QStringLiteral("description"), actionTitle(it.key())},
                                    {QStringLiteral("preferred_trigger"), trigger}}});
        }
        if (list.isEmpty())
            return;
        const QString t = token();
        watchRequest(t, SLOT(onBindResponse(uint,QVariantMap)));
        const QVariantMap opts{{QStringLiteral("handle_token"), t}};
        QDBusConnection::sessionBus().call(
            portalCall(QStringLiteral("BindShortcuts"),
                       {QVariant::fromValue(QDBusObjectPath(m_session)), QVariant::fromValue(list), QString(), opts}),
            QDBus::Block, 5000);
    }

    void closeSession()
    {
        if (m_session.isEmpty())
            return;
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), m_session,
                                                                          QStringLiteral("org.freedesktop.portal.Session"), QStringLiteral("Close")),
                                           QDBus::NoBlock);
        m_session.clear();
    }

    Bindings m_wanted;
    QString m_session;
    QString m_request;
    const char *m_requestSlot = nullptr;
};

// ---------------------------------------------------------------- nothing available
class NoHotkeys final : public Hotkeys
{
    Q_OBJECT
public:
    explicit NoHotkeys(QObject *parent)
        : Hotkeys(parent)
    {
        setAvailable(false, tr("This desktop has no global hotkeys. Use the button in the window."));
    }
    QString backend() const override { return QStringLiteral("none"); }
    void bind(const Bindings &) override {}
};

} // namespace

Hotkeys *Hotkeys::create(QObject *parent)
{
    QDBusConnectionInterface *bus = QDBusConnection::sessionBus().interface();
    if (bus && bus->isServiceRegistered(QStringLiteral("org.kde.kglobalaccel")))
        return new KdeHotkeys(parent);
    if (bus && bus->isServiceRegistered(QStringLiteral("org.freedesktop.portal.Desktop"))) {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"),
                                                        QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
        m.setArguments({QStringLiteral("org.freedesktop.portal.GlobalShortcuts"), QStringLiteral("version")});
        const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 2000);
        if (r.type() == QDBusMessage::ReplyMessage)
            return new PortalHotkeys(parent);
    }
    return new NoHotkeys(parent);
}

#include "HotkeysLinux.moc"
