#include "platform/Hotkeys.h"

#include <QHash>
#include <QMetaObject>

#include <atomic>
#include <future>
#include <mutex>
#include <thread>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

// Windows: low-level keyboard and mouse hooks. RegisterHotKey reports only the press, and
// "hold to record" needs the release too (SPEC 2). The hooks run on the GUI thread's message loop,
// must answer quickly, and swallow the bound key so it does not reach the focused program.
namespace {

struct Binding {
    QString action;
    UINT vk = 0;
    int mouse = 0;
    bool ctrl = false, shift = false, alt = false, win = false;
    bool down = false;
};

UINT vkFromQt(int key)
{
    if (key >= Qt::Key_F1 && key <= Qt::Key_F24)
        return VK_F1 + UINT(key - Qt::Key_F1);
    if ((key >= Qt::Key_A && key <= Qt::Key_Z) || (key >= Qt::Key_0 && key <= Qt::Key_9))
        return UINT(key);
    static const QHash<int, UINT> map{
        {Qt::Key_Space, VK_SPACE}, {Qt::Key_Return, VK_RETURN}, {Qt::Key_Enter, VK_RETURN}, {Qt::Key_Tab, VK_TAB},
        {Qt::Key_Escape, VK_ESCAPE}, {Qt::Key_Backspace, VK_BACK}, {Qt::Key_Insert, VK_INSERT}, {Qt::Key_Delete, VK_DELETE},
        {Qt::Key_Home, VK_HOME}, {Qt::Key_End, VK_END}, {Qt::Key_PageUp, VK_PRIOR}, {Qt::Key_PageDown, VK_NEXT},
        {Qt::Key_Left, VK_LEFT}, {Qt::Key_Right, VK_RIGHT}, {Qt::Key_Up, VK_UP}, {Qt::Key_Down, VK_DOWN},
        {Qt::Key_Pause, VK_PAUSE}, {Qt::Key_ScrollLock, VK_SCROLL}, {Qt::Key_Print, VK_SNAPSHOT},
        {Qt::Key_Menu, VK_APPS}, {Qt::Key_MediaPlay, VK_MEDIA_PLAY_PAUSE}, {Qt::Key_MediaTogglePlayPause, VK_MEDIA_PLAY_PAUSE},
    };
    if (auto it = map.constFind(key); it != map.constEnd())
        return it.value();
    // Punctuation: ask the current layout.
    if (key >= 0x20 && key < 0x7f) {
        const SHORT r = VkKeyScanW(WCHAR(key));
        if (r != -1)
            return UINT(r & 0xff);
    }
    return 0;
}

bool isModifierVk(DWORD vk)
{
    switch (vk) {
    case VK_SHIFT: case VK_LSHIFT: case VK_RSHIFT:
    case VK_CONTROL: case VK_LCONTROL: case VK_RCONTROL:
    case VK_MENU: case VK_LMENU: case VK_RMENU:
    case VK_LWIN: case VK_RWIN:
        return true;
    default:
        return false;
    }
}

bool held(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }

// Windows hands every key and mouse event in the system to the low-level hooks and waits for the
// answer. The hooks therefore live on their own thread with nothing else to do: a busy GUI thread
// (rendering, animations) would delay all typing on the computer and can break system shortcuts
// such as Alt+Shift for the keyboard layout. Bindings are read under a mutex; actions go to the
// GUI thread as queued calls.
class WinHotkeys;
std::mutex g_mutex;
QList<Binding> g_bindings;       // guarded by g_mutex
std::atomic<bool> g_paused{false};
WinHotkeys *g_self = nullptr;    // set before the thread starts, cleared after it ends

class WinHotkeys final : public Hotkeys
{
    Q_OBJECT
public:
    explicit WinHotkeys(QObject *parent)
        : Hotkeys(parent)
    {
        g_self = this;
        std::promise<bool> ready;
        auto ok = ready.get_future();
        m_thread = std::thread([this, &ready] {
            m_threadId = GetCurrentThreadId();
            HINSTANCE inst = GetModuleHandleW(nullptr);
            HHOOK kb = SetWindowsHookExW(WH_KEYBOARD_LL, &WinHotkeys::kbProc, inst, 0);
            HHOOK ms = SetWindowsHookExW(WH_MOUSE_LL, &WinHotkeys::msProc, inst, 0);
            ready.set_value(kb != nullptr);
            MSG msg;
            while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            if (kb) UnhookWindowsHookEx(kb);
            if (ms) UnhookWindowsHookEx(ms);
        });
        if (ok.get())
            setAvailable(true);
        else
            setAvailable(false, tr("Windows did not allow the keyboard hook."));
    }
    ~WinHotkeys() override
    {
        if (m_thread.joinable()) {
            PostThreadMessageW(m_threadId, WM_QUIT, 0, 0);
            m_thread.join();
        }
        g_self = nullptr;
    }

    QString backend() const override { return QStringLiteral("windows"); }
    bool mouseButtons() const override { return true; }

    void bind(const Bindings &b) override
    {
        releaseAll();
        QList<Binding> list;
        for (auto it = b.begin(); it != b.end(); ++it) {
            const hotkey::Parsed p = hotkey::parse(it.value());
            if (!p.valid)
                continue;
            Binding x;
            x.action = it.key();
            x.vk = p.qtKey ? vkFromQt(p.qtKey) : 0;
            x.mouse = p.mouse;
            x.ctrl = p.ctrl; x.shift = p.shift; x.alt = p.alt; x.win = p.meta;
            if (x.vk || x.mouse)
                list.append(x);
        }
        std::lock_guard lock(g_mutex);
        g_bindings = list;
    }

    void setPaused(bool paused) override
    {
        if (paused)
            releaseAll();
        g_paused = paused;
        Hotkeys::setPaused(paused);
    }

private:
    void releaseAll()
    {
        QStringList up;
        {
            std::lock_guard lock(g_mutex);
            for (Binding &b : g_bindings)
                if (b.down) {
                    b.down = false;
                    up << b.action;
                }
        }
        for (const QString &a : std::as_const(up))
            emit released(a);
    }

    static bool modsMatch(const Binding &b)
    {
        return b.ctrl == held(VK_CONTROL) && b.shift == held(VK_SHIFT) && b.alt == held(VK_MENU)
            && b.win == (held(VK_LWIN) || held(VK_RWIN));
    }

    static void post(const QString &action, bool down)
    {
        if (WinHotkeys *self = g_self)
            QMetaObject::invokeMethod(self, [self, action, down] {
                if (down) emit self->pressed(action); else emit self->released(action);
            }, Qt::QueuedConnection);
    }

    // Runs on the hook thread. Returns true to swallow the event.
    static bool onInput(UINT vk, int mouse, bool down)
    {
        if (g_paused)
            return false;
        std::lock_guard lock(g_mutex);
        for (Binding &b : g_bindings) {
            const bool match = mouse ? b.mouse == mouse : (b.vk && b.vk == vk);
            if (!match)
                continue;
            if (down) {
                if (b.down)
                    return true; // auto-repeat
                if (!modsMatch(b))
                    continue;
                b.down = true;
                post(b.action, true);
                return true;
            }
            if (b.down) {
                b.down = false;
                post(b.action, false);
                return true;
            }
        }
        // Letting go of a modifier ends a held combination too, so "hold" never sticks.
        if (!down && isModifierVk(vk))
            for (Binding &b : g_bindings)
                if (b.down && b.vk && (b.ctrl || b.shift || b.alt || b.win) && !modsMatch(b)) {
                    b.down = false;
                    post(b.action, false);
                }
        return false;
    }

    static LRESULT CALLBACK kbProc(int code, WPARAM w, LPARAM l)
    {
        if (code == HC_ACTION) {
            const auto *k = reinterpret_cast<const KBDLLHOOKSTRUCT *>(l);
            // Keys we type into other programs ourselves would come back here; ignore injected ones.
            if (!(k->flags & LLKHF_INJECTED)) {
                const bool down = w == WM_KEYDOWN || w == WM_SYSKEYDOWN;
                const bool up = w == WM_KEYUP || w == WM_SYSKEYUP;
                if ((down || up) && onInput(k->vkCode, 0, down))
                    return 1;
            }
        }
        return CallNextHookEx(nullptr, code, w, l);
    }

    static LRESULT CALLBACK msProc(int code, WPARAM w, LPARAM l)
    {
        if (code == HC_ACTION) {
            const auto *m = reinterpret_cast<const MSLLHOOKSTRUCT *>(l);
            int button = 0;
            bool down = false;
            switch (w) {
            case WM_XBUTTONDOWN: case WM_XBUTTONUP:
                button = HIWORD(m->mouseData) == XBUTTON1 ? 4 : 5;
                down = w == WM_XBUTTONDOWN;
                break;
            case WM_MBUTTONDOWN: case WM_MBUTTONUP:
                button = 3;
                down = w == WM_MBUTTONDOWN;
                break;
            default:
                break;
            }
            // Only the bound mouse buttons cost a lock; plain moves pass straight on.
            if (button && !(m->flags & LLMHF_INJECTED) && onInput(0, button, down))
                return 1;
        }
        return CallNextHookEx(nullptr, code, w, l);
    }

    std::thread m_thread;
    DWORD m_threadId = 0;
};

} // namespace

Hotkeys *Hotkeys::create(QObject *parent)
{
    return new WinHotkeys(parent);
}

#include "HotkeysWin.moc"
