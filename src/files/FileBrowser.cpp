#include "files/FileBrowser.h"

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QSettings>
#include <QStandardPaths>

#include <algorithm>
#include <memory>

namespace {
const auto kRecentKey = QStringLiteral("fileDialog/recent");

QVariantMap entryOf(const QFileInfo &fi)
{
    const bool dir = fi.isDir();
    QVariantMap m;
    m.insert(QStringLiteral("name"), fi.fileName());
    m.insert(QStringLiteral("path"), fi.absoluteFilePath());
    m.insert(QStringLiteral("dir"), dir);
    m.insert(QStringLiteral("size"), dir ? 0.0 : double(fi.size()));
    m.insert(QStringLiteral("modified"), double(fi.lastModified().toMSecsSinceEpoch()));
    m.insert(QStringLiteral("empty"), dir ? QDir(fi.absoluteFilePath()).isEmpty(QDir::AllEntries | QDir::NoDotAndDotDot) : false);
    return m;
}

std::unique_ptr<QSettings> openState(const QString &file)
{
    if (file.isEmpty())
        return std::make_unique<QSettings>();
    return std::make_unique<QSettings>(file, QSettings::IniFormat);
}
} // namespace

FileBrowser::FileBrowser(const QString &stateFile, QObject *parent)
    : QObject(parent)
    , m_stateFile(stateFile)
{
}

QString FileBrowser::home() const
{
    return QDir::cleanPath(QDir::homePath());
}

QVariantList FileBrowser::places() const
{
    const struct {
        const char *key;
        QStandardPaths::StandardLocation where;
    } list[] = {
        {"desktop", QStandardPaths::DesktopLocation},
        {"documents", QStandardPaths::DocumentsLocation},
        {"downloads", QStandardPaths::DownloadLocation},
        {"music", QStandardPaths::MusicLocation},
    };
    const QString h = home();
    QVariantList out;
    for (const auto &p : list) {
        const QString path = QDir::cleanPath(QStandardPaths::writableLocation(p.where));
        // Without a desktop session several of them fall back to the home folder itself.
        if (path.isEmpty() || path == h || !QFileInfo(path).isDir())
            continue;
        out << QVariantMap{{QStringLiteral("key"), QString::fromLatin1(p.key)}, {QStringLiteral("path"), path}};
    }
    out << QVariantMap{{QStringLiteral("key"), QStringLiteral("home")}, {QStringLiteral("path"), h}};
    return out;
}

QVariantList FileBrowser::entries(const QString &folder) const
{
    QDir d(folder);
    if (folder.isEmpty() || !d.exists())
        return {};
    QFileInfoList list = d.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot);
    std::stable_sort(list.begin(), list.end(), [](const QFileInfo &a, const QFileInfo &b) {
        if (a.isDir() != b.isDir())
            return a.isDir();
        return QString::localeAwareCompare(a.fileName().toCaseFolded(), b.fileName().toCaseFolded()) < 0;
    });
    QVariantList out;
    out.reserve(list.size());
    for (const QFileInfo &fi : std::as_const(list))
        out << entryOf(fi);
    return out;
}

QVariantList FileBrowser::crumbs(const QString &folder) const
{
    const QString path = resolve(folder);
    if (path.isEmpty())
        return {};
    const QString h = home();
    QVariantList out;
    QString at;
    QString rest;
    if (path == h || path.startsWith(h + QLatin1Char('/'))) {
        at = h;
        out << QVariantMap{{QStringLiteral("label"), QFileInfo(h).fileName()}, {QStringLiteral("path"), h}};
        rest = path.mid(h.size());
    } else {
        // "/" on Linux, "C:/" on Windows
        const QString root = path.startsWith(QLatin1Char('/')) ? QStringLiteral("/") : path.left(3);
        at = root;
        out << QVariantMap{{QStringLiteral("label"), root == QLatin1String("/") ? root : root.left(2)}, {QStringLiteral("path"), root}};
        rest = path.mid(root.size());
    }
    const QStringList parts = rest.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    for (const QString &part : parts) {
        at = at.endsWith(QLatin1Char('/')) ? at + part : at + QLatin1Char('/') + part;
        out << QVariantMap{{QStringLiteral("label"), part}, {QStringLiteral("path"), at}};
    }
    return out;
}

QString FileBrowser::resolve(const QString &text) const
{
    QString t = QDir::fromNativeSeparators(text.trimmed());
    if (t.isEmpty())
        return {};
    if (t == QLatin1String("~"))
        t = home();
    else if (t.startsWith(QLatin1String("~/")))
        t = home() + t.mid(1);
    if (QDir::isRelativePath(t))
        t = home() + QLatin1Char('/') + t;
    t = QDir::cleanPath(t);
    // A bare drive ("C:") means its root.
    if (t.size() == 2 && t.at(1) == QLatin1Char(':'))
        t += QLatin1Char('/');
    return t;
}

QStringList FileBrowser::complete(const QString &text) const
{
    const QString typed = QDir::fromNativeSeparators(text.trimmed());
    if (typed.isEmpty())
        return {};
    const QString full = resolve(typed);
    QString parent;
    QString prefix;
    if (typed.endsWith(QLatin1Char('/')) || typed == QLatin1String("~")) {
        parent = full;
    } else {
        parent = QFileInfo(full).path();
        prefix = QFileInfo(full).fileName();
    }
    const QDir d(parent);
    if (!d.exists())
        return {};
    QStringList names = d.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    std::sort(names.begin(), names.end(), [](const QString &a, const QString &b) {
        return QString::localeAwareCompare(a.toCaseFolded(), b.toCaseFolded()) < 0;
    });
    QStringList out;
    for (const QString &n : std::as_const(names)) {
        if (!n.startsWith(prefix, Qt::CaseInsensitive) || n.compare(prefix, Qt::CaseInsensitive) == 0)
            continue;
        out << displayPath(QDir::cleanPath(parent + QLatin1Char('/') + n));
        if (out.size() == kCompleteMax)
            break;
    }
    return out;
}

QString FileBrowser::displayPath(const QString &path) const
{
    return QDir::toNativeSeparators(path);
}

QString FileBrowser::parentOf(const QString &path) const
{
    const QString p = resolve(path);
    const QString up = QFileInfo(p).path();
    return up == p ? QString() : QDir::cleanPath(up);
}

QString FileBrowser::nameOf(const QString &path) const
{
    return QFileInfo(path).fileName();
}

bool FileBrowser::isDir(const QString &path) const
{
    return !path.isEmpty() && QFileInfo(path).isDir();
}

bool FileBrowser::isFile(const QString &path) const
{
    return !path.isEmpty() && QFileInfo(path).isFile();
}

QUrl FileBrowser::urlOf(const QString &path) const
{
    return QUrl::fromLocalFile(path);
}

QString FileBrowser::pathOf(const QUrl &url) const
{
    return url.isLocalFile() ? QDir::cleanPath(url.toLocalFile()) : QString();
}

QStringList FileBrowser::recentPaths() const
{
    return openState(m_stateFile)->value(kRecentKey).toStringList();
}

QVariantList FileBrowser::recent(const QStringList &suffixes) const
{
    QVariantList out;
    for (const QString &p : recentPaths()) {
        const QFileInfo fi(p);
        if (!fi.isFile())
            continue;
        if (!suffixes.isEmpty() && !suffixes.contains(fi.suffix(), Qt::CaseInsensitive))
            continue;
        QVariantMap m = entryOf(fi);
        m.insert(QStringLiteral("where"), QFileInfo(fi.absolutePath()).fileName());
        out << m;
    }
    return out;
}

void FileBrowser::remember(const QString &path)
{
    const QString p = QDir::cleanPath(path);
    if (p.isEmpty())
        return;
    auto s = openState(m_stateFile);
    QStringList list = s->value(kRecentKey).toStringList();
    list.removeAll(p);
    list.prepend(p);
    while (list.size() > kRecentMax)
        list.removeLast();
    s->setValue(kRecentKey, list);
}
