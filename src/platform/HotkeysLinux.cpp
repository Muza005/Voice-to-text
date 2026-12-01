#include "platform/Hotkeys.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QKeySequence>
#include <QUuid>

namespace {

const QString kAppId = QStringLiteral("voicetotext");

QString actionTitle(const QString &action)
{
    if (action == QLatin1String("hold")) return Hotkeys::tr("Hold to record");
    if (action == QLatin1String("toggle")) return Hotkeys::tr("Press to start and stop recording");
    return Hotkeys::tr("Show the window");
}

// ---------------------------------------------------------------- KDE: KGlobalAccel
class KdeHotkeys final : public Hotkeys
{
    Q_OBJECT
public:
    explicit KdeHotkeys(QObject *parent)
        : Hotkeys(parent)
    {
        setAvailable(true);
    }

    QString backend() const override { return QStringLiteral("kde"); }

    void bind(const Bindings &b) override
    {
        QDBusConnection bus = QDBusConnection::sessionBus();
        // Forget actions that are no longer bound so KDE's settings do not list stale ones.
        for (const QString &old : std::as_const(m_bound))
            if (b.value(old).isEmpty())
                call(QStringLiteral("unregister"), {kAppId, old});
        m_bound.clear();

        QStringList conflicts;
        for (auto it = b.begin(); it != b.end(); ++it) {
            const hotkey::Parsed p = hotkey::parse(it.value());
            if (!p.valid || p.mouse)
                continue;
            const QStringList id{kAppId, it.key(), QStringLiteral("Voice to text"), actionTitle(it.key())};
            call(QStringLiteral("doRegister"), {id});
            int mods = 0;
            if (p.ctrl) mods |= Qt::ControlModifier;
            if (p.shift) mods |= Qt::ShiftModifier;
            if (p.alt) mods |= Qt::AltModifier;
            if (p.meta) mods |= Qt::MetaModifier;
            const QList<int> keys{p.qtKey | mods};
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
