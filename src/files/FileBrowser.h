#pragma once

#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVariantList>

// What the glass file dialog (GlassFileDialog.qml) reads from the disk: folder listings, the
// places on the left, the path above the list, path completion and recently chosen files.
// QML: Files.entries(folder), Files.crumbs(folder) ... Paths use "/" on every system.
class FileBrowser : public QObject
{
    Q_OBJECT

public:
    // stateFile: an ini file for the recent list; empty means the program's own settings.
    explicit FileBrowser(const QString &stateFile = QString(), QObject *parent = nullptr);

    Q_INVOKABLE QString home() const;
    // Existing standard folders: [{key: "desktop"|"documents"|"downloads"|"music"|"home", path}].
    Q_INVOKABLE QVariantList places() const;
    // Folders first, then files, by name; hidden ones are left out.
    // [{name, path, dir, size, modified (ms since epoch), empty (folders: nothing visible inside)}]
    Q_INVOKABLE QVariantList entries(const QString &folder) const;
    // The path as buttons: from the home folder when inside it ("proser", "Desktop"), else from the root.
    // [{label, path}]
    Q_INVOKABLE QVariantList crumbs(const QString &folder) const;
    // Typed text to a clean absolute path: "~" is the home folder, "\" works as "/", "a/../b" is "b".
    Q_INVOKABLE QString resolve(const QString &text) const;
    // Folders the typed path can go on with, as the system writes them (at most six).
    Q_INVOKABLE QStringList complete(const QString &text) const;
    Q_INVOKABLE QString displayPath(const QString &path) const;
    Q_INVOKABLE QString parentOf(const QString &path) const;
    Q_INVOKABLE QString nameOf(const QString &path) const;
    Q_INVOKABLE bool isDir(const QString &path) const;
    Q_INVOKABLE bool isFile(const QString &path) const;
    Q_INVOKABLE QUrl urlOf(const QString &path) const;
    Q_INVOKABLE QString pathOf(const QUrl &url) const;

    // Files chosen lately that still exist and end with one of the suffixes ("mp3", "json"), newest
    // first: entries plus "where" (the folder's name).
    Q_INVOKABLE QVariantList recent(const QStringList &suffixes) const;
    Q_INVOKABLE void remember(const QString &path);

    static constexpr int kRecentMax = 12;
    static constexpr int kCompleteMax = 6;

private:
    QStringList recentPaths() const;

    QString m_stateFile;
};
