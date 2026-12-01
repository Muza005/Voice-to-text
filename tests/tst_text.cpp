#include "FakeOpenAi.h"
#include "infra/TextClient.h"
#include "text/TextJob.h"
#include "text/TextTools.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

namespace {
QByteArray answer(const QString &text, int in = 100, int out = 50)
{
    QJsonObject msg{{"type", "message"},
                    {"content", QJsonArray{QJsonObject{{"type", "output_text"}, {"text", text}}}}};
    return QJsonDocument(QJsonObject{{"status", "completed"},
                                     {"output", QJsonArray{QJsonObject{{"type", "reasoning"}}, msg}},
                                     {"usage", QJsonObject{{"input_tokens", in}, {"output_tokens", out}}}})
        .toJson(QJsonDocument::Compact);
}
QJsonObject bodyOf(const QByteArray &request)
{
    return QJsonDocument::fromJson(request.mid(request.indexOf("\r\n\r\n") + 4)).object();
}
QString paragraphText(int paragraphs, int words)
{
    QStringList ps;
    for (int p = 0; p < paragraphs; ++p) {
        QStringList w;
        for (int i = 0; i < words; ++i)
            w << QStringLiteral("слово%1").arg(i % 7);
        ps << w.join(' ') + QStringLiteral(".");
    }
    return ps.join(QStringLiteral("\n\n"));
}
} // namespace

class TstText : public QObject
{
    Q_OBJECT
private slots:
    void shortTextIsOnePart()
    {
        QCOMPARE(text::split("Привет").size(), 1);
        QCOMPARE(text::split(QString(6000, 'a')).size(), 1);
    }

    void longTextSplitsAtParagraphs()
    {
        const QString t = paragraphText(40, 60); // about 30 000 characters
        const QStringList parts = text::split(t);
        QVERIFY(parts.size() >= 5);
        QCOMPARE(parts.join(QString()), t); // nothing lost or doubled
        for (int i = 0; i < parts.size(); ++i) {
            QVERIFY2(parts[i].size() <= 5600, qPrintable(QString::number(parts[i].size())));
            if (i < parts.size() - 1)
                QVERIFY2(parts[i].endsWith("\n\n"), "a part ends at a paragraph break");
        }
        // No tiny last part.
        QVERIFY(parts.last().size() > 1500);
    }

    void longParagraphSplitsAtSentencesOrWords()
    {
        QString t;
        for (int i = 0; i < 400; ++i)
            t += QStringLiteral("Это предложение номер %1 в одном большом абзаце. ").arg(i);
        const QStringList parts = text::split(t);
        QVERIFY(parts.size() >= 3);
        QCOMPARE(parts.join(QString()), t);
        for (int i = 0; i < parts.size() - 1; ++i)
            QVERIFY2(parts[i].endsWith(". "), qPrintable(parts[i].right(20)));
        const QString noSpaces(20000, 'x');
        QCOMPARE(text::split(noSpaces).join(QString()), noSpaces);
    }

    void detectsLanguage()
    {
        QCOMPARE(text::detectLanguage("Завтра в десять утра встреча с командой"), QString("ru"));
        QCOMPARE(text::detectLanguage("Tomorrow at ten we have a launch meeting"), QString("en"));
        QCOMPARE(text::detectLanguage("Yarın sabah saat onda ekiple toplantı var"), QString("tr"));
        QCOMPARE(text::detectLanguage("Ertaga soat oʻnda jamoa bilan uchrashuv bor, roʻyxat kerak"), QString("uz"));
        QCOMPARE(text::detectLanguage("Эртага соат ўнда жамоа билан учрашув бор. Ҳафталик вазифалар"), QString("uz"));
        QCOMPARE(text::detectLanguage("12 34"), QString());
        QCOMPARE(text::detectScript("Эртага соат"), QString("cyrillic"));
        QCOMPARE(text::detectScript("Ertaga soat"), QString("latin"));
    }

    void instructionsAreShortAndSpecific()
    {
        text::Request r;
        r.mode = "paraphrase";
        r.lengthPercent = 60;
        r.strength = "light";
        const QString p = text::instructions(r, 1000);
        QVERIFY(p.contains("60%"));
        QVERIFY(p.contains("600 characters"));
        QVERIFY(p.contains("synonyms"));
        r.autoLength = true;
        QVERIFY(text::instructions(r, 1000).contains("length that suits"));
        r = {};
        r.mode = "translate";
        r.target = "uz";
        r.script = "cyrillic";
        QVERIFY(text::instructions(r, 100).contains("Cyrillic"));
        r.mode = "fix";
        const QString f = text::instructions(r, 100, "конец прошлой части");
        QVERIFY(f.contains("конец прошлой части"));
        // B-007: fixing includes sentence-initial capitals, without license to change words.
        QVERIFY(f.contains("capitalization"));
        QVERIFY(f.contains("start every sentence with a capital letter"));
        QVERIFY(f.contains("keep the words"));
        // Paid with every request: keep them short (about 120 tokens at most).
        QVERIFY2(f.size() < 600, qPrintable(QString::number(f.size())));
        QCOMPARE(text::modelFor("translate"), QString("gpt-6.1-terra"));
        QCOMPARE(text::modelFor("fix"), QString("gpt-6-luna"));
        QVERIFY(std::abs(text::cost("gpt-6-luna", 1'000'000, 1'000'000) - 0.60) < 1e-9);
    }

    void parsesResponses()
    {
        const auto r = TextClient::parse(answer("Готово", 12, 3));
        QCOMPARE(r.outcome, KeyChecker::Valid);
        QCOMPARE(r.text, QString("Готово"));
        QCOMPARE(r.inputTokens, 12);
        QCOMPARE(r.outputTokens, 3);
        QCOMPARE(TextClient::parse("{}").outcome, KeyChecker::Failed);
    }

    void runsPartsSideBySideAndKeepsOrder()
    {
        FakeOpenAi api;
        api.delayMs = 150;
        // Echo each part back marked, so the order can be checked.
        api.responder = [](const QByteArray &req) {
            const QString in = bodyOf(req).value("input").toString();
            return FakeOpenAi::Reply{200, answer("<" + in.left(8) + ">")};
        };
        TextJob job([] { return QStringLiteral("sk-test"); });
        job.setBaseUrl(api.url());
        double spent = 0;
        job.setUsageSink([&](const QString &, const QString &, double, double c) { spent += c; });
        QSignalSpy fin(&job, &TextJob::finished);
        const QString t = paragraphText(40, 60);
        const QStringList parts = text::split(t);
        QVERIFY(job.run(t, {{"mode", "fix"}}));
        QVERIFY(job.busy());
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(api.requests.size(), parts.size());
        QCOMPARE(api.maxOpen, TextJob::kParallel);
        QString expected;
        for (const QString &p : parts)
            expected += "<" + p.trimmed().left(8) + ">" + (p.endsWith("\n\n") ? "\n\n" : "");
        QCOMPARE(fin[0][0].toString(), expected.trimmed());
        QVERIFY(spent > 0);
        QVERIFY(!job.busy());
        // The model, plain input, no storing at OpenAI, and the previous part as context.
        int withContext = 0;
        for (const QByteArray &req : api.requests) {
            const QJsonObject b = bodyOf(req);
            QCOMPARE(b.value("model").toString(), QString("gpt-6-luna"));
            QCOMPARE(b.value("store").toBool(true), false);
            withContext += b.value("instructions").toString().contains("ended with");
        }
        QCOMPARE(withContext, int(parts.size()) - 1); // every part but the first
    }

    void retriesThenReportsOffline()
    {
        FakeOpenAi api;
        api.close();
        TextJob job([] { return QStringLiteral("k"); });
        job.setBaseUrl(api.url());
        job.setRetryDelays({20, 20});
        QVERIFY(job.run("Текст", {{"mode", "fix"}}));
        QTRY_COMPARE_WITH_TIMEOUT(job.problem(), TextJob::Offline, 30000);
        QVERIFY(!job.busy());
    }

    void reasoningOptionFallsBack()
    {
        FakeOpenAi api;
        api.script = {{400, R"({"error":{"message":"Unsupported parameter: reasoning.effort"}})"}, {200, answer("ok")}};
        TextJob job([] { return QStringLiteral("k"); });
        job.setBaseUrl(api.url());
        QSignalSpy fin(&job, &TextJob::finished);
        QVERIFY(job.run("Текст", {{"mode", "translate"}, {"target", "en"}}));
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(api.requests.size(), 2);
        QVERIFY(bodyOf(api.requests[0]).contains("reasoning"));
        QVERIFY(!bodyOf(api.requests[1]).contains("reasoning"));
        QCOMPARE(bodyOf(api.requests[1]).value("model").toString(), QString("gpt-6.1-terra"));
    }

    void refusesWithoutKeyOrTooLong()
    {
        TextJob job([] { return QString(); });
        QVERIFY(!job.run("x", {}));
        QCOMPARE(job.problem(), TextJob::NoKey);
        TextJob job2([] { return QStringLiteral("k"); });
        QVERIFY(!job2.run(QString(100001, 'a'), {}));
        QCOMPARE(job2.problem(), TextJob::TooLong);
    }

    void badKeyIsNotRetried()
    {
        FakeOpenAi api;
        api.script = {{401, R"({"error":{"code":"invalid_api_key"}})"}};
        TextJob job([] { return QStringLiteral("k"); });
        job.setBaseUrl(api.url());
        QVERIFY(job.run("Текст", {{"mode", "fix"}}));
        QTRY_COMPARE_WITH_TIMEOUT(job.problem(), TextJob::BadKey, 30000);
        QCOMPARE(api.requests.size(), 1);
    }
};

QTEST_GUILESS_MAIN(TstText)
#include "tst_text.moc"
