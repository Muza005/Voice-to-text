#pragma once

#include <QDateTime>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QJsonArray>
#include <QVariantList>

class AppSettings;
class QNetworkReply;

// Updates from GitHub releases (SPEC 9): checks at start and every 3 hours, lists every version
// newer than this one (any of them can be installed straight away, and older ones for a rollback),
// then downloads, verifies, installs and restarts.
//
// Release files (built in stage 7), <v> is the version without "v":
//   Windows   VoiceToText-<v>-windows-x64-setup.exe
//   Linux     VoiceToText-<v>-x86_64.AppImage, voicetotext_<v>_amd64.deb, voicetotext-<v>.x86_64.rpm
//   all       SHA256SUMS (sha256sum format)
// The install kind decides what is fetched: an AppImage replaces itself, deb and rpm go through
// pkexec, an AUR package only shows that a version exists (pacman updates it).
class Updater : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool checking READ checking NOTIFY stateChanged)
    Q_PROPERTY(QVariantList versions READ versions NOTIFY stateChanged)      // newer, newest first
    Q_PROPERTY(QVariantList older READ older NOTIFY stateChanged)            // for a rollback
    Q_PROPERTY(QString latest READ latest NOTIFY stateChanged)               // "" when up to date
    Q_PROPERTY(QDateTime lastCheck READ lastCheck NOTIFY stateChanged)
    // "Last check today at 23:49." / "yesterday" / "1 December", kept right after midnight too.
    Q_PROPERTY(QString lastCheckText READ lastCheckText NOTIFY lastCheckTextChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    Q_PROPERTY(QString kind READ kind CONSTANT)                              // windows, appimage, deb, rpm, aur, none
    Q_PROPERTY(bool canInstall READ canInstall CONSTANT)
    Q_PROPERTY(int step READ step NOTIFY progressChanged)                    // -1 idle, 0 download, 1 check, 2 install, 3 restart
    Q_PROPERTY(double progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(QString installing READ installing NOTIFY progressChanged)
public:
    Updater(AppSettings *settings, QObject *parent = nullptr);

    bool checking() const { return m_checking; }
    QVariantList versions() const { return m_versions; }
    QVariantList older() const { return m_older; }
    QString latest() const;
    QDateTime lastCheck() const { return m_lastCheck; }
    QString lastCheckText() const { return checkedWhen(m_lastCheck, QDateTime::currentDateTime()); }
    QString error() const { return m_error; }
    QString kind() const { return m_kind; }
    bool canInstall() const;
    int step() const { return m_step; }
    double progress() const { return m_progress; }
    QString installing() const { return m_target; }

    Q_INVOKABLE void check();
    Q_INVOKABLE void install(const QString &version);
    Q_INVOKABLE void cancel();

    // Exposed for tests: "1.10.0" > "1.9.2", a "v" in front is ignored.
    static int compare(const QString &a, const QString &b);
    // The file of this install kind among a release's assets, "" if none.
    static QString pickAsset(const QStringList &names, const QString &kind);
    static QString detectKind();
    // Exposed for tests: the "last check" sentence for a check at `when` seen at `now`; "" if never.
    static QString checkedWhen(const QDateTime &when, const QDateTime &now);
    // Exposed for tests: the releases feed (github.com/<repo>/releases.atom) in the shape of the
    // API's release list. The feed is not counted against the API limit of 60 requests an hour per
    // address, which a shared address (a provider's NAT) runs out of: the check falls back to it.
    // Release files are named as release.yml names them.
    static QJsonArray releasesFromFeed(const QByteArray &atom);

signals:
    void stateChanged();
    void progressChanged();
    void failed(const QString &message);
    void lastCheckTextChanged();

private:
    void scheduleNext();
    void onReleases(QNetworkReply *r);
    void onFeed(QNetworkReply *r);
    void applyReleases(const QJsonArray &list);
    void download(const QString &url, const QString &name, const QString &sumsUrl);
    void verify();
    void runInstall();
    void setStep(int s, double p = 0);
    void fail(const QString &message);
    QString backupHistory() const;

    AppSettings *m_settings;
    QNetworkAccessManager m_net;
    QTimer m_timer;
    QTimer m_dayTimer;             // "today" becomes "yesterday" at midnight
    QDate m_shownDay;
    QPointer<QNetworkReply> m_reply;
    QVariantList m_versions;
    QVariantList m_older;
    QVariantMap m_assets;          // version -> {name: url}
    QDateTime m_lastCheck;
    QString m_error;
    QString m_kind;
    bool m_checking = false;
    int m_step = -1;
    double m_progress = 0;
    QString m_target;
    QString m_file;
    QString m_expectedSum;
};
