#include "update/Updater.h"
#include "core/AppSettings.h"
#include "infra/Database.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkReply>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QVersionNumber>
#include <QXmlStreamReader>

namespace {
constexpr int kEvery = 3 * 60 * 60 * 1000;

QString releasesUrl()
{
    const QString env = qEnvironmentVariable("VT_RELEASES_URL");
    return env.isEmpty() ? QStringLiteral("https://api.github.com/repos/Muza005/Voice-to-text/releases?per_page=30") : env;
}

QString feedUrl()
{
    const QString env = qEnvironmentVariable("VT_RELEASES_FEED");
    return env.isEmpty() ? QStringLiteral("https://github.com/Muza005/Voice-to-text/releases.atom") : env;
}

// Release notes in the feed are HTML: paragraphs and list items become lines, tags go, entities decode.
QString htmlToText(QString h)
{
    h.replace(QRegularExpression(QStringLiteral(">\\s+<")), QStringLiteral("><"));
    h.replace(QRegularExpression(QStringLiteral("</h[1-6]>"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\u0001"));
    h.replace(QRegularExpression(QStringLiteral("</(p|ul|ol|div)>"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\n\n"));
    h.replace(QRegularExpression(QStringLiteral("<li[^>]*>"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\n- "));
    h.replace(QRegularExpression(QStringLiteral("<br\\s*/?>"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\n"));
    h.remove(QRegularExpression(QStringLiteral("<[^>]*>")));
    h.replace(QLatin1String("&lt;"), QLatin1String("<")).replace(QLatin1String("&gt;"), QLatin1String(">"))
        .replace(QLatin1String("&quot;"), QLatin1String("\"")).replace(QLatin1String("&#39;"), QLatin1String("'"))
        .replace(QLatin1String("&nbsp;"), QLatin1String(" ")).replace(QLatin1String("&amp;"), QLatin1String("&"));
    // a heading and the list under it stay one paragraph, as in the Markdown of the API
    h.replace(QStringLiteral("\u0001\n- "), QStringLiteral("\n- ")).replace(QChar(1), QLatin1Char('\n'));
    h.replace(QRegularExpression(QStringLiteral("\n{3,}")), QStringLiteral("\n\n"));
    return h.trimmed();
}

QString bare(QString v)
{
    if (v.startsWith(QLatin1Char('v')) || v.startsWith(QLatin1Char('V')))
        v.remove(0, 1);
    return v;
}

// Release notes: the first paragraph of the body, without Markdown marks.
QString notesOf(const QString &body)
{
    QString t = body.trimmed();
    const int cut = t.indexOf(QLatin1String("\n\n"));
    if (cut > 0)
        t = t.left(cut);
    t.replace(QRegularExpression(QStringLiteral("^[#*\\-\\s]+"), QRegularExpression::MultilineOption), QString());
    t.replace(QRegularExpression(QStringLiteral("\\s*\\n\\s*")), QStringLiteral(" "));
    t.remove(QLatin1Char('*')).remove(QLatin1Char('`'));
    return t.trimmed();
}
} // namespace

Updater::Updater(AppSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_kind(detectKind())
{
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &Updater::check);
    connect(settings, &AppSettings::updatesChanged, this, &Updater::scheduleNext);
    connect(this, &Updater::stateChanged, this, &Updater::lastCheckTextChanged);
    // B-013: a check at 23:49 read after midnight is "yesterday". A minute timer rather than one
    // until midnight, because it also notices a wake from sleep on another day.
    m_shownDay = QDate::currentDate();
    m_dayTimer.setInterval(60 * 1000);
    connect(&m_dayTimer, &QTimer::timeout, this, [this] {
        const QDate today = QDate::currentDate();
        if (today == m_shownDay)
            return;
        m_shownDay = today;
        if (m_lastCheck.isValid())
            emit lastCheckTextChanged();
    });
    m_dayTimer.start();
    // A first look shortly after start, then every 3 hours (SPEC 9).
    if (settings->autoUpdate())
        m_timer.start(qEnvironmentVariableIsSet("VT_RELEASES_URL") ? 100 : 8000);
    // Development screenshots: a step of the installation (VT_UPDATE_STEP=0..3).
    if (qEnvironmentVariableIsSet("VT_SCREENSHOT") && qEnvironmentVariableIsSet("VT_UPDATE_STEP")) {
        m_step = qEnvironmentVariableIntValue("VT_UPDATE_STEP");
        m_progress = 0.46;
        m_target = qEnvironmentVariable("VT_UPDATE_TARGET");
    }
}

QString Updater::checkedWhen(const QDateTime &when, const QDateTime &now)
{
    if (!when.isValid())
        return {};
    const QLocale loc;
    const QDateTime w = when.toLocalTime();
    const QString time = loc.toString(w.time(), QStringLiteral("HH:mm"));
    const qint64 days = w.date().daysTo(now.toLocalTime().date());
    if (days == 0)
        return tr("Last check today at %1.").arg(time);
    if (days == 1)
        return tr("Last check yesterday at %1.").arg(time);
    const QString format = w.date().year() == now.toLocalTime().date().year() ? QStringLiteral("d MMMM")
                                                                              : QStringLiteral("d MMMM yyyy");
    return tr("Last check %1 at %2.").arg(loc.toString(w.date(), format), time);
}

QString Updater::detectKind()
{
    // Development screenshots show the dialog of another install kind.
    if (qEnvironmentVariableIsSet("VT_SCREENSHOT") && qEnvironmentVariableIsSet("VT_UPDATE_KIND"))
        return qEnvironmentVariable("VT_UPDATE_KIND");
#ifdef Q_OS_WIN
    return QStringLiteral("windows");
#else
    if (qEnvironmentVariableIsSet("APPIMAGE"))
        return QStringLiteral("appimage");
    const QString exe = QCoreApplication::applicationFilePath();
    if (!exe.startsWith(QLatin1String("/usr/")))
        return QStringLiteral("none");   // built by hand: nothing to replace
    if (QFile::exists(QStringLiteral("/etc/arch-release")))
        return QStringLiteral("aur");
    if (QFile::exists(QStringLiteral("/usr/bin/dpkg")))
        return QStringLiteral("deb");
    if (QFile::exists(QStringLiteral("/usr/bin/rpm")))
        return QStringLiteral("rpm");
    return QStringLiteral("none");
#endif
}

bool Updater::canInstall() const
{
    return m_kind == QLatin1String("windows") || m_kind == QLatin1String("appimage") || m_kind == QLatin1String("deb")
        || m_kind == QLatin1String("rpm");
}

QString Updater::latest() const
{
    return m_versions.isEmpty() ? QString() : m_versions.first().toMap().value(QStringLiteral("version")).toString();
}

int Updater::compare(const QString &a, const QString &b)
{
    return QVersionNumber::compare(QVersionNumber::fromString(bare(a)).normalized(), QVersionNumber::fromString(bare(b)).normalized());
}

QString Updater::pickAsset(const QStringList &names, const QString &kind)
{
    for (const QString &n : names) {
        const QString l = n.toLower();
        if (kind == QLatin1String("windows") && l.endsWith(QLatin1String("-setup.exe"))) return n;
        if (kind == QLatin1String("appimage") && l.endsWith(QLatin1String(".appimage"))) return n;
        if (kind == QLatin1String("deb") && l.endsWith(QLatin1String(".deb"))) return n;
        if (kind == QLatin1String("rpm") && l.endsWith(QLatin1String(".rpm"))) return n;
    }
    return {};
}

void Updater::scheduleNext()
{
    if (m_settings->autoUpdate()) {
        if (!m_timer.isActive() && !m_checking)
            m_timer.start(kEvery);
    } else {
        m_timer.stop();
    }
}

void Updater::check()
{
    if (m_checking)
        return;
    m_checking = true;
    m_error.clear();
    emit stateChanged();
    QNetworkRequest req{QUrl(releasesUrl())};
    req.setRawHeader("Accept", "application/vnd.github+json");
    req.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("VoiceToText-updater"));
    req.setTransferTimeout(20000);
    QNetworkReply *r = m_net.get(req);
    connect(r, &QNetworkReply::finished, this, [this, r] { onReleases(r); });
}

void Updater::onReleases(QNetworkReply *r)
{
    r->deleteLater();
    m_checking = false;
    if (m_settings->autoUpdate())
        m_timer.start(kEvery);
    const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (r->error() != QNetworkReply::NoError && status != 404) {
        if (status == 403 || status == 429) {
            // The API limit for this address is used up: read the releases page feed instead.
            m_checking = true;
            m_timer.stop();
            QNetworkRequest req{QUrl(feedUrl())};
            req.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("VoiceToText-updater"));
            req.setTransferTimeout(20000);
            QNetworkReply *f = m_net.get(req);
            connect(f, &QNetworkReply::finished, this, [this, f] { onFeed(f); });
            return;
        }
        m_error = tr("No connection to GitHub.");
        emit stateChanged();
        return;
    }
    applyReleases(QJsonDocument::fromJson(r->readAll()).array());
}

void Updater::onFeed(QNetworkReply *r)
{
    r->deleteLater();
    m_checking = false;
    if (m_settings->autoUpdate())
        m_timer.start(kEvery);
    const int status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    if (r->error() != QNetworkReply::NoError) {
        m_error = status == 403 || status == 429 ? tr("GitHub asked to wait. The next check is in 3 hours.")
                                                 : tr("No connection to GitHub.");
        emit stateChanged();
        return;
    }
    applyReleases(releasesFromFeed(r->readAll()));
}

QJsonArray Updater::releasesFromFeed(const QByteArray &atom)
{
    QJsonArray out;
    QXmlStreamReader x(atom);
    QString href, updated, content;
    bool inEntry = false;
    while (!x.atEnd()) {
        x.readNext();
        if (x.isStartElement()) {
            const auto n = x.name();
            if (n == QLatin1String("entry")) {
                inEntry = true;
                href.clear(); updated.clear(); content.clear();
            } else if (inEntry && n == QLatin1String("link") && x.attributes().value(QLatin1String("rel")) != QLatin1String("enclosure")) {
                href = x.attributes().value(QLatin1String("href")).toString();
            } else if (inEntry && n == QLatin1String("updated")) {
                updated = x.readElementText();
            } else if (inEntry && n == QLatin1String("content")) {
                content = x.readElementText();
            }
        } else if (x.isEndElement() && x.name() == QLatin1String("entry")) {
            inEntry = false;
            const int at = href.lastIndexOf(QLatin1String("/releases/tag/"));
            if (at < 0)
                continue;
            const QString tag = QUrl::fromPercentEncoding(href.mid(at + 14).toUtf8());
            const QString base = href.left(at) + QStringLiteral("/releases/download/") + href.mid(at + 14) + QLatin1Char('/');
            const QString ver = bare(tag);
            QJsonArray assets;
            for (const QString &name : {QStringLiteral("voicetotext-%1-windows-x64-setup.exe").arg(ver),
                                        QStringLiteral("voicetotext-%1-x86_64.AppImage").arg(ver), QStringLiteral("SHA256SUMS")})
                assets.append(QJsonObject{{QStringLiteral("name"), name}, {QStringLiteral("browser_download_url"), base + name}});
            out.append(QJsonObject{{QStringLiteral("tag_name"), tag}, {QStringLiteral("published_at"), updated},
                                   {QStringLiteral("body"), htmlToText(content)}, {QStringLiteral("draft"), false},
                                   {QStringLiteral("prerelease"), false}, {QStringLiteral("assets"), assets}});
        }
    }
    return out;
}

void Updater::applyReleases(const QJsonArray &list)
{
    const QString mine = QCoreApplication::applicationVersion();
    QVariantList newer, older;
    QVariantMap assets;
    const QLocale loc;
    for (const QJsonValue &v : list) {
        const QJsonObject o = v.toObject();
        if (o.value(QLatin1String("draft")).toBool() || o.value(QLatin1String("prerelease")).toBool())
            continue;
        const QString ver = bare(o.value(QLatin1String("tag_name")).toString());
        if (QVersionNumber::fromString(ver).isNull() || compare(ver, mine) == 0)
            continue;
        QVariantMap files;
        QStringList names;
        for (const QJsonValue &a : o.value(QLatin1String("assets")).toArray()) {
            const QJsonObject ao = a.toObject();
            const QString n = ao.value(QLatin1String("name")).toString();
            names << n;
            files.insert(n, ao.value(QLatin1String("browser_download_url")).toString());
        }
        const QString file = pickAsset(names, m_kind);
        if (canInstall() && file.isEmpty())
            continue;   // nothing for this system in that release
        assets.insert(ver, files);
        const QDateTime when = QDateTime::fromString(o.value(QLatin1String("published_at")).toString(), Qt::ISODate);
        QVariantMap item{{QStringLiteral("version"), ver},
                         {QStringLiteral("date"), loc.toString(when.toLocalTime().date(), QStringLiteral("d MMMM"))},
                         {QStringLiteral("notes"), notesOf(o.value(QLatin1String("body")).toString())},
                         {QStringLiteral("file"), file}};
        (compare(ver, mine) > 0 ? newer : older).append(item);
    }
    auto byVersion = [](const QVariant &a, const QVariant &b) {
        return compare(a.toMap().value(QStringLiteral("version")).toString(), b.toMap().value(QStringLiteral("version")).toString()) > 0;
    };
    std::sort(newer.begin(), newer.end(), byVersion);
    std::sort(older.begin(), older.end(), byVersion);
    m_versions = newer;
    m_older = older;
    m_assets = assets;
    m_lastCheck = QDateTime::currentDateTime();
    emit stateChanged();
}

void Updater::install(const QString &version)
{
    if (m_step >= 0 || !canInstall())
        return;
    const QVariantMap files = m_assets.value(version).toMap();
    const QString name = pickAsset(files.keys(), m_kind);
    if (name.isEmpty()) {
        fail(tr("This version has no file for your system."));
        return;
    }
    m_target = version;
    download(files.value(name).toString(), name, files.value(QStringLiteral("SHA256SUMS")).toString());
}

void Updater::cancel()
{
    if (m_reply)
        m_reply->abort();
    if (m_step >= 0 && m_step < 2)
        setStep(-1);
}

void Updater::setStep(int s, double p)
{
    m_step = s;
    m_progress = p;
    if (s < 0)
        m_target.clear();
    emit progressChanged();
}

void Updater::fail(const QString &message)
{
    setStep(-1);
    emit failed(message);
}

void Updater::download(const QString &url, const QString &name, const QString &sumsUrl)
{
    setStep(0, 0);
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation) + QStringLiteral("/updates");
    QDir().mkpath(dir);
    m_file = dir + QLatin1Char('/') + name;
    m_expectedSum.clear();

    auto fetchFile = [this, url] {
        QNetworkRequest req{QUrl(url)};
        req.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("VoiceToText-updater"));
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
        auto *out = new QFile(m_file + QStringLiteral(".part"), this);
        if (!out->open(QIODevice::WriteOnly)) {
            delete out;
            fail(tr("Could not save the update file."));
            return;
        }
        m_reply = m_net.get(req);
        connect(m_reply, &QNetworkReply::readyRead, out, [this, out] { out->write(m_reply->readAll()); });
        connect(m_reply, &QNetworkReply::downloadProgress, this, [this](qint64 got, qint64 total) {
            if (total > 0) { m_progress = double(got) / total; emit progressChanged(); }
        });
        connect(m_reply, &QNetworkReply::finished, this, [this, out] {
            QNetworkReply *r = m_reply;
            r->deleteLater();
            out->write(r->readAll());
            out->close();
            out->deleteLater();
            if (r->error() != QNetworkReply::NoError) {
                QFile::remove(out->fileName());
                if (r->error() != QNetworkReply::OperationCanceledError)
                    fail(tr("The download stopped. Check the connection and try again."));
                return;
            }
            QFile::remove(m_file);
            QFile::rename(out->fileName(), m_file);
            verify();
        });
    };

    if (sumsUrl.isEmpty()) {
        fetchFile();
        return;
    }
    // The checksums first: a small text file.
    QNetworkRequest req{QUrl(sumsUrl)};
    req.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("VoiceToText-updater"));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    QNetworkReply *r = m_net.get(req);
    connect(r, &QNetworkReply::finished, this, [this, r, name, fetchFile] {
        r->deleteLater();
        for (const QByteArray &line : r->readAll().split('\n')) {
            const QList<QByteArray> parts = line.simplified().split(' ');
            if (parts.size() == 2 && QString::fromUtf8(parts[1]).remove(QLatin1Char('*')) == name)
                m_expectedSum = QString::fromLatin1(parts[0]).toLower();
        }
        fetchFile();
    });
}

void Updater::verify()
{
    setStep(1, 0);
    QFile f(m_file);
    if (!f.open(QIODevice::ReadOnly)) {
        fail(tr("Could not read the update file."));
        return;
    }
    if (!m_expectedSum.isEmpty()) {
        QCryptographicHash h(QCryptographicHash::Sha256);
        h.addData(&f);
        if (QString::fromLatin1(h.result().toHex()) != m_expectedSum) {
            f.close();
            QFile::remove(m_file);
            fail(tr("The file did not pass the check and was deleted. Try again later."));
            return;
        }
    }
    f.close();
    QTimer::singleShot(400, this, &Updater::runInstall);
}

QString Updater::backupHistory() const
{
    // SPEC 9 and 11: the history database is copied before another version is installed.
    const QString db = Database::defaultFilePath();
    if (!QFile::exists(db))
        return {};
    const QString dir = QFileInfo(db).absolutePath() + QStringLiteral("/backups");
    QDir().mkpath(dir);
    const QString copy = dir + QStringLiteral("/history-%1-%2.sqlite")
                                   .arg(QCoreApplication::applicationVersion(),
                                        QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss")));
    QFile::copy(db, copy);
    return copy;
}

void Updater::runInstall()
{
    setStep(2, 0);
    backupHistory();
    const QString self = QCoreApplication::applicationFilePath();
    bool ok = false;
    if (m_kind == QLatin1String("windows")) {
        // The installer closes this copy, installs over it and starts the new one.
        ok = QProcess::startDetached(m_file, {QStringLiteral("/SILENT"), QStringLiteral("/RESTARTAPP")});
    } else if (m_kind == QLatin1String("appimage")) {
        const QString target = qEnvironmentVariable("APPIMAGE");
        QFile::setPermissions(m_file, QFile::permissions(m_file) | QFileDevice::ExeOwner | QFileDevice::ExeGroup | QFileDevice::ExeOther);
        const QString old = target + QStringLiteral(".old");
        QFile::remove(old);
        ok = QFile::rename(target, old) && QFile::copy(m_file, target);
        if (ok) {
            QFile::setPermissions(target, QFile::permissions(m_file));
            QFile::remove(old);
        } else {
            QFile::rename(old, target);
        }
        if (ok) {
            setStep(3, 1);
            QProcess::startDetached(target, {QStringLiteral("--after-update")});
        }
    } else if (m_kind == QLatin1String("deb") || m_kind == QLatin1String("rpm")) {
        // The system asks for the password (pkexec); the program waits for the package manager.
        const QStringList args = m_kind == QLatin1String("deb")
            ? QStringList{QStringLiteral("apt-get"), QStringLiteral("install"), QStringLiteral("-y"), QStringLiteral("--allow-downgrades"), m_file}
            : QStringList{QStringLiteral("dnf"), QStringLiteral("install"), QStringLiteral("-y"), m_file};
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [this, p, self](int code, QProcess::ExitStatus st) {
            p->deleteLater();
            if (st != QProcess::NormalExit || code != 0) {
                fail(code == 126 || code == 127 ? tr("The installation was cancelled.") : tr("The package manager could not install the update."));
                return;
            }
            setStep(3, 1);
            QProcess::startDetached(self, {QStringLiteral("--after-update")});
            QTimer::singleShot(300, qApp, &QCoreApplication::quit);
        });
        p->start(QStringLiteral("pkexec"), args);
        return;
    }
    if (!ok) {
        fail(tr("Could not install the update."));
        return;
    }
    setStep(3, 1);
    QTimer::singleShot(600, qApp, &QCoreApplication::quit);
}
