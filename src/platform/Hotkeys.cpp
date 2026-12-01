#include "platform/Hotkeys.h"

#include <QKeySequence>

void Hotkeys::setAvailable(bool ok, const QString &problem)
{
    if (m_available == ok && m_problem == problem)
        return;
    m_available = ok;
    m_problem = problem;
    emit availabilityChanged();
}

QString Hotkeys::keyText(int qtKey, int modifiers) const
{
    return hotkey::fromKeyEvent(qtKey, modifiers);
}

bool Hotkeys::sameKey(const QString &a, const QString &b) const
{
    return hotkey::same(a, b);
}

namespace hotkey {

Parsed parse(const QString &text)
{
    Parsed p;
    const QString t = text.trimmed();
    if (t.isEmpty())
        return p;
    const QStringList parts = t.split(QLatin1Char('+'), Qt::SkipEmptyParts);
    for (int i = 0; i < parts.size(); ++i) {
        const QString part = parts[i].trimmed();
        const QString low = part.toLower();
        const bool last = i == parts.size() - 1;
        if (!last) {
            if (low == QLatin1String("ctrl") || low == QLatin1String("control")) p.ctrl = true;
            else if (low == QLatin1String("shift")) p.shift = true;
            else if (low == QLatin1String("alt")) p.alt = true;
            else if (low == QLatin1String("meta") || low == QLatin1String("win") || low == QLatin1String("super")) p.meta = true;
            else return {};
            continue;
        }
        if (low == QLatin1String("mouse4")) p.mouse = 4;
        else if (low == QLatin1String("mouse5")) p.mouse = 5;
        else if (low == QLatin1String("mousemiddle")) p.mouse = 3;
        else {
            const QKeySequence seq = QKeySequence::fromString(part, QKeySequence::PortableText);
            if (seq.count() != 1)
                return {};
            const int key = seq[0].key();
            if (key == 0 || key == Qt::Key_unknown || seq[0].keyboardModifiers() != Qt::NoModifier)
                return {};
            p.qtKey = key;
        }
    }
    p.valid = p.qtKey != 0 || p.mouse != 0;
    return p;
}

QString fromKeyEvent(int qtKey, int mods)
{
    switch (qtKey) {
    case Qt::Key_Control: case Qt::Key_Shift: case Qt::Key_Alt: case Qt::Key_Meta:
    case Qt::Key_AltGr: case Qt::Key_Super_L: case Qt::Key_Super_R: case Qt::Key_CapsLock:
    case Qt::Key_NumLock: case Qt::Key_unknown: case 0:
        return {};
    default:
        break;
    }
    const auto m = Qt::KeyboardModifiers(mods) & (Qt::ControlModifier | Qt::ShiftModifier | Qt::AltModifier | Qt::MetaModifier);
    // A plain letter or digit would fire while typing anywhere: require a modifier for those.
    const bool printable = qtKey >= Qt::Key_Space && qtKey <= Qt::Key_AsciiTilde;
    if (printable && !(m & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier)))
        return {};
    return QKeySequence(QKeyCombination(m, Qt::Key(qtKey))).toString(QKeySequence::PortableText);
}

QString toPortalTrigger(const QString &text)
{
    const Parsed p = parse(text);
    if (!p.valid || p.mouse)
        return {};
    QStringList out;
    if (p.ctrl) out << QStringLiteral("CTRL");
    if (p.alt) out << QStringLiteral("ALT");
    if (p.shift) out << QStringLiteral("SHIFT");
    if (p.meta) out << QStringLiteral("LOGO");
    QString key = QKeySequence(p.qtKey).toString(QKeySequence::PortableText);
    // xkb keysym names for the keys whose Qt names differ.
    static const QMap<QString, QString> keysyms{
        {QStringLiteral("Space"), QStringLiteral("space")}, {QStringLiteral("PgUp"), QStringLiteral("Prior")},
        {QStringLiteral("PgDown"), QStringLiteral("Next")}, {QStringLiteral("Ins"), QStringLiteral("Insert")},
        {QStringLiteral("Del"), QStringLiteral("Delete")}, {QStringLiteral("Esc"), QStringLiteral("Escape")},
        {QStringLiteral("Backspace"), QStringLiteral("BackSpace")}, {QStringLiteral("ScrollLock"), QStringLiteral("Scroll_Lock")},
        {QStringLiteral("Print"), QStringLiteral("Print")}, {QStringLiteral("Return"), QStringLiteral("Return")}};
    key = keysyms.value(key, key.size() == 1 ? key.toLower() : key);
    out << key;
    return out.join(QLatin1Char('+'));
}

bool same(const QString &a, const QString &b)
{
    const Parsed x = parse(a), y = parse(b);
    return x.valid && y.valid && x.ctrl == y.ctrl && x.shift == y.shift && x.alt == y.alt && x.meta == y.meta
        && x.qtKey == y.qtKey && x.mouse == y.mouse;
}

} // namespace hotkey
