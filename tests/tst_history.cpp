#include "history/History.h"
#include "history/HistoryModel.h"
#include "infra/Database.h"

#include <QDateTime>
#include <QSqlQuery>
#include <QTemporaryDir>
#include <QTest>

namespace {
struct Rig {
    QTemporaryDir dir;
    Database db{dir.filePath("h.sqlite"), QStringLiteral("tst-%1").arg(quintptr(this))};
    std::unique_ptr<History> h;
    Rig()
    {
        QVERIFY(db.open());
        h = std::make_unique<History>(db.handle());
    }
};
int rows(HistoryModel &m)
{
    m.reload();
    return m.rowCount();
}
} // namespace

class TstHistory : public QObject
{
    Q_OBJECT
private slots:
    void recordsAndVersions()
    {
        Rig r;
        const qint64 id = r.h->addRecord("voice", "Привет, мир", "ru", 38000);
        QVERIFY(id > 0);
        QVERIFY(r.h->appendToRecord(id, "ещё фраза", 5000));
        const qint64 v = r.h->addVersion(id, "translate", "Hello, world", {{"target", "en"}});
        QVERIFY(v > 0);
        QCOMPARE(r.h->addVersion(id, "nonsense", "x"), -1);
        QCOMPARE(r.h->addVersion(999, "fix", "x"), -1);
        const QVariantMap rec = r.h->record(id);
        QCOMPARE(rec.value("text").toString(), QString("Привет, мир ещё фраза"));
        QCOMPARE(rec.value("durationMs").toLongLong(), 43000);
        QCOMPARE(rec.value("versions").toList().size(), 1);
        QCOMPARE(rec.value("versions").toList().first().toMap().value("params").toMap().value("target").toString(), QString("en"));
        QCOMPARE(r.h->addRecord("text", "   "), -1);
    }

    void archiveSemantics()
    {
        Rig r;
        HistoryModel all(r.h.get()), arch(r.h.get());
        arch.setTab("archive");
        const qint64 a = r.h->addRecord("text", "первая");
        const qint64 b = r.h->addRecord("text", "вторая");
        const qint64 v = r.h->addVersion(b, "fix", "вторая.");
        QCOMPARE(rows(all), 2);
        // Deleting a version sends it to the archive; its record stays in the list (grey in the archive).
        r.h->archiveVersion(v);
        QCOMPARE(rows(all), 2);
        QCOMPARE(rows(arch), 1);
        QCOMPARE(r.h->record(b).value("versions").toList().size(), 0);
        QCOMPARE(r.h->archiveCount(), 1);
        // A record to the archive, back, and for good.
        r.h->setPinned(a, true);
        r.h->archiveRecord(a);
        QCOMPARE(rows(all), 1);
        QCOMPARE(rows(arch), 2);
        QVERIFY(!r.h->record(a).value("pinned").toBool());
        r.h->restoreRecord(a);
        QCOMPARE(rows(all), 2);
        r.h->restoreVersion(v);
        QCOMPARE(r.h->record(b).value("versions").toList().size(), 1);
        r.h->archiveRecord(a);
        r.h->deleteRecord(a);
        QCOMPARE(rows(arch), 0);
        QVERIFY(r.h->record(a).isEmpty());
        // Several at once.
        const qint64 c = r.h->addRecord("text", "третья");
        r.h->archiveMany({QVariantMap{{"record", c}}, QVariantMap{{"version", v}}});
        QCOMPARE(rows(arch), 2);
    }

    void favouritesAndPinsComeFirst()
    {
        Rig r;
        const qint64 old = r.h->addRecord("text", "старая");
        QSqlQuery(r.db.handle()).exec(QStringLiteral("UPDATE records SET created_at = created_at - 86400 WHERE id = %1").arg(old));
        r.h->addRecord("text", "новая");
        HistoryModel m(r.h.get());
        QCOMPARE(rows(m), 2);
        QCOMPARE(m.data(m.index(0), HistoryModel::TextRole).toString(), QString("новая"));
        r.h->setPinned(old, true);
        QCOMPARE(rows(m), 2);
        QCOMPARE(m.data(m.index(0), HistoryModel::TextRole).toString(), QString("старая"));
        r.h->setFavorite(old, true);
        m.setTab("fav");
        QCOMPARE(rows(m), 1);
        QCOMPARE(r.h->favoriteCount(), 1);
    }

    void searchIgnoresCaseAndYo()
    {
        Rig r;
        const qint64 a = r.h->addRecord("voice", "Ёжик пошёл в ТУМАН");
        r.h->addVersion(a, "translate", "The hedgehog went into the fog");
        r.h->addRecord("text", "Совсем другое");
        HistoryModel m(r.h.get());
        m.setSearch("ежик туман");
        QCOMPARE(rows(m), 1);
        m.setSearch("HEDGEHOG");
        QCOMPARE(rows(m), 1);
        m.setSearch("100%_");
        QCOMPARE(rows(m), 0);
        // Tags are searched too.
        const QVariantList tags = r.h->tags();
        r.h->setRecordTags(a, {tags.first().toMap().value("id")});
        m.setSearch(tags.first().toMap().value("name").toString().toUpper());
        QCOMPARE(rows(m), 1);
    }

    void filtersByTypeTagAndDate()
    {
        Rig r;
        const qint64 a = r.h->addRecord("voice", "голос");
        const qint64 b = r.h->addRecord("text", "текст");
        r.h->addVersion(b, "paraphrase", "перефраз");
        HistoryModel m(r.h.get());
        m.setType("voice");
        QCOMPARE(rows(m), 1);
        m.setType("paraphrase");
        QCOMPARE(rows(m), 1);
        QCOMPARE(m.data(m.index(0), HistoryModel::IdRole).toLongLong(), b);
        m.setType("all");
        const qint64 tag = r.h->tags().last().toMap().value("id").toLongLong();
        r.h->setRecordTags(a, {tag});
        m.setTagIds({tag});
        QCOMPARE(rows(m), 1);
        m.clearFilters();
        m.setFrom(QDate::currentDate().addDays(-3));
        m.setTo(QDate::currentDate().addDays(-1));
        QCOMPARE(rows(m), 0);
        m.setTo(QDate::currentDate());
        QCOMPARE(rows(m), 2);
        const QVariantMap counts = r.h->typeCounts();
        QCOMPARE(counts.value("voice").toInt(), 1);
        QCOMPARE(counts.value("paraphrase").toInt(), 1);
    }

    void tagLimits()
    {
        Rig r;
        QCOMPARE(r.h->tags().size(), 5); // Идеи, Промпты, Учёба, Работа, Главное
        QVERIFY(!r.h->createTag(QString(21, 'x'), "red").isEmpty());
        QVERIFY(!r.h->createTag("идеи", "red").isEmpty()); // same name, other case
        for (int i = 0; i < 15; ++i)
            QVERIFY2(r.h->createTag(QStringLiteral("Тег %1").arg(i), "blue").isEmpty(), "up to 20 tags");
        QVERIFY(!r.h->createTag("Лишний", "blue").isEmpty());
        const qint64 id = r.h->addRecord("text", "x");
        QVariantList six;
        for (int i = 0; i < 6; ++i)
            six << r.h->tags().at(i).toMap().value("id");
        QVERIFY(!r.h->setRecordTags(id, six));
        six.removeLast();
        QVERIFY(r.h->setRecordTags(id, six));
        QCOMPARE(r.h->record(id).value("tags").toList().size(), 5);
        r.h->deleteTag(six.first().toLongLong());
        QCOMPARE(r.h->record(id).value("tags").toList().size(), 4);
    }

    void limitAndArchiveExpiry()
    {
        Rig r;
        QSqlDatabase db = r.db.handle();
        db.transaction();
        QSqlQuery q(db);
        q.prepare("INSERT INTO records(source, text, created_at, updated_at, search) VALUES ('text', ?, ?, ?, ?)");
        for (int i = 0; i < History::kLimit + 30; ++i) {
            q.addBindValue(QStringLiteral("запись %1").arg(i));
            q.addBindValue(1'700'000'000 + i);
            q.addBindValue(1'700'000'000 + i);
            q.addBindValue(QStringLiteral("запись %1").arg(i));
            q.exec();
        }
        db.commit();
        // The oldest is a favourite and the next one pinned: they stay.
        r.h->setFavorite(1, true);
        r.h->setPinned(2, true);
        QCOMPARE(r.h->enforceLimits(30), 30);
        QCOMPARE(r.h->activeCount(), History::kLimit);
        QVERIFY(!r.h->record(1).value("archived").toBool());
        QVERIFY(!r.h->record(2).value("archived").toBool());
        QVERIFY(r.h->record(3).value("archived").toBool());
        // Archive older than 30 days goes away for good; "never" keeps it.
        QSqlQuery(db).exec(QStringLiteral("UPDATE records SET archived_at = %1 WHERE id = 3").arg(QDateTime::currentSecsSinceEpoch() - 31 * 86400));
        r.h->enforceLimits(0);
        QVERIFY(!r.h->record(3).isEmpty());
        r.h->enforceLimits(30);
        QVERIFY(r.h->record(3).isEmpty());
        QCOMPARE(r.h->archiveCount(), 29);
    }

    void tenThousandRecordsStayFast()
    {
        Rig r;
        QSqlDatabase db = r.db.handle();
        db.transaction();
        QSqlQuery q(db);
        q.prepare("INSERT INTO records(source, text, created_at, updated_at, search) VALUES ('voice', ?, ?, ?, ?)");
        const QString body = QStringLiteral("Завтра в десять утра встреча с командой по запуску, нужно подготовить список задач на неделю. ");
        for (int i = 0; i < History::kLimit; ++i) {
            const QString t = body.repeated(4) + QString::number(i);
            q.addBindValue(t);
            q.addBindValue(1'700'000'000 + i);
            q.addBindValue(1'700'000'000 + i);
            q.addBindValue(History::fold(t));
            q.exec();
        }
        db.commit();
        HistoryModel m(r.h.get());
        m.reload();
        QCOMPARE(m.rowCount(), History::kLimit);
        const qint64 openMs = m.lastReloadMs();
        m.setSearch("ЗАДАЧ 9999");
        m.reload();
        QCOMPARE(m.rowCount(), 1);
        const qint64 searchMs = m.lastReloadMs();
        qInfo("10 000 records: list %lld ms, search %lld ms", openMs, searchMs);
        // Generous limits for slow build machines; on a desktop both are far lower.
        QVERIFY2(openMs < 1500, qPrintable(QString::number(openMs)));
        QVERIFY2(searchMs < 1500, qPrintable(QString::number(searchMs)));
    }

    void backupRoundTrip()
    {
        Rig r;
        const qint64 a = r.h->addRecord("voice", "запись", "ru", 1200);
        r.h->addVersion(a, "translate", "record", {{"target", "en"}});
        r.h->setFavorite(a, true);
        r.h->createTag("Мой", "pink");
        r.h->setRecordTags(a, {r.h->tags().last().toMap().value("id")});
        const qint64 b = r.h->addRecord("text", "в архиве");
        r.h->archiveRecord(b);
        const QString file = r.dir.filePath("backup.json");
        QVERIFY(r.h->exportJson(file));

        Rig other;
        other.h->addRecord("text", "будет заменено");
        const QString keep = other.dir.filePath("before-restore.json");
        QCOMPARE(other.h->importJson(file, keep), QString());
        QVERIFY(QFile::exists(keep));
        QCOMPARE(other.h->activeCount(), 1);
        QCOMPARE(other.h->archiveCount(), 1);
        HistoryModel m(other.h.get());
        m.setSearch("мой");
        QCOMPARE(rows(m), 1);
        const QVariantMap rec = other.h->record(m.data(m.index(0), HistoryModel::IdRole).toLongLong());
        QVERIFY(rec.value("favorite").toBool());
        QCOMPARE(rec.value("durationMs").toLongLong(), 1200);
        QCOMPARE(rec.value("versions").toList().size(), 1);
        QCOMPARE(rec.value("tags").toList().first().toMap().value("name").toString(), QString("Мой"));
        QVERIFY(!other.h->importJson(r.dir.filePath("missing.json"), {}).isEmpty());
    }
};

QTEST_GUILESS_MAIN(TstHistory)
#include "tst_history.moc"
