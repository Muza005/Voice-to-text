#pragma once

#include <QString>
#include <QStringList>

// Pure text helpers for stage 3, tested in tests/tst_text.cpp.
namespace text {

// SPEC 5: up to 6000 characters go in one request; longer text is cut into parts of about
// 4000 at paragraph boundaries (then line, sentence, word), never inside a word.
constexpr int kSingleMax = 6000;
constexpr int kPartTarget = 4000;
QStringList split(const QString &text, int singleMax = kSingleMax, int target = kPartTarget);

// Language of a text by its letters: "ru", "en", "tr", "uz" (Latin or Cyrillic) or "" when unsure.
QString detectLanguage(const QString &text);
// For Uzbek: "cyrillic" or "latin".
QString detectScript(const QString &text);

// Prices per SPEC 3, in US dollars. Approximate: OpenAI does not report money, only usage.
struct Price {
    double inputPerM = 0;
    double outputPerM = 0;
};
Price priceOf(const QString &model);
constexpr double kTranscribePerMinute = 0.0045;
double cost(const QString &model, qint64 inputTokens, qint64 outputTokens);

// The instructions sent with every request. Short on purpose: they are paid for each time.
struct Request {
    QString mode;          // "paraphrase", "translate", "fix"
    int lengthPercent = 100; // paraphrase: 25..175
    bool autoLength = false;
    QString strength;      // paraphrase: "light", "notable", "retell"
    QString target;        // translate: "en", "ru", "tr", "uz"
    QString script;        // translate to uz: "latin" or "cyrillic"
};
QString instructions(const Request &r, int sourceChars, const QString &previousTail = {});
QString modelFor(const QString &mode);

} // namespace text
