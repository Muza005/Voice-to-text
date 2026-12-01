#include "audio/MicCapture.h"
#include "dictation/ChunkStore.h"
#include "dictation/Dictation.h"
#include "FakeOpenAi.h"

#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>

#include <cmath>

namespace {
// Pushes synthetic speech when asked; the test drives time.
class FakeInput : public AudioInput
{
public:
    using AudioInput::AudioInput;
    bool start() override { return ok; }
    void stop() override {}
    void speak(int ms, float amp = 0.3f)
    {
        QVector<float> s(16 * ms);
        for (int i = 0; i < s.size(); ++i)
            s[i] = amp * std::sin(float(i) * 0.17f);
        emit samples(s);
    }
    bool ok = true;
};

struct Rig {
    QTemporaryDir dir;
    ChunkStore store{dir.filePath("pending")};
    FakeOpenAi api;
    QString key = QStringLiteral("sk-test");
    Dictation d{&store, [this] { return key; }};
    FakeInput *input = nullptr;
    Dictation::Config cfg;

    Rig()
    {
        cfg.chunkMs = 3000;
        d.transcriber()->setBaseUrl(api.url());
        d.setRetryDelays({50, 50});
        d.setInputFactory([this] { input = new FakeInput; return input; });
        d.setConfigProvider([this] { return cfg; });
    }
};
} // namespace

class TstDictation : public QObject
{
    Q_OBJECT
private slots:
    void chunkStoreRoundTrip()
    {
        QTemporaryDir dir;
        ChunkStore st(dir.filePath("p"));
        auto s = st.create("ru");
        QVERIFY(s.valid());
        QVERIFY(st.addChunk(s, "abc", 1000));
        QVERIFY(st.addChunk(s, "def", 2000));
        QCOMPARE(st.readChunk(s, 1), QByteArray("def"));
        QVERIFY(st.setText(s, 0, " first "));
        QVERIFY(!QFile::exists(s.dir + "/0001.ogg"));
        st.appendLive(s, {0.5f, -0.5f});
        st.appendLive(s, {0.25f});
        const auto again = st.load(s.id);
        QCOMPARE(again.language, QString("ru"));
        QCOMPARE(again.chunks.size(), 2);
        QVERIFY(again.chunks[0].done);
        QVERIFY(!again.chunks[1].done);
        QCOMPARE(again.durationMs(), qint64(3000));
        QCOMPARE(again.text(), QString("first"));
        const auto live = st.readLive(again);
        QCOMPARE(live.size(), 3);
        QVERIFY(std::abs(live[2] - 0.25f) < 0.001f);
        QCOMPARE(st.pending().size(), 1);
        st.remove(again);
        QCOMPARE(st.pending().size(), 0);
    }

    void recordsInPartsAndJoinsText()
    {
        Rig r;
        r.api.script = {{200, R"({"text":"one"})"}, {200, R"({"text":"two"})"}, {200, R"({"text":"three"})"}};
        QSignalSpy fin(&r.d, &Dictation::finished);
        QVERIFY(r.d.start("hotkey"));
        QCOMPARE(r.d.state(), Dictation::Recording);
        // 12 s of even speech with a 3 s part length: with no pause to find, each cut lands at the
        // far end of the search window (5 s), so two cuts while recording and one at stop.
        for (int i = 0; i < 120; ++i)
            r.input->speak(100);
        QCOMPARE(r.d.chunks().size(), 2);
        QTRY_VERIFY_WITH_TIMEOUT(r.api.requests.size() >= 1, 30000);
        r.d.stop();
        QCOMPARE(r.d.state(), Dictation::Finishing);
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(fin[0][0].toString(), QString("one two three"));
        QCOMPARE(fin[0][1].toString(), QString("hotkey"));
        QCOMPARE(r.d.state(), Dictation::Idle);
        QCOMPARE(r.api.requests.size(), 3);
        // Second part carries the first one's text as prompt; the audio is Ogg.
        QVERIFY(r.api.requests[1].contains("name=\"prompt\"\r\n\r\none"));
        QVERIFY(r.api.requests[0].contains("OggS"));
        QVERIFY(r.api.requests[0].contains("gpt-transcribe"));
        QCOMPARE(r.store.pending().size(), 0); // delivered: nothing left on disk
    }

    void silenceIsNotSentAndReportsNoSpeech()
    {
        // B-011: 8 s of near silence used to come back as "Цепи.".
        Rig r;
        r.api.script = {{200, R"({"text":"Цепи."})"}};
        QSignalSpy fin(&r.d, &Dictation::finished);
        QSignalSpy none(&r.d, &Dictation::noSpeech);
        QVERIFY(r.d.start("window"));
        for (int i = 0; i < 80; ++i)
            r.input->speak(100, 0.001f);
        r.d.stop();
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(fin[0][0].toString(), QString());
        QCOMPARE(none.size(), 1);
        QCOMPARE(none[0][0].toString(), QString("window"));
        QCOMPARE(r.api.requests.size(), 0); // nothing sent, nothing paid
        QCOMPARE(r.d.lastDurationMs(), qint64(8000));
        QCOMPARE(r.store.pending().size(), 0);
    }

    void silentPartsAreSkippedButSpeechIsKept()
    {
        Rig r;
        r.api.script = {{200, R"({"text":"hello"})"}};
        QSignalSpy fin(&r.d, &Dictation::finished);
        QSignalSpy none(&r.d, &Dictation::noSpeech);
        QVERIFY(r.d.start());
        for (int i = 0; i < 60; ++i)
            r.input->speak(100, 0.f); // 6 s of silence: becomes a part that is not sent
        QCOMPARE(r.d.chunks().size(), 1);
        for (int i = 0; i < 20; ++i)
            r.input->speak(100);      // then 2 s of speech
        r.d.stop();
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(fin[0][0].toString(), QString("hello"));
        QCOMPARE(none.size(), 0);
        QCOMPARE(r.api.requests.size(), 1);
    }

    void knownSilencePhrasesOnWeakAudioAreDropped()
    {
        QVERIFY(Dictation::isSilenceHallucination("Продолжение следует..."));
        QVERIFY(Dictation::isSilenceHallucination(" Thanks for watching! "));
        QVERIFY(Dictation::isSilenceHallucination("Субтитры сделал DimaTorzok"));
        QVERIFY(Dictation::isSilenceHallucination("..."));
        QVERIFY(!Dictation::isSilenceHallucination("Продолжение следует завтра утром"));
        QVERIFY(!Dictation::isSilenceHallucination("Привет"));
        QVERIFY(!Dictation::isSilenceHallucination("Цепи."));

        // 0.3 s of speech in a quiet part: a known phrase is dropped, a real word is kept.
        for (const auto &[reply, want] : {std::pair{QByteArray(R"({"text":"Продолжение следует..."})"), QString()},
                                          std::pair{QByteArray(R"({"text":"Да."})"), QString("Да.")}}) {
            Rig r;
            r.api.script = {{200, reply}};
            QSignalSpy fin(&r.d, &Dictation::finished);
            QVERIFY(r.d.start());
            for (int i = 0; i < 10; ++i)
                r.input->speak(100, 0.f);
            r.input->speak(300);
            for (int i = 0; i < 10; ++i)
                r.input->speak(100, 0.f);
            r.d.stop();
            QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
            QCOMPARE(fin[0][0].toString(), want);
            QCOMPARE(r.api.requests.size(), 1);
        }
    }

    void stopsAtFifteenMinutes()
    {
        Rig r;
        r.cfg.chunkMs = 300000;
        QSignalSpy stopped(&r.d, &Dictation::stopped);
        QVERIFY(r.d.start());
        for (int i = 0; i < 15 * 60 + 5; ++i)
            r.input->speak(1000, 0.05f); // loud enough to count as speech, so parts are sent and the session stays open
        QCOMPARE(stopped.size(), 1);
        QCOMPARE(r.d.elapsedMs(), Dictation::kLimitMs);
        // Every part stays within the set length plus the search window, and together they are 15:00.
        const QVariantList parts = r.d.chunks();
        QVERIFY(parts.size() >= 3 && parts.size() <= 4);
        qint64 prev = 0;
        for (const QVariant &p : parts) {
            const qint64 end = p.toMap().value("endMs").toLongLong();
            QVERIFY(end - prev <= 302000);
            prev = end;
        }
        QCOMPARE(prev, Dictation::kLimitMs);
        r.d.cancel();
    }

    void retriesNetworkTroubleThenParks()
    {
        Rig r;
        r.api.close(); // nobody listens: connection refused
        QSignalSpy fin(&r.d, &Dictation::finished);
        QVERIFY(r.d.start());
        r.input->speak(1000);
        r.d.stop();
        QTRY_COMPARE_WITH_TIMEOUT(r.d.state(), Dictation::Idle, 30000);
        QCOMPARE(fin.size(), 0);
        QCOMPARE(r.d.problem(), Dictation::Offline);
        QCOMPARE(r.d.pendingSessions().size(), 1); // kept for later
    }

    void badKeyStopsWithoutRetry()
    {
        Rig r;
        r.api.script = {{401, R"({"error":{"code":"invalid_api_key"}})"}};
        QVERIFY(r.d.start());
        r.input->speak(1000);
        r.d.stop();
        QTRY_COMPARE_WITH_TIMEOUT(r.d.problem(), Dictation::BadKey, 30000);
        QCOMPARE(r.api.requests.size(), 1);
    }

    void noKeyRefusesToStart()
    {
        Rig r;
        r.key.clear();
        QVERIFY(!r.d.start());
        QCOMPARE(r.d.problem(), Dictation::NoKey);
    }

    void recoversAfterCrash()
    {
        QTemporaryDir dir;
        FakeOpenAi api;
        api.script = {{200, R"({"text":"saved"})"}, {200, R"({"text":"tail"})"}};
        QString id;
        {
            // "Crash": the Dictation object goes away mid-recording without stop().
            ChunkStore store(dir.filePath("pending"));
            Dictation d(&store, [] { return QStringLiteral("k"); });
            FakeInput *in = nullptr;
            d.setInputFactory([&] { in = new FakeInput; return in; });
            d.setConfigProvider([] { Dictation::Config c; c.chunkMs = 3000; return c; });
            d.transcriber()->setBaseUrl(QUrl("http://127.0.0.1:1")); // first part cannot be sent
            d.setRetryDelays({});
            QVERIFY(d.start());
            for (int i = 0; i < 60; ++i)
                in->speak(100); // 6 s: one part cut, the rest is live
            QTest::qWait(1200);  // live.pcm flush
            in->speak(100);
            id = store.pending().first().id;
        }
        ChunkStore store(dir.filePath("pending"));
        Dictation d(&store, [] { return QStringLiteral("k"); });
        d.transcriber()->setBaseUrl(api.url());
        d.scanPending();
        QCOMPARE(d.pendingSessions().size(), 1);
        QVERIFY(d.pendingSessions().first().toMap().value("durationMs").toLongLong() > 4000);
        QSignalSpy fin(&d, &Dictation::finished);
        QVERIFY(d.recognizePending(id));
        QTRY_COMPARE_WITH_TIMEOUT(fin.size(), 1, 30000);
        QCOMPARE(fin[0][0].toString(), QString("saved tail"));
        QCOMPARE(fin[0][1].toString(), QString("recovery"));
        QCOMPARE(store.pending().size(), 0);
    }

    void deletePendingRemovesFiles()
    {
        Rig r;
        auto s = r.store.create("");
        r.store.addChunk(s, "x", 1000);
        r.d.scanPending();
        QCOMPARE(r.d.pendingSessions().size(), 1);
        r.d.deletePending(s.id);
        QCOMPARE(r.store.pending().size(), 0);
    }
};

QTEST_GUILESS_MAIN(TstDictation)
#include "tst_dictation.moc"
