#include "optimizer.h"
#include <wincrypt.h>
#include "startup_check.h"
#pragma comment(lib, "crypt32.lib")
#include "error_dialog.h"
#include "gpu.h"
#include "fonts.h"
#include <dwmapi.h>
#include <uxtheme.h>
#include <commdlg.h>
#include <windowsx.h>
#include <richedit.h>

#pragma comment(lib, "uxtheme.lib")

typedef struct {
    wchar_t *key, *text[4];
} Translation;
static Translation texts[256];
static int ntexts;
static void resource_text(HINSTANCE h, int id) {
    HRSRC res = FindResourceW(h, MAKEINTRESOURCEW(id), RT_RCDATA);
    if (!res)
        return;
    const char *p = LockResource(LoadResource(h, res));
    int len = SizeofResource(h, res);
    int n = MultiByteToWideChar(CP_UTF8, 0, p, len, NULL, 0);
    wchar_t *s = calloc(n + 1, sizeof(*s));
    if (!s)
        return;
    MultiByteToWideChar(CP_UTF8, 0, p, len, s, n);
    wchar_t *ctx = NULL;
    for (wchar_t *line = wcstok_s(s, L"\r\n", &ctx); line && ntexts < COUNT(texts);
         line = wcstok_s(NULL, L"\r\n", &ctx)) {
        wchar_t *next = NULL;
        Translation t = {0};
        t.key = wcstok_s(line, L"\t", &next);
        for (int i = 0; i < 4; i++)
            t.text[i] = wcstok_s(NULL, L"\t", &next);
        if (t.text[3])
            texts[ntexts++] = t;
    }
}
const wchar_t *tr(const wchar_t *id) {
    for (int i = 0; i < ntexts; i++)
        if (!wcscmp(texts[i].key, id))
            return texts[i].text[language];
    return id;
}
enum {
    B_THEME = 100,
    B_SCAN,
    B_PREF,
    B_PRIV,
    B_CLIENT,
    B_PREVIEW,
    B_CLEAN,
    B_PLAY,
    B_TRANSLATE,
    B_CACHE,
    B_RAM,
    B_RESTORE,
    B_OPT,
    B_SETUP,
    B_DIAG,
    B_MON,
    B_FOLDER,
    B_KEEP,
    B_WSL,
    B_LESS,
    B_WAIT,
    B_MORE,
    B_CLEAR,
    B_AUTO,
    B_STOP,
    B_COPY,
    B_LOG_MENU,
    B_EXPORT,
    B_LOG_DIR,
    B_LAST
};
typedef struct {
    const wchar_t *key;
    wchar_t icon;
} ButtonSpec;
static const ButtonSpec buttons[] = {{L"theme", 0xe708},
                                     {L"scan", 0xe72c},
                                     {L"prefs", 0xe713},
                                     {L"standard", 0},
                                     {L"client", 0},
                                     {L"cPreview", 0xe721},
                                     {L"cClean", 0xe74d},
                                     {L"cPlay", 0xe768},
                                     {L"screenTranslate", 0xe001},
                                     {L"cacheManager", 0xe8b7},
                                     {L"ramDisk", 0xe950},
                                     {L"cRestore", 0xe777},
                                     {L"cOptimize", 0xe945},
                                     {L"cSetup", 0xe72e},
                                     {L"cRecord", 0xe9f9},
                                     {L"cMonitor", 0xe9d9},
                                     {L"pathMenu", 0xe838},
                                     {L"keep", 0},
                                     {L"wsl", 0},
                                     {L"-", 0},
                                     {L"", 0},
                                     {L"+", 0},
                                     {L"clear", 0},
                                     {L"auto", 0},
                                     {L"stop", 0},
                                     {L"copy", 0xe8c8},
                                     {L"logMenu", 0},
                                     {L"exportLog", 0xe74e},
                                     {L"openLogs", 0xe838}};
_Static_assert(COUNT(buttons) == B_LAST - B_THEME, "Check dashboard button mapping");

static HWND btn[B_LAST - B_THEME], logview;
static HFONT font, captionFont, bold, title, num, smallLaunch, logFont, icons, foxoIconFace, launchFace;
static HBRUSH bgBrush, editBrush;
static COLORREF bg, card, inner, fg, muted, accent;
static MirrorRequest *pendingUpdate;
static BOOL dark, admin, all = MAINLAND, wsl, autoscroll = TRUE, busy, updating;
static int theme = 0, waitSec = 180, minutes = 5, selected = -1, dpi = 96, logTop = 510;
enum { COLUMN_GAP = 9 };
static int columnEdges[5], quickHeadingTop, sectionTop, groupStride, optionsTop;
static BOOL expanded;
static BOOL hasWsl;
static HWND logTip;
static HWND errorWindow;
static const wchar_t *const themeNames[] = {L"system", L"dark", L"light"};
enum { THEME_SYSTEM = 400, THEME_DARK, THEME_LIGHT };
static Job job;
static int priorityIndex = 2, interval = 0;
static BOOL waitExit = FALSE, forceOnce = FALSE;
static Path csvFolder;
static const DWORD priorities[] = {NORMAL_PRIORITY_CLASS, ABOVE_NORMAL_PRIORITY_CLASS, HIGH_PRIORITY_CLASS};
static Clients installed, pending;
static BOOL compatibilityMode;
static const wchar_t launchSettingsKey[] = L"Software\\ExpGiftia\\AzurPromiliaOptimizer\\"
#if MAINLAND
                                           L"CN";
#else
                                           L"International";
#endif
enum { SERVER_CN, SERVER_JP, SERVER_TW, SERVER_KR };
static const wchar_t *const serverKeys[] = {L"CN", L"JP", L"TW", L"KR"};
static BOOL keepLauncher[COUNT(serverKeys)];

static int selected_server(void) {
    if (selected >= 0)
        for (int i = 0; i < COUNT(serverKeys); i++)
            if (!wcscmp(installed.items[selected].key, serverKeys[i]))
                return i;
    return -1;
}
static BOOL cn_only(void) {
    if (selected >= 0)
        return selected_server() == SERVER_CN;
    // No detected path must not turn the restricted CN action into a launch.
    return MAINLAND;
}
static const wchar_t *primary_label(void) { return tr(cn_only() ? L"cnOptimizeOnly" : L"cPlay"); }

static BOOL keep_selected_launcher(void) {
    if (cn_only())
        return TRUE;
    int server = selected_server();
    if (!compatibilityMode)
        return FALSE;
    if (server == SERVER_JP)
        return TRUE;
    return server >= 0 && keepLauncher[server];
}
static const wchar_t *keep_label(void) {
    if (cn_only())
        return tr(L"keep");
    if (!compatibilityMode)
        return tr(L"keepCompatibilityOnly");
    return tr(selected_server() == SERVER_JP ? L"keepLockedJP" : L"keep");
}
static Stats stats, pendingStats;
static BOOL statsOK, computedOK;
static wchar_t status[190], versionLine[220];
static Action active;
static const wchar_t *const actionKey[] = {
    L"scan",        L"preview",    L"clean",        L"play",          L"tune",
    L"optimize",    L"foxo",       L"move",         L"status",       L"install",       L"heal",
    L"uninstall",   L"restoreAll", L"restorePower", L"restoreCache", L"setup",         L"removeSetup",
    L"diagnostics", L"monitor",    L"noWait",       L"detect",       L"restorePreview", L"ramDisk"};
static int px(int x) { return MulDiv(x, dpi, 96); }
static RECT rect(int x, int y, int w, int h) {
    RECT r = {px(x), px(y), px(x + w), px(y + h)};
    return r;
}
static void fill(HDC dc, RECT r, COLORREF color, int rad) {
    if (gpu_fill(dc, r, color, px(rad)))
        return;
    int diameter = min(px(rad), min(r.right - r.left, r.bottom - r.top));
    if (diameter >= 2 && fill_rounded(dc, r, color, diameter))
        return;
    SetDCBrushColor(dc, color);
    SelectObject(dc, GetStockObject(DC_BRUSH));
    SelectObject(dc, GetStockObject(NULL_PEN));
    if (rad)
        RoundRect(dc, r.left, r.top, r.right + 1, r.bottom + 1, px(rad), px(rad));
    else
        FillRect(dc, &r, GetStockObject(DC_BRUSH));
}
static void label(HDC dc, RECT r, const wchar_t *s, HFONT f, COLORREF color, UINT fmt) {
    if (gpu_label(dc, r, s, f, color, DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS | DT_NOPREFIX | fmt))
        return;
    SelectObject(dc, f);
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, color);
    DrawTextW(dc, s, -1, &r, DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS | DT_NOPREFIX | fmt);
}
static HFONT face(const wchar_t *name, int size, int weight) {
    return ui_face(name, size, dpi, weight);
}
static void release_faces(void) {
    HFONT *handles[] = {&font, &captionFont, &bold, &title, &num, &smallLaunch, &logFont, &icons, &foxoIconFace};
    for (int i = 0; i < COUNT(handles); i++)
        if (*handles[i])
            DeleteObject(*handles[i]);
}
static void fonts(void) {
    HFONT old[] = {font, captionFont, bold, title, num, smallLaunch, logFont, icons, foxoIconFace};
    const wchar_t *family = ui_font_family(language, FW_NORMAL);
    const wchar_t *semibold = ui_font_family(language, FW_SEMIBOLD);
    font = face(family, 14, 400);
    captionFont = face(family, language == 0 ? 12 : 13, 400);
    bold = face(semibold, 14, 600);
    title = face(ui_font_family(language, FW_BOLD), 26, 700);
    num = face(semibold, 22, 600);
    smallLaunch = face(semibold, 17, 600);
    launchFace = smallLaunch;
    logFont = face(family, 13, 400);
    icons = face(L"Segoe MDL2 Assets", 16, 400);
    foxoIconFace = foxo_icon_loaded() ? face(L"Azur Foxo Button", 19, 400) : NULL;
    if (logview)
        SendMessageW(logview, WM_SETFONT, (WPARAM)logFont, TRUE);
    if (logTip)
        SendMessageW(logTip, WM_SETFONT, (WPARAM)font, TRUE);
    // Controls can still reference the old fonts until WM_SETFONT returns.
    for (int i = 0; i < COUNT(old); i++)
        if (old[i]) DeleteObject(old[i]);
}
static void colors(void) {
    DWORD light = 1, n = sizeof(light);
    RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                 L"AppsUseLightTheme", RRF_RT_REG_DWORD, NULL, &light, &n);
    dark = theme == 1 || (theme == 0 && !light);
    bg = dark ? RGB(25, 25, 28) : RGB(244, 245, 248);
    card = dark ? RGB(36, 36, 41) : RGB(255, 255, 255);
    inner = dark ? RGB(27, 27, 30) : RGB(248, 249, 251);
    fg = dark ? RGB(244, 244, 248) : RGB(26, 29, 38);
    muted = dark ? RGB(168, 169, 182) : RGB(90, 98, 117);
    accent = RGB(77, 102, 238);
    if (bgBrush)
        DeleteObject(bgBrush);
    if (editBrush)
        DeleteObject(editBrush);
    bgBrush = CreateSolidBrush(bg);
    editBrush = CreateSolidBrush(inner);
    if (logTip) {
        SendMessageW(logTip, TTM_SETTIPBKCOLOR, card, 0);
        SendMessageW(logTip, TTM_SETTIPTEXTCOLOR, fg, 0);
    }
    DwmSetWindowAttribute(mainwin, 20, &dark, sizeof(dark));
    SendMessageW(logview, EM_SETBKGNDCOLOR, 0, inner);
    CHARFORMAT2W cf = {sizeof(cf)};
    cf.dwMask = CFM_COLOR;
    cf.crTextColor = fg;
    SendMessageW(logview, EM_SETCHARFORMAT, SCF_ALL, (LPARAM)&cf);
    RedrawWindow(mainwin, NULL, NULL, RDW_INVALIDATE | RDW_ALLCHILDREN);
    for (HWND w = errorWindow; w && w != mainwin; w = GetWindow(w, GW_OWNER))
        SendMessageW(w, WM_APP + 10, 0, 0);
}
static int width(void) {
    RECT r;
    GetClientRect(mainwin, &r);
    return MulDiv(r.right, 96, dpi);
}
static int height(void) {
    RECT r;
    GetClientRect(mainwin, &r);
    return MulDiv(r.bottom, 96, dpi);
}
static void place(int id, int x, int y, int w, int h) {
    RECT r = rect(x, y, w, h);
    MoveWindow(btn[id - B_THEME], r.left, r.top, r.right - r.left, r.bottom - r.top, TRUE);
}
static int text_width_in_font(const wchar_t *s, HFONT typeface) {
    HDC dc = GetDC(mainwin);
    HGDIOBJ previous = SelectObject(dc, typeface);
    SIZE z;
    GetTextExtentPoint32W(dc, s, (int)wcslen(s), &z);
    SelectObject(dc, previous);
    ReleaseDC(mainwin, dc);
    return (z.cx * 96 + dpi - 1) / dpi;
}
static int text_width(const wchar_t *s) { return text_width_in_font(s, font); }
static int column_width(int i) { return columnEdges[i + 1] - columnEdges[i] - COLUMN_GAP; }
static void layout(void) {
    if (!logview)
        return;
    int W = width(), H = height(), x = W - 20;
    for (int id = B_PRIV; id >= B_THEME; id--) {
        wchar_t caption[90];
        GetWindowTextW(btn[id - B_THEME], caption, 90);
        int w = text_width(caption) + (id == B_PRIV ? 20 : 36);
        place(id, x - w, 24, w, 30);
        x -= w + 5;
    }
    int contentWidth = W - 40;
    int launchWidth = max(245, contentWidth / 3);
    launchFace = text_width_in_font(primary_label(), num) + 43 <= launchWidth ? num : smallLaunch;
    int minLaunchWidth = text_width_in_font(primary_label(), launchFace) + 43;
    launchWidth = max(launchWidth, minLaunchWidth);
    columnEdges[0] = 20;
    for (int i = 1; i <= 4; i++)
        columnEdges[i] = 20 + launchWidth + COLUMN_GAP + MulDiv(i - 1, contentWidth - launchWidth, 3);
    place(B_CLIENT, columnEdges[0], 86, column_width(0), 101);
    BOOL compact = H < 640;
    int launchHeight = compact ? 65 : 80, quickHeight = compact ? 34 : 40;
    int quickY = 197 + launchHeight - quickHeight;
    quickHeadingTop = quickY - (compact ? 18 : 22);
    place(B_PLAY, columnEdges[0], 197, column_width(0), launchHeight);
    sectionTop = compact ? 270 : 287;
    groupStride = compact ? 46 : 59;
    int buttonOffset = compact ? 17 : 21;
    optionsTop = sectionTop + 2 * groupStride + 2;
    const int actions[][4] = {{B_PLAY, B_PREVIEW, B_CLEAN, B_TRANSLATE},
                              {B_CACHE, B_RAM, B_RESTORE, B_OPT},
                              {B_SETUP, B_DIAG, B_MON, B_FOLDER}};
    for (int group = 0; group < 3; group++) {
        int y = group == 0 ? quickY : sectionTop + (group - 1) * groupStride + buttonOffset;
        int buttonHeight = group == 0 ? quickHeight : (compact ? 28 : 34);
        for (int col = group == 0 ? 1 : 0; col < 4; col++)
            place(actions[group][col], columnEdges[col], y, column_width(col), buttonHeight);
    }
    x = 20;
    for (int id = B_KEEP; id <= B_WSL; id++) {
        int w = text_width(id == B_KEEP ? keep_label() : tr(buttons[id - B_THEME].key)) + 50;
        place(id, x, optionsTop, w, 32);
        x += w + 14;
    }
    place(B_LESS, W - 186, optionsTop, 38, 32);
    place(B_WAIT, W - 147, optionsTop, 66, 32);
    place(B_MORE, W - 80, optionsTop, 38, 32);
    logTop = optionsTop + 46;
    int right = W - 34;
    place(B_LOG_MENU, right - 27, logTop + 5, 27, 27);
    right -= 32;
    if (expanded) {
        int width = text_width(tr(L"openLogs")) + 39;
        place(B_LOG_DIR, right - width, logTop + 5, width, 27);
        right -= width + 6;
        width = text_width(tr(L"exportLog")) + 39;
        place(B_EXPORT, right - width, logTop + 5, width, 27);
        right -= width + 6;
    }
    place(B_CLEAR, right - 62, logTop + 5, 62, 27);
    right -= 68;
    place(B_STOP, right - 120, logTop + 5, 120, 27);
    ShowWindow(btn[B_EXPORT - B_THEME], expanded ? SW_SHOW : SW_HIDE);
    ShowWindow(btn[B_LOG_DIR - B_THEME], expanded ? SW_SHOW : SW_HIDE);
    RECT logRect = rect(34, logTop + 38, W - 68, max(26, H - logTop - 93));
    MoveWindow(logview, logRect.left, logRect.top, logRect.right - logRect.left, logRect.bottom - logRect.top, TRUE);
    place(B_COPY, W - 274, H - 37, 90, 27);
    place(B_AUTO, W - 175, H - 37, 155, 27);

    InvalidateRect(mainwin, NULL, FALSE);
}
static void append_log(const wchar_t *s) {
    SYSTEMTIME t;
    GetLocalTime(&t);
    wchar_t line[3100];
    StringCchPrintfW(line, COUNT(line), L"[%02d:%02d:%02d]  %s\r\n", t.wHour, t.wMinute, t.wSecond, s);
    journal_append(line);
    LONG start, end;
    SendMessageW(logview, EM_GETSEL, (WPARAM)&start, (LPARAM)&end);
    POINT point;
    SendMessageW(logview, EM_GETSCROLLPOS, 0, (LPARAM)&point);
    int length = GetWindowTextLengthW(logview);
    if (length > 400000) {
        SendMessageW(logview, EM_SETSEL, 0, 50000);
        SendMessageW(logview, EM_REPLACESEL, 0, (LPARAM)L"");
    }
    SendMessageW(logview, EM_SETSEL, -1, -1);
    SendMessageW(logview, EM_REPLACESEL, 0, (LPARAM)line);
    if (autoscroll)
        SendMessageW(logview, EM_SCROLLCARET, 0, 0);
    else {
        SendMessageW(logview, EM_SETSEL, start, end);
        SendMessageW(logview, EM_SETSCROLLPOS, 0, (LPARAM)&point);
    }
}
static void captions(void) {
    for (int i = 0; i < COUNT(buttons); i++)
        SetWindowTextW(btn[i], tr(buttons[i].key));
    SetWindowTextW(btn[B_PLAY - B_THEME], primary_label());
    SetWindowTextW(btn[B_KEEP - B_THEME], keep_label());
    SetWindowTextW(btn[B_LOG_MENU - B_THEME], tr(expanded ? L"hideLogMenu" : L"logMenu"));
    EnableWindow(btn[B_PRIV - B_THEME], FALSE);
    SetWindowTextW(btn[B_PRIV - B_THEME], tr(admin ? L"admin" : L"standard"));
    wchar_t sec[16];
    StringCchPrintfW(sec, 16, L"%d", waitSec);
    SetWindowTextW(btn[B_WAIT - B_THEME], sec);
    SetWindowTextW(mainwin, tr(L"title"));
    if (MAINLAND)
        StringCchPrintfW(versionLine, COUNT(versionLine), L"Azur Promilia   /   %s   /   %s   /   v" OPT_VER L" LTSC",
                         tr(L"editionCN"), tr(all ? L"scopeAll" : L"scopeCN"));
    else
        StringCchPrintfW(versionLine, COUNT(versionLine), L"Azur Promilia   /   %s   /   v" OPT_VER L" LTSC",
                         tr(L"editionINT"));
}
static void paint_card(HDC dc, int index, const wchar_t *name, const wchar_t *value, const wchar_t *sub) {
    int x = columnEdges[index], w = column_width(index);
    fill(dc, rect(x, 86, w, 101), card, 16);
    label(dc, rect(x + 14, 94, w - 28, 20), name, captionFont, muted, 0);
    label(dc, rect(x + 14, 118, w - 28, 33), value, num, fg, 0);
    label(dc, rect(x + 14, 155, w - 26, 21), sub, captionFont, muted, 0);
}
static void draw_page(HDC dc) {
    int W = width(), H = height();
    fill(dc, rect(0, 0, W, H), bg, 0);
    label(dc, rect(20, 11, W - 430, 41), tr(L"desk"), title, fg, 0);
    label(dc, rect(21, 52, W - 52, 23), versionLine, captionFont, muted, 0);
    wchar_t v[180], sub[180];
    StringCchPrintfW(v, 180, statsOK ? L"%.1f MiB" : L"—", stats.bytes / 1048576.0);
    StringCchPrintfW(sub, 180, L"%llu %s", stats.files, tr(stats.files == 1 ? L"file" : L"files"));
    paint_card(dc, 1, tr(L"shader"), v, statsOK ? sub : L"—");
    Path sys;
    ULARGE_INTEGER avail, total;
    wchar_t disk[160];
    if (GetWindowsDirectoryW(sys, CAP) && PathStripToRootW(sys) &&
        GetDiskFreeSpaceExW(sys, &avail, &total, NULL)) {
        StringCchPrintfW(disk, 160, L"%s  ·  %s", tr(L"freeSpace"), sys);
        StringCchPrintfW(v, 180, L"%.1f GiB", avail.QuadPart / 1073741824.0);
        StringCchPrintfW(sub, 180, L"%s · %.1f GiB", tr(L"capacity"), total.QuadPart / 1073741824.0);
        paint_card(dc, 2, disk, v, sub);
    } else
        paint_card(dc, 2, tr(L"disk"), L"—", L"");
    DWORD pid = selected < 0 ? 0 : process_id(installed.items[selected].exe);
    if (pid)
        StringCchPrintfW(sub, 180, L"PID %lu", pid);
    else
        StringCchCopyW(sub, 180, selected < 0 ? L"—" : PathFindFileNameW(installed.items[selected].exe));
    paint_card(dc, 3, tr(L"game"), tr(pid ? L"on" : L"off"), sub);
    const wchar_t *groups[] = {L"quick", L"maintenance", L"sys"};
    label(dc, rect(columnEdges[1], quickHeadingTop, W - columnEdges[1] - 20, 17), tr(groups[0]), captionFont, muted, 0);
    for (int i = 1; i < 3; i++)
        label(dc, rect(columnEdges[0], sectionTop + (i - 1) * groupStride, W - 40, 17), tr(groups[i]), captionFont, muted, 0);
    label(dc, rect(W - 440, optionsTop, 243, 32), tr(L"timeout"), font, muted, DT_RIGHT);
    fill(dc, rect(20, logTop, W - 40, H - logTop - 45), card, 17);
    label(dc, rect(34, logTop + 4, 300, 29), tr(L"activity"), bold, fg, 0);
    fill(dc, rect(30, logTop + 34, W - 60, H - logTop - 84), inner, 9);
    fill(dc, rect(21, H - 27, 7, 7), busy ? accent : RGB(67, 185, 133), 7);
    label(dc, rect(36, H - 40, W - 224, 34), status, captionFont, muted, 0);
}
static void draw_button(DRAWITEMSTRUCT *d) {
    int id = (int)d->CtlID;
    HDC dc = d->hDC;
    RECT r = d->rcItem;
    BOOL disabled = d->itemState & ODS_DISABLED;
    fill(dc, r, id == B_CLEAR || id == B_STOP || id >= B_LOG_MENU ? card : bg, 0);
    wchar_t caption[160];
    GetWindowTextW(d->hwndItem, caption, 160);
    if (id == B_LOG_MENU) {
        fill(dc, r, card, 8);
        label(dc, r, expanded ? L"\uE70E" : L"\uE70D", icons, muted, DT_CENTER);
    } else if (id == B_PLAY) {
        COLORREF ink = disabled ? muted : RGB(255, 255, 255);
        COLORREF surface = disabled ? card : (d->itemState & ODS_SELECTED) ? RGB(58, 77, 190) : accent;
        fill(dc, r, surface, 14);
        SelectObject(dc, launchFace);
        SIZE size;
        GetTextExtentPoint32W(dc, caption, (int)wcslen(caption), &size);
        RECT icon = r;
        icon.left = (r.right - size.cx - px(31)) / 2;
        icon.right = icon.left + px(21);
        label(dc, icon, cn_only() ? L"\uE945" : L"\uE768", icons, ink, DT_CENTER);
        RECT text = r;
        text.left = icon.right + px(10);
        label(dc, text, caption, launchFace, ink, DT_LEFT);
    } else if (id == B_CLIENT) {
        fill(dc, r, card, 16);
        int w = MulDiv(r.right, 96, dpi);
        label(dc, rect(14, 8, w - 28, 20), tr(L"client"), captionFont, muted, 0);
        label(dc, rect(14, 31, w - 36, 35),
              selected < 0                                    ? tr(L"none")
              : !wcscmp(installed.items[selected].key, L"JP") ? L"JP  (Yostar)"
              : !wcscmp(installed.items[selected].key, L"CN") ? L"CN  (Manjuu)"
              : !wcscmp(installed.items[selected].key, L"TW") ? L"TW  (JIMI)"
                                                              : L"KR  (Nexon)",
              num, fg, 0);
        label(dc, rect(w - 27, 31, 20, 35), L"⌄", font, muted, 0);
        const wchar_t *s = selected < 0 ? tr(L"pickClient") : installed.items[selected].root;
        label(dc, rect(14, 69, w - 28, 21), s, captionFont, muted, 0);
    } else {
        BOOL toggle = id == B_KEEP || id == B_WSL || id == B_AUTO;
        BOOL flat = toggle || id <= B_PREF;
        COLORREF color = flat ? bg : card, txt = disabled ? muted : fg;
        if (id == B_PRIV) {
            color = dark ? RGB(23, 52, 42) : RGB(216, 242, 230);
            txt = dark ? RGB(130, 229, 178) : RGB(28, 112, 76);
        }
        if (d->itemState & ODS_SELECTED)
            color = dark ? RGB(65, 67, 82) : RGB(215, 219, 233);
        fill(dc, r, color, 11);
        const ButtonSpec *spec = &buttons[id - B_THEME];
        RECT t = r;
        if (toggle) {
            BOOL checked = id == B_KEEP ? keep_selected_launcher() : id == B_WSL ? wsl : autoscroll;
            int right = r.right - px(4), cy = r.bottom / 2;
            RECT rail = {right - px(31), cy - px(8), right, cy + px(8)};
            BOOL locked = id == B_KEEP && (cn_only() || !compatibilityMode || selected_server() == SERVER_JP);
            if (locked) {
                fill(dc, rail, muted, 16);
                InflateRect(&rail, -px(1), -px(1));
            }
            fill(dc, rail, locked ? RGB(12, 12, 14) : checked && !disabled ? accent : muted, 16);
            int left = checked ? right - px(14) : right - px(28);
            RECT knob = {left, cy - px(5), left + px(10), cy + px(5)};
            fill(dc, knob, RGB(255, 255, 255), 10);
            t.right = rail.left - px(5);
            label(dc, t, caption, font, txt, DT_LEFT);
        } else if (spec->icon && (id != B_TRANSLATE || foxoIconFace)) {
            wchar_t glyph[2] = {spec->icon, 0};
            t.left += px(9);
            t.right = t.left + px(19);
            label(dc, t, glyph, id == B_TRANSLATE ? foxoIconFace : icons, txt, DT_CENTER);
            t = r;
            t.left += px(32);
            t.right -= px(4);
            label(dc, t, caption, font, txt, 0);
        } else
            label(dc, t, caption, id == B_WAIT ? bold : font, txt, DT_CENTER);
    }
}

static void refresh_buttons(void) {
    for (int i = B_CLIENT; i <= B_MORE; i++)
        EnableWindow(btn[i - B_THEME], !busy);
    EnableWindow(btn[B_PLAY - B_THEME], !busy && (cn_only() || selected >= 0));
    int server = selected_server();
    EnableWindow(btn[B_KEEP - B_THEME], !busy && compatibilityMode && server >= 0 && server != SERVER_CN && server != SERVER_JP);
    SetWindowTextW(btn[B_PLAY - B_THEME], primary_label());
    SetWindowTextW(btn[B_KEEP - B_THEME], keep_label());
    InvalidateRect(btn[B_KEEP - B_THEME], NULL, FALSE);
    EnableWindow(btn[B_SCAN - B_THEME], !busy);
    EnableWindow(btn[B_WSL - B_THEME], !busy && hasWsl);
    EnableWindow(btn[B_PREF - B_THEME], !busy);
    SetWindowTextW(btn[B_STOP - B_THEME], tr(active == MONITOR || active == DIAGNOSTICS ? L"stop" : L"cancel"));
    ShowWindow(btn[B_STOP - B_THEME],
               busy && (active == MONITOR || active == DIAGNOSTICS || active == PLAY ||
                        active == OPTIMIZE || active == FOXO || (active == MOVE && job.waitExit))
                   ? SW_SHOW
                   : SW_HIDE);
    layout();
}
static unsigned __stdcall work(void *unused) {
    (void)unused;
    HRESULT hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    BOOL ok = FALSE;
    DWORD error = ERROR_SUCCESS;
    if (job.action == SCAN) {
        ok = discover(&pending, job.all);
        if (!ok)
            error = GetLastError();
        else
            retain_selected_client(&pending, &job.client, job.all);
    } else if (job.action == DIAGNOSTICS) {
        /* A long, read-only recording must not lock other optimizer sessions out of maintenance. */
        ok = monitor_action(&job);
        if (!ok)
            error = GetLastError();
    } else {
        HANDLE gate = CreateMutexW(NULL, FALSE, L"Local\\ExpGiftia.Optimizer.Native.Operation");
        DWORD state = gate ? WaitForSingleObject(gate, 0) : WAIT_FAILED;
        if (state == WAIT_OBJECT_0 || state == WAIT_ABANDONED) {
            ok = job.action == RAM_CACHE ? run_ram_cache(&job) : execute_job(&job);
            if (!ok)
                error = GetLastError();
            ReleaseMutex(gate);
        } else {
            error = state == WAIT_TIMEOUT ? ERROR_BUSY : GetLastError();
            failure(tr(L"busy"), error);
        }
        if (gate)
            CloseHandle(gate);
    }
    computedOK = snapshot_cache(job.all, &pendingStats);
    if (SUCCEEDED(hr))
        CoUninitialize();
    PostMessageW(mainwin, WM_DONE, ok, error);
    return 0;
}
static BOOL folder(Path out, const wchar_t *caption) {
    IFileOpenDialog *d = NULL;
    IShellItem *item = NULL;
    PWSTR result = NULL;
    DWORD opts;
    HRESULT hr =
        CoCreateInstance(&CLSID_FileOpenDialog, NULL, CLSCTX_INPROC_SERVER, &IID_IFileOpenDialog, (void **)&d);
    if (SUCCEEDED(hr))
        hr = IFileOpenDialog_GetOptions(d, &opts);
    if (SUCCEEDED(hr))
        hr = IFileOpenDialog_SetOptions(d, opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST);
    if (SUCCEEDED(hr))
        hr = IFileOpenDialog_SetTitle(d, caption);
    if (SUCCEEDED(hr))
        hr = IFileOpenDialog_Show(d, mainwin);
    if (SUCCEEDED(hr))
        hr = IFileOpenDialog_GetResult(d, &item);
    if (SUCCEEDED(hr))
        hr = IShellItem_GetDisplayName(item, SIGDN_FILESYSPATH, &result);
    if (SUCCEEDED(hr))
        hr = StringCchCopyW(out, CAP, result);
    CoTaskMemFree(result);
    if (item)
        IShellItem_Release(item);
    if (d)
        IFileOpenDialog_Release(d);
    return SUCCEEDED(hr);
}
static BOOL needs_client(Action a) { return a == PLAY || a == OPTIMIZE || a == FOXO; }
static BOOL prompt(const wchar_t *heading, const wchar_t *message, const wchar_t *action,
                   const wchar_t *pathLabel, const wchar_t *path, const wchar_t *folder, BOOL error);
static int ramOp, ramMB = 1024;
static BOOL ramAuto = TRUE;
static const wchar_t *const ramKeys[] = {L"ramStatus", L"ramSetup", L"ramStart", L"ramStop",
                                         L"ramClean", L"ramRelease", L"ramRestore"};
static BOOL guideLocked = TRUE;
static void begin_action(Action a) {
    if (guideLocked) return;
    if (updating && pendingUpdate && pendingUpdate->destination[0]) {
        say(L"%s", tr(L"updateBusy"));
        return;
    }
    if ((a == PLAY || a == FOXO) && cn_only()) {
        prompt(tr(L"cnLaunchPaused"), tr(L"cnLaunchAdvice"), NULL, NULL, NULL, NULL, TRUE);
        return;
    }
    if (busy || (needs_client(a) && selected < 0))
        return;
    Job next = {0};
    next.action = a;
    if (a == RAM_CACHE) {
        next.ramOp = ramOp;
        next.ramMB = ramMB;
        next.ramAuto = ramAuto;
        if (ramOp) {
            wchar_t msg[900];
            StringCchCopyW(msg, COUNT(msg), tr(ramOp == 1 ? L"ramSetupHint" : ramOp == 2 ? L"ramStartHint" : ramOp == 5 ? L"ramReleaseHint" :
                ramOp == 4 ? L"ramCleanHint" : ramOp == 6 ? L"ramRestoreHint" : L"ramIdle"));
            if (ramOp == 1)
                StringCchPrintfW(next.dest, CAP, L"%d MB  ·  %s", ramMB, tr(ramAuto ? L"ramAuto" : L"ramManual"));
            if (!prompt(tr(ramKeys[ramOp]), msg, tr(L"runAction"), tr(L"ramDisk"), next.dest, NULL, FALSE))
                return;
        }
    }
    next.all = all;
    next.compatibilityMode = compatibilityMode;
    next.keep = keep_selected_launcher();
    next.wsl = wsl;
    next.minutes = minutes;
    next.wait = waitSec;
    next.priority = priorities[priorityIndex];
    next.interval = interval;
    next.waitExit = waitExit && !forceOnce;
    next.forceOnce = forceOnce && (a == CLEAN || a == MOVE);
    StringCchCopyW(next.csvFolder, CAP, csvFolder);
    if (selected >= 0)
        next.client = installed.items[selected];
    if (a == MOVE || a == INSTALL || a == HEAL) {
        Path p;
        if (!folder(p, tr(L"cacheFolder")))
            return;
        if (!_wcsicmp(PathFindFileNameW(p), L"AzurPromilia_Cache"))
            StringCchCopyW(next.dest, CAP, p);
        else if (!pathjoin(next.dest, p, L"AzurPromilia_Cache"))
            return;
    }
    if (a != SCAN && a != PREVIEW && a != STATUS && a != DIAGNOSTICS && a != MONITOR && a != REPORT &&
        a != RESTORE_PREVIEW && a != RAM_CACHE) {
        wchar_t msg[2400];
        const wchar_t *hint = a == RESTORE_ALL || a == RESTORE_CACHE ? tr(L"restoreHint")
                              : a == CLEAN        ? tr(L"cacheHint")
                                                                     : L"";
        StringCchCopyW(msg, COUNT(msg), tr(L"confirm"));
        if (*hint) {
            StringCchCatW(msg, COUNT(msg), L"\r\n");
            StringCchCatW(msg, COUNT(msg), hint);
        }
        if (next.forceOnce) {
            StringCchCatW(msg, COUNT(msg), L"\r\n");
            StringCchCatW(msg, COUNT(msg), tr(L"forceOnce"));
        }
        const wchar_t *path = needs_client(a) ? next.client.exe : next.dest;
        if (!prompt(tr(actionKey[a]), msg, tr(L"runAction"), tr(L"location"), path, NULL, FALSE))
            return;
    }
    if (next.forceOnce)
        forceOnce = FALSE;
    job = next;
    busy = TRUE;
    active = a;
    ResetEvent(cancelMonitor);
    StringCchCopyW(status, COUNT(status), tr(actionKey[a]));
    append_log(status);
    if (a == RAM_CACHE) append_log(tr(ramKeys[next.ramOp]));
    journal_job(&next);
    refresh_buttons();
    uintptr_t th = _beginthreadex(NULL, 0, work, NULL, 0, NULL);
    if (th)
        CloseHandle((HANDLE)th);
    else {
        busy = FALSE;
        refresh_buttons();
        StringCchCopyW(status, COUNT(status), tr(L"failed"));
        append_log(tr(L"failed"));
        export_log(TRUE);
    }
}

static BOOL showCheckResult, closeAfterUpdate;
static void start_update(MirrorRequest *job) {
    pendingUpdate = job;
    updating = TRUE;
    uintptr_t th = _beginthreadex(NULL, 0, update_worker, job, 0, NULL);
    if (th) {
        CloseHandle((HANDLE)th);
    } else {
        updating = FALSE;
        pendingUpdate = NULL;
        showCheckResult = FALSE;
        CloseHandle(job->cancelCheck);
        free(job);
        say(L"%s · MirrorChyan", tr(L"failed"));
    }
}
static void update(BOOL manual) {
    if (guideLocked) return;
    showCheckResult |= manual;
    if (updating)
        return;
    MirrorRequest *job = calloc(1, sizeof(*job));
    if (job) {
        job->cancelCheck = CreateEventW(NULL, TRUE, FALSE, NULL);
        if (!job->cancelCheck) {
            free(job);
            showCheckResult = FALSE;
            say(L"%s · MirrorChyan", tr(L"failed"));
            return;
        }
        job->manual = manual;
        start_update(job);
    } else {
        showCheckResult = FALSE;
        if (manual) say(L"%s · MirrorChyan", tr(L"failed"));
    }
}
typedef struct MenuLabel {
    struct MenuLabel *next;
    BOOL separator, submenu;
    wchar_t text[1];
} MenuLabel;

static void style_menu(HMENU menu, HBRUSH brush, MenuLabel **labels) {
    MENUINFO info = {sizeof(info), MIM_BACKGROUND};
    info.hbrBack = brush;
    SetMenuInfo(menu, &info);
    int count = GetMenuItemCount(menu);
    for (int i = 0; i < count; i++) {
        MENUITEMINFOW mi = {sizeof(mi)};
        mi.fMask = MIIM_FTYPE | MIIM_SUBMENU | MIIM_STRING;
        if (!GetMenuItemInfoW(menu, i, TRUE, &mi))
            continue;
        if (mi.hSubMenu)
            style_menu(mi.hSubMenu, brush, labels);
        MenuLabel *item = calloc(1, sizeof(*item) + mi.cch * sizeof(wchar_t));
        if (!item)
            continue;
        item->separator = (mi.fType & MFT_SEPARATOR) != 0;
        item->submenu = mi.hSubMenu != NULL;
        mi.dwTypeData = item->text;
        mi.cch++;
        if (!GetMenuItemInfoW(menu, i, TRUE, &mi)) {
            free(item);
            continue;
        }
        mi.fMask = MIIM_FTYPE | MIIM_DATA;
        mi.fType |= MFT_OWNERDRAW;
        mi.dwItemData = (ULONG_PTR)item;
        if (!SetMenuItemInfoW(menu, i, TRUE, &mi)) {
            free(item);
            continue;
        }
        item->next = *labels;
        *labels = item;
    }
}
static int track_menu(HMENU menu, HWND owner, HWND button) {
    MenuLabel *labels = NULL;
    HBRUSH brush = CreateSolidBrush(card);
    style_menu(menu, brush, &labels);
    RECT r;
    GetWindowRect(button, &r);
    int result = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, r.left, r.bottom, 0, owner, NULL);
    DestroyMenu(menu);
    DeleteObject(brush);
    while (labels) {
        MenuLabel *next = labels->next;
        free(labels);
        labels = next;
    }
    return result;
}
static void draw_menu_item(DRAWITEMSTRUCT *d) {
    const MenuLabel *item = (MenuLabel *)d->itemData;
    RECT r = d->rcItem;
    BOOL selected = (d->itemState & ODS_SELECTED) != 0;
    BOOL disabled = (d->itemState & (ODS_DISABLED | ODS_GRAYED)) != 0;
    fill(d->hDC, r, card, 0);
    if (item->separator) {
        r.left += px(8);
        r.right -= px(8);
        r.top = (r.top + r.bottom) / 2;
        r.bottom = r.top + 1;
        fill(d->hDC, r, inner, 0);
        return;
    }
    if (selected)
        fill(d->hDC, r, disabled ? inner : accent, 6);
    if (item->submenu && dark) {
        // Windows paints the submenu arrow in black after WM_DRAWITEM.
        RECT marker = {r.right - px(19), (r.top + r.bottom - px(16)) / 2,
                       r.right - px(3), (r.top + r.bottom - px(16)) / 2 + px(16)};
        fill(d->hDC, marker, muted, 5);
    }
    COLORREF ink = disabled ? muted : selected ? RGB(255, 255, 255) : fg;
    if (d->itemState & ODS_CHECKED) {
        RECT mark = r;
        mark.right = mark.left + px(26);
        label(d->hDC, mark, L"\u2713", font, ink, DT_CENTER);
    }
    r.left += px(28);
    r.right -= px(16);
    label(d->hDC, r, item->text, font, ink, DT_LEFT);
}
static int popup(HMENU m, int id) { return track_menu(m, mainwin, btn[id - B_THEME]); }
static void add_menu(HMENU m, int n, const wchar_t *s, BOOL check) {
    AppendMenuW(m, MF_STRING | (check ? MF_CHECKED : 0), n, s);
}
static void choose_theme(HWND owner, HWND anchor) {
    HMENU m = CreatePopupMenu();
    for (int i = 0; i < COUNT(themeNames); i++)
        add_menu(m, THEME_SYSTEM + i, tr(themeNames[i]), i == theme);
    int choice = track_menu(m, owner, anchor);
    if (choice)
        SendMessageW(owner, WM_COMMAND, choice, 0);
}

typedef struct {
    const wchar_t *title, *message, *action, *pathLabel, *path;
    BOOL error;
    HFONT heading, bodyFont;
    Path folder;
    const wchar_t *secondary;
    DWORD delayMs;
    ULONGLONG unlockAt;
    wchar_t *secret;
    BOOL releaseNotes;
} ErrorView;
enum { PROMPT_COUNTDOWN_TIMER = 1, DIRECT_LAUNCH_DELAY_MS = 15000 };
static void error_colors(HWND w) {
    DwmSetWindowAttribute(w, 20, &dark, sizeof(dark));
    SetWindowPos(w, NULL, 0, 0, 0, 0,
                 SWP_NOSIZE | SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    RedrawWindow(w, NULL, NULL, RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN);
}
static void error_font(HWND w, ErrorView *v) {
    int dialogDpi = GetDpiForWindow(w);
    HFONT normal = ui_face(ui_font_family(language, FW_NORMAL), 12, dialogDpi, FW_NORMAL);
    HFONT heading = ui_face(ui_font_family(language, FW_SEMIBOLD), 20, dialogDpi, FW_SEMIBOLD);
    if (normal && heading) {
        for (HWND child = GetWindow(w, GW_CHILD); child; child = GetWindow(child, GW_HWNDNEXT))
            SendMessageW(child, WM_SETFONT, (WPARAM)(GetDlgCtrlID(child) == IDC_ERROR_TITLE ? heading : normal), TRUE);
        if (v->bodyFont) DeleteObject(v->bodyFont);
        if (v->heading) DeleteObject(v->heading);
        v->bodyFont = normal;
        v->heading = heading;
    } else {
        if (normal) DeleteObject(normal);
        if (heading) DeleteObject(heading);
    }
}
static RECT measure_text(HDC dc, const wchar_t *text, int width, UINT flags) {
    RECT r = {0, 0, width, 0};
    DrawTextW(dc, text, -1, &r, DT_CALCRECT | DT_NOPREFIX | flags);
    return r;
}
static void layout_prompt(HWND w, ErrorView *v) {
    HWND owner = GetWindow(w, GW_OWNER);
    RECT anchor, frame, client;
    GetWindowRect(owner ? owner : w, &anchor);
    GetWindowRect(w, &frame);
    GetClientRect(w, &client);
    MONITORINFO mon = {sizeof(mon)};
    GetMonitorInfoW(MonitorFromRect(&anchor, MONITOR_DEFAULTTONEAREST), &mon);
    const int edge = frame.right - frame.left - client.right;
    const int bar = frame.bottom - frame.top - client.bottom;
    int dpiHere = GetDpiForWindow(w);
    int pad = MulDiv(16, dpiHere, 96), gap = MulDiv(8, dpiHere, 96), icon = MulDiv(28, dpiHere, 96);
    HDC dc = GetDC(w);
    HFONT normal = v->bodyFont ? v->bodyFont : (HFONT)SendMessageW(w, WM_GETFONT, 0, 0);
    HGDIOBJ previous = SelectObject(dc, normal);
    RECT line = measure_text(dc, L"Ag国", 0, DT_SINGLELINE);
    const int lineHeight = line.bottom + 2;
    int btnHeight = max(MulDiv(30, dpiHere, 96), lineHeight + gap);
    int ids[] = {IDC_ERROR_FOLDER, IDC_ERROR_REPORT, IDCANCEL}, widths[COUNT(ids)] = {0};
    int footer = 0;
    for (int i = 0; i < COUNT(ids); ++i) {
        HWND btn = GetDlgItem(w, ids[i]);
        if (!(GetWindowLongW(btn, GWL_STYLE) & WS_VISIBLE))
            continue;
        wchar_t label[160];
        GetWindowTextW(btn, label, COUNT(label));
        widths[i] = max(MulDiv(64, dpiHere, 96), measure_text(dc, label, 0, DT_SINGLELINE).right + pad * 2);
        footer += widths[i] + (footer ? gap : 0);
    }
    int limit = max(1, mon.rcWork.right - mon.rcWork.left - edge - 2 * pad);
    int natural = measure_text(dc, v->message, 0, 0).right;
    int width = max(footer, min(natural, MulDiv(420, dpiHere, 96)));
    if (v->path)
        width = max(width,
                    min(measure_text(dc, v->path, 0, DT_SINGLELINE).right + pad, MulDiv(460, dpiHere, 96)));
    if (v->heading)
        SelectObject(dc, v->heading);
    int titleWidth = measure_text(dc, v->title, 0, DT_SINGLELINE).right;
    width = min(limit, max(width, max(icon + gap + titleWidth, MulDiv(196, dpiHere, 96))));
    int titleHeight = max(icon, measure_text(dc, v->title, max(1, width - icon - gap), DT_WORDBREAK).bottom);
    MoveWindow(GetDlgItem(w, IDC_ERROR_MARK), pad, pad, icon, icon, TRUE);
    MoveWindow(GetDlgItem(w, IDC_ERROR_TITLE), pad + icon + gap, pad, width - icon - gap, titleHeight, TRUE);
    SelectObject(dc, normal);
    int bodyHeight =
        max(lineHeight, measure_text(dc, v->message, width, DT_WORDBREAK | DT_EDITCONTROL).bottom + 2);
    if (v->releaseNotes) {
        // Reserve the title, version, footer and window frame before sizing the scrolling note.
        int fixed = bar + 4 * pad + titleHeight + 2 * lineHeight + 3 * gap + btnHeight;
        if (footer > width)
            fixed += 2 * (btnHeight + gap);
        int available = mon.rcWork.bottom - mon.rcWork.top - fixed;
        int textWidth = max(1, width - GetSystemMetricsForDpi(SM_CXVSCROLL, dpiHere) - gap);
        int wrapped = measure_text(dc, v->message, textWidth, DT_WORDBREAK | DT_EDITCONTROL).bottom + lineHeight;
        bodyHeight = max(lineHeight, min(available, min(wrapped, MulDiv(300, dpiHere, 96))));
    }
    SelectObject(dc, previous);
    ReleaseDC(w, dc);
    int y = pad + titleHeight + gap;
    MoveWindow(GetDlgItem(w, IDC_ERROR_BODY), pad, y, width, bodyHeight, TRUE);
    y += bodyHeight + pad;
    HWND countdown = GetDlgItem(w, IDC_PROMPT_COUNTDOWN);
    if (GetWindowLongW(countdown, GWL_STYLE) & WS_VISIBLE) {
        MoveWindow(countdown, pad, y, width, lineHeight, TRUE);
        y += lineHeight + gap;
    }
    if (v->path) {
        MoveWindow(GetDlgItem(w, IDC_ERROR_PATH_LABEL), pad, y, width, lineHeight, TRUE);
        y += lineHeight + gap / 2;
        MoveWindow(GetDlgItem(w, IDC_ERROR_PATH), pad, y, width, lineHeight + gap, TRUE);
        y += lineHeight + gap + pad;
    }
    int x = pad + width;
    for (int i = COUNT(ids) - 1; i >= 0; --i) {
        if (!widths[i])
            continue;
        if (x < pad + widths[i]) {
            y += btnHeight + gap;
            x = pad + width;
        }
        int buttonWidth = min(width, widths[i]);
        x -= buttonWidth;
        MoveWindow(GetDlgItem(w, ids[i]), x, y, buttonWidth, btnHeight, TRUE);
        x -= gap;
    }
    int ww = width + 2 * pad + edge, hh = y + btnHeight + pad + bar;
    int left = max(mon.rcWork.left, min(mon.rcWork.right - ww, (anchor.left + anchor.right - ww) / 2));
    int top = max(mon.rcWork.top, min(mon.rcWork.bottom - hh, (anchor.top + anchor.bottom - hh) / 2));
    SetWindowPos(w, NULL, left, top, ww, hh, SWP_NOZORDER | SWP_NOACTIVATE);
}
static void paint_item(DRAWITEMSTRUCT *d, void (*draw)(DRAWITEMSTRUCT *)) {
    BOOL hardware = gpu_begin(d->hDC, d->rcItem);
    draw(d);
    if (hardware && !gpu_finish())
        draw(d);
    if (d->CtlType != ODT_MENU && (d->itemState & ODS_FOCUS)) {
        RECT r = d->rcItem;
        InflateRect(&r, -3, -3);
        DrawFocusRect(d->hDC, &r);
    }
}
static void draw_prompt_item(DRAWITEMSTRUCT *d) {
    HWND w = GetParent(d->hwndItem);
    ErrorView *v = (ErrorView *)GetWindowLongPtrW(w, DWLP_USER);
    RECT r = d->rcItem;
    int id = d->CtlID;
    BOOL mark = id == IDC_ERROR_MARK, close = id == IDCANCEL;
    fill(d->hDC, r, bg, 0);
    COLORREF color = mark && v->error ? (dark ? RGB(76, 44, 45) : RGB(255, 224, 222))
                     : close || mark  ? accent
                                      : card;
    BOOL disabled = (d->itemState & ODS_DISABLED) != 0;
    if (disabled)
        color = card;
    else if (d->itemState & ODS_SELECTED)
        color = dark ? RGB(65, 67, 82) : RGB(211, 216, 230);
    fill(d->hDC, r, color, 10);
    wchar_t name[120] = L"!";
    if (mark && !v->error)
        StringCchCopyW(name, COUNT(name), v->action ? L"?" : L"i");
    if (!mark)
        GetWindowTextW(d->hwndItem, name, COUNT(name));
    COLORREF ink = mark && v->error ? (dark ? RGB(255, 170, 167) : RGB(145, 40, 35))
                   : (close || mark) && !(d->itemState & ODS_SELECTED) ? RGB(255, 255, 255)
                                                                       : fg;
    HFONT f = v->bodyFont ? v->bodyFont : (HFONT)SendMessageW(w, WM_GETFONT, 0, 0);
    label(d->hDC, r, name, mark && v->heading ? v->heading : f, disabled ? muted : ink, DT_CENTER);
}

static void enable_prompt_actions(HWND w, BOOL enable) {
    EnableWindow(GetDlgItem(w, IDC_ERROR_REPORT), enable);
    EnableWindow(GetDlgItem(w, IDCANCEL), enable);
    HMENU menu = GetSystemMenu(w, FALSE);
    if (menu) {
        EnableMenuItem(menu, SC_CLOSE, MF_BYCOMMAND | (enable ? MF_ENABLED : MF_GRAYED));
        DrawMenuBar(w);
    }
}

static void prompt_countdown(HWND w, ErrorView *v) {
    ULONGLONG now = GetTickCount64();
    if (now < v->unlockAt) {
        wchar_t text[100];
        unsigned seconds = (unsigned)((v->unlockAt - now + 999) / 1000);
        StringCchPrintfW(text, COUNT(text), tr(L"directLaunchCountdown"), seconds);
        SetDlgItemTextW(w, IDC_PROMPT_COUNTDOWN, text);
        return;
    }
    v->unlockAt = 0;
    KillTimer(w, PROMPT_COUNTDOWN_TIMER);
    SetDlgItemTextW(w, IDC_PROMPT_COUNTDOWN, L"");
    enable_prompt_actions(w, TRUE);
    SetFocus(GetDlgItem(w, IDCANCEL));
}

static INT_PTR CALLBACK error_proc(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
    ErrorView *v = (ErrorView *)GetWindowLongPtrW(w, DWLP_USER);
    switch (msg) {
    case WM_INITDIALOG: {
        v = (ErrorView *)lp;
        SetWindowLongPtrW(w, DWLP_USER, lp);
        errorWindow = w;
        SetWindowTextW(w, tr(L"desk"));
        SetDlgItemTextW(w, IDC_ERROR_TITLE, v->title);
        if (v->releaseNotes) {
            HWND label = GetDlgItem(w, IDC_ERROR_BODY);
            HWND notes = CreateWindowExW(0, L"EDIT", v->message, WS_CHILD | WS_VISIBLE | WS_TABSTOP |
                WS_VSCROLL | ES_READONLY | ES_MULTILINE | ES_AUTOVSCROLL, 0, 0, 0, 0, w,
                (HMENU)(INT_PTR)IDC_ERROR_BODY, GetModuleHandleW(NULL), NULL);
            if (notes)
                DestroyWindow(label);
            else
                v->releaseNotes = FALSE;
        }
        SetDlgItemTextW(w, IDC_ERROR_BODY, v->message);
        SetDlgItemTextW(w, IDC_ERROR_FOLDER, v->secondary ? v->secondary : tr(L"openLogs"));
        if (!v->secondary && (!v->error || !*v->folder))
            ShowWindow(GetDlgItem(w, IDC_ERROR_FOLDER), SW_HIDE);
        EnableWindow(GetDlgItem(w, IDC_ERROR_FOLDER), v->secondary || *v->folder);
        SetDlgItemTextW(w, IDC_ERROR_REPORT, v->action ? v->action : L"");
        SetDlgItemTextW(w, IDCANCEL, tr(v->action && !v->error ? L"cancel" : L"close"));
        if (!v->action)
            ShowWindow(GetDlgItem(w, IDC_ERROR_REPORT), SW_HIDE);
        if (v->path) {
            if (v->secret) {
                HWND edit = GetDlgItem(w, IDC_ERROR_PATH);
                SendMessageW(edit, EM_SETREADONLY, FALSE, 0);
                SendMessageW(edit, EM_SETPASSWORDCHAR, 0x25cf, 0);
                SendMessageW(edit, EM_LIMITTEXT, 255, 0);
            }
            SetDlgItemTextW(w, IDC_ERROR_PATH_LABEL, v->pathLabel);
            SetDlgItemTextW(w, IDC_ERROR_PATH, v->path);
            SendDlgItemMessageW(w, IDC_ERROR_PATH, EM_SETMARGINS, EC_LEFTMARGIN | EC_RIGHTMARGIN,
                                MAKELPARAM(5, 5));
        } else {
            ShowWindow(GetDlgItem(w, IDC_ERROR_PATH_LABEL), SW_HIDE);
            ShowWindow(GetDlgItem(w, IDC_ERROR_PATH), SW_HIDE);
        }
        if (v->delayMs) {
            v->unlockAt = GetTickCount64() + v->delayMs;
            enable_prompt_actions(w, FALSE);
            prompt_countdown(w, v);
            if (!SetTimer(w, PROMPT_COUNTDOWN_TIMER, 150, NULL)) {
                EndDialog(w, IDCANCEL);
                return TRUE;
            }
        } else {
            ShowWindow(GetDlgItem(w, IDC_PROMPT_COUNTDOWN), SW_HIDE);
        }
        error_font(w, v);
        layout_prompt(w, v);
        error_colors(w);
        SendMessageW(w, DM_SETDEFID, IDCANCEL, 0);
        SetFocus(v->unlockAt ? w : GetDlgItem(w, IDCANCEL));
        return FALSE;
    }
    case WM_TIMER:
        if (wp == PROMPT_COUNTDOWN_TIMER && v && v->unlockAt) {
            prompt_countdown(w, v);
            return TRUE;
        }
        return FALSE;
    case WM_SYSCOMMAND:
        return (wp & 0xfff0) == SC_CLOSE && v && v->unlockAt;
    case WM_APP + 10:
        error_colors(w);
        return TRUE;
    case WM_DPICHANGED:
        PostMessageW(w, WM_APP + 11, 0, 0);
        return FALSE;
    case WM_APP + 11:
        error_font(w, v);
        layout_prompt(w, v);
        return TRUE;
    case WM_CTLCOLORDLG:
        return (INT_PTR)bgBrush;
    case WM_CTLCOLOREDIT:
    case WM_CTLCOLORSTATIC: {
        BOOL input = GetDlgCtrlID((HWND)lp) == IDC_ERROR_PATH;
        SetTextColor((HDC)wp, GetDlgCtrlID((HWND)lp) == IDC_ERROR_PATH_LABEL ? muted : fg);
        SetBkColor((HDC)wp, input ? inner : bg);
        return (INT_PTR)(input ? editBrush : bgBrush);
    }
    case WM_DRAWITEM:
        paint_item((DRAWITEMSTRUCT *)lp, draw_prompt_item);
        return TRUE;
    case WM_COMMAND:
        if (v && v->unlockAt)
            return TRUE;
        switch (LOWORD(wp)) {
        case IDC_ERROR_FOLDER:
            if (v->secondary) {
                EndDialog(w, IDC_ERROR_FOLDER);
                return TRUE;
            }
            if (*v->folder &&
                (INT_PTR)ShellExecuteW(w, L"open", v->folder, NULL, NULL, SW_SHOWNORMAL) <= 32) {
                v->message = tr(L"folderError");
                SetDlgItemTextW(w, IDC_ERROR_BODY, v->message);
                layout_prompt(w, v);
            }
            return TRUE;
        case IDC_ERROR_REPORT:
            if (v->secret)
                GetDlgItemTextW(w, IDC_ERROR_PATH, v->secret, 256);
            if (v->action)
                EndDialog(w, IDYES);
            return TRUE;
        case IDOK:
        case IDCANCEL:
        case IDNO:
            EndDialog(w, IDCANCEL);
            return TRUE;
        }
        return FALSE;
    case WM_CLOSE:
        if (!v || !v->unlockAt)
            EndDialog(w, IDCANCEL);
        return TRUE;
    case WM_DESTROY:
        if (v && v->bodyFont)
            DeleteObject(v->bodyFont);
        if (v && v->heading)
            DeleteObject(v->heading);
        return FALSE;
    }
    return FALSE;
}
static INT_PTR present_prompt(ErrorView *view) {
    HWND previous = errorWindow;
    view->bodyFont = view->heading = NULL;
    INT_PTR result = DialogBoxParamW(GetModuleHandleW(NULL), MAKEINTRESOURCEW(IDD_ERROR),
                                     previous ? previous : mainwin, error_proc, (LPARAM)view);
    errorWindow = previous;
    if (result == -1)
        append_log(view->message);
    return result;
}
static BOOL prompt(const wchar_t *heading, const wchar_t *message, const wchar_t *action,
                   const wchar_t *pathLabel, const wchar_t *path, const wchar_t *folder, BOOL error) {
    ErrorView view = {heading, message, action, pathLabel, path && *path ? path : NULL, error};
    if (folder && directory(folder))
        StringCchCopyW(view.folder, CAP, folder);
    return present_prompt(&view) == IDYES;
}
static BOOL edit_mirror_cdk(void) {
    wchar_t key[256] = {0};
    DWORD bytes = 0;
    BOOL saved = RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK", RRF_RT_REG_BINARY,
                              NULL, NULL, &bytes) == ERROR_SUCCESS && bytes;
    ErrorView v = {.title = L"MirrorChyan CDK", .message = tr(saved ? L"mirrorKeySaved" : L"mirrorKeyHelp"),
                   .action = tr(L"saveKey"), .pathLabel = L"CDK", .path = L"", .secret = key,
                   .secondary = saved ? tr(L"clearMirrorKey") : NULL};
    INT_PTR choice = present_prompt(&v);
    StrTrimW(key, L" \t\r\n");
    BOOL ok = TRUE, replaced = FALSE;
    if (choice == IDYES && key[0]) {
        DATA_BLOB input = {(DWORD)(wcslen(key) * sizeof(wchar_t)), (BYTE *)key}, encrypted = {0};
        ok = CryptProtectData(&input, NULL, NULL, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &encrypted);
        if (ok) {
            ok = RegSetKeyValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK", REG_BINARY,
                                 encrypted.pbData, encrypted.cbData) == ERROR_SUCCESS;
            LocalFree(encrypted.pbData);
            replaced = ok;
        }
    } else if (saved && choice == IDC_ERROR_FOLDER) {
        LSTATUS rc = RegDeleteKeyValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK");
        ok = rc == ERROR_SUCCESS || rc == ERROR_FILE_NOT_FOUND;
    }
    SecureZeroMemory(key, sizeof(key));
    if (!ok)
        show_error(tr(L"failed"), L"MirrorChyan CDK", NULL, NULL, FALSE);
    return replaced;
}
static BOOL confirm_disable_compatibility(void) {
    ErrorView view = {
        .title = tr(L"directLaunchWarningTitle"),
        .message = tr(L"directLaunchWarning"),
        .action = tr(L"disableCompatibility"),
        .delayMs = DIRECT_LAUNCH_DELAY_MS
    };
    return present_prompt(&view) == IDYES;
}
BOOL show_error(const wchar_t *message, const wchar_t *pathLabel, const wchar_t *path,
                const wchar_t *folderPath, BOOL allowReport) {
    return prompt(tr(L"failed"), message, allowReport ? tr(L"openIssue") : NULL, pathLabel, path, folderPath,
                  TRUE);
}
static BOOL launch_translator(const wchar_t *exe) {
    if (!start_foxo_exe(exe)) {
        DWORD error = GetLastError();
        wchar_t message[640], detail[460] = L"";
        FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, error, 0,
                       detail, COUNT(detail), NULL);
        StringCchPrintfW(message, COUNT(message), L"Foxo [%lu] %s", error, detail);
        show_error(message, tr(L"location"), exe, NULL, FALSE);
        return FALSE;
    }
    return TRUE;
}

static void screen_translation(BOOL setup) {
    if (busy)
        return;
    Path exe;
    BOOL found = find_foxo_exe(exe);
    if (found && !setup) {
        launch_translator(exe);
        return;
    }
    wchar_t instructions[1600];
    StringCchPrintfW(instructions, COUNT(instructions), L"1. %s\r\n\r\n2. %s\r\n\r\n%s",
                     tr(L"foxoStep1"), tr(L"foxoStep2"), tr(L"foxoUse"));
    ErrorView view = {tr(L"foxoSetup"), instructions, tr(L"foxoDownload"), tr(L"location"),
                      found ? exe : NULL};
    view.secondary = tr(L"foxoLocate");
    for (;;) {
        INT_PTR choice = present_prompt(&view);
        if (choice == IDYES) {
            const wchar_t *url = L"https://github.com/ExpGiftia/Foxo/releases/latest";
            if ((INT_PTR)ShellExecuteW(mainwin, L"open", url, NULL, NULL, SW_SHOWNORMAL) <= 32)
                show_error(tr(L"browserError"), L"GitHub", url, NULL, FALSE);
            return;
        }
        Path root, selectedExe;
        if (choice != IDC_ERROR_FOLDER || !folder(root, tr(L"foxoFolder")))
            return;
        if (!pathjoin(selectedExe, root, L"Foxo.exe") || !file(selectedExe)) {
            show_error(tr(L"foxoNotFound"), tr(L"location"), root, NULL, FALSE);
            continue;
        }
        if (launch_translator(selectedExe) && !remember_foxo_exe(selectedExe))
            say(L"%s", tr(L"foxoSaveError"));
        return;
    }
}

static void act_menu(int id, const Action *ids, int count) {
    HMENU m = CreatePopupMenu();
    for (int i = 0; i < count; i++) {
        if (id == B_CACHE && i == 1) AppendMenuW(m, MF_SEPARATOR, 0, NULL);
        BOOL enabled = !needs_client(ids[i]) || selected >= 0;
        if (ids[i] == FOXO &&
            (!MAINLAND || !all || selected < 0 || wcscmp(installed.items[selected].key, L"JP")))
            continue;
        AppendMenuW(m, MF_STRING | (enabled ? 0 : MF_GRAYED), i + 1, tr(actionKey[ids[i]]));
    }
    int pick = popup(m, id);
    if (pick)
        begin_action(ids[pick - 1]);
}
static void choose_client(void) {
    HMENU m = CreatePopupMenu();
    if (MAINLAND) {
        add_menu(m, 201, tr(L"scopeCN"), !all);
        add_menu(m, 202, tr(L"scopeAll"), all);
        AppendMenuW(m, MF_SEPARATOR, 0, NULL);
    }
    for (int i = 0; i < installed.count; i++) {
        wchar_t s[1200];
        StringCchPrintfW(s, COUNT(s), L"%s   ·   %s", installed.items[i].key, installed.items[i].root);
        add_menu(m, i + 1, s, i == selected);
    }
    AppendMenuW(m, MF_SEPARATOR, 0, NULL);
    const wchar_t *keys[] = {L"CN", L"JP", L"TW", L"KR"};
    for (int i = 0; i < 4; i++)
        if (i ? (!MAINLAND || all) : MAINLAND) {
            wchar_t s[128];
            StringCchPrintfW(s, 128, L"%s    %s", tr(L"choose"), keys[i]);
            add_menu(m, 210 + i, s, FALSE);
        }
    int pick = popup(m, B_CLIENT);
    if (pick >= 210) {
        Path p;
        Client c;
        if (!folder(p, tr(L"gameFolder")))
            return;
        if (!client_at(&c, keys[pick - 210], p)) {
            append_log(tr(L"gameFolder"));
            return;
        }
        int i = 0;
        while (i < installed.count && _wcsicmp(installed.items[i].exe, c.exe))
            i++;
        if (i == COUNT(installed.items))
            return;
        installed.items[i] = c;
        if (i == installed.count)
            installed.count++;
        selected = i;
    } else if (pick == 201 || pick == 202) {
        all = pick == 202;
        selected = -1;
        captions();
        begin_action(SCAN);
    } else if (pick)
        selected = pick - 1;
    refresh_buttons();
    if (cn_only()) PostMessageW(mainwin, WM_CN_NOTICE, 0, 0);
    InvalidateRect(btn[B_CLIENT - B_THEME], NULL, TRUE);
}
#include "walkthrough.h"

static void command(int id) {
    if (guideLocked) return;
    switch (id) {
    case THEME_SYSTEM:
    case THEME_DARK:
    case THEME_LIGHT:
        theme = id - THEME_SYSTEM;
        colors();
        break;
    case B_CLIENT:
        choose_client();
        break;
    case B_THEME: {
        choose_theme(mainwin, btn[B_THEME - B_THEME]);
        break;
    }
    case B_SCAN:
        begin_action(SCAN);
        break;
    case B_PREF: {
        HMENU m = CreatePopupMenu();
        HMENU releases = CreatePopupMenu();
        add_menu(releases, 1, tr(L"update"), FALSE);
        add_menu(releases, 83, L"MirrorChyan CDK…", FALSE);
        add_menu(releases, 80, L"GitHub Releases", FALSE);
        AppendMenuW(m, MF_POPUP, (UINT_PTR)releases, tr(L"softwareUpdates"));
        add_menu(m, 90, tr(L"guideTitle"), FALSE);
        HMENU lang = CreatePopupMenu();
        const wchar_t *ls[] = {L"English", L"日本語", L"繁體中文", L"简体中文"};
        for (int i = 0; i < 4; i++)
            if (MAINLAND ? (i == 0 || i == 3) : i != 3)
                add_menu(lang, 10 + i, ls[i], language == i);
        AppendMenuW(m, MF_POPUP, (UINT_PTR)lang, tr(L"language"));
        HMENU times = CreatePopupMenu();
        int vals[] = {1, 5, 15, 30, 60, 120, 240, 360, 480};
        for (int i = 0; i < COUNT(vals); i++) {
            wchar_t v[16];
            StringCchPrintfW(v, 16, L"%d", vals[i]);
            add_menu(times, 30 + i, v, minutes == vals[i]);
        }
        AppendMenuW(m, MF_POPUP, (UINT_PTR)times, tr(L"duration"));
        HMENU pri = CreatePopupMenu(), period = CreatePopupMenu();
        const wchar_t *levels[] = {L"normal", L"above", L"high"};
        for (int i = 0; i < 3; i++)
            add_menu(pri, 50 + i, tr(levels[i]), i == priorityIndex);
        AppendMenuW(m, MF_POPUP, (UINT_PTR)pri, tr(L"priority"));
        int step[] = {0, 1, 3, 5, 10, 30, 60};
        for (int i = 0; i < COUNT(step); i++) {
            wchar_t v[40];
            if (i)
                StringCchPrintfW(v, 40, L"%d", step[i]);
            else
                StringCchCopyW(v, 40, L"3 s / 5 s");
            add_menu(period, 60 + i, v, interval == step[i]);
        }
        AppendMenuW(m, MF_POPUP, (UINT_PTR)period, tr(L"interval"));
        add_menu(m, 70, tr(L"csvDir"), csvFolder[0] != 0);
        add_menu(m, 71, tr(L"waitExit"), waitExit);
        add_menu(m, 73, tr(L"forceOnce"), forceOnce);
        add_menu(m, 74, tr(L"detect"), FALSE);
        add_menu(m, 75, tr(L"foxoSetup"), FALSE);
        if (!cn_only())
            add_menu(m, 76, tr(L"launcherCompatibility"), compatibilityMode);
        int k = popup(m, id);
        if (k == 90) {
            if (!guide_open(FALSE)) MessageBoxW(mainwin,tr(L"busy"),tr(L"guideTitle"),MB_OK);
            break;
        }
        if (k == 1)
            update(TRUE);
        else if (k == 83)
            edit_mirror_cdk();
        else if (k == 80) {
            const wchar_t *url = L"https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/latest";
            if ((INT_PTR)ShellExecuteW(mainwin, L"open", url, NULL, NULL, SW_SHOWNORMAL) <= 32)
                show_error(tr(L"browserError"), L"GitHub", url, NULL, FALSE);
        }
        else if (k == 2) {
            SendMessageW(logview, EM_SETSEL, 0, -1);
            SendMessageW(logview, WM_COPY, 0, 0);
        } else if (k == 76 && !cn_only()) {
            if (compatibilityMode && !confirm_disable_compatibility())
                break;
            DWORD value = !compatibilityMode;
            LONG rc = RegSetKeyValueW(HKEY_CURRENT_USER, launchSettingsKey, L"LauncherCompatibility", REG_DWORD,
                                      &value, sizeof(value));
            if (rc == ERROR_SUCCESS) {
                compatibilityMode = value != 0;
                refresh_buttons();
            } else {
                show_error(tr(L"saveLaunchSettingFailed"), tr(L"launcherCompatibility"), NULL, NULL, FALSE);
            }
        } else if (k == 75)
            screen_translation(TRUE);
        else if (k == 74)
            begin_action(REPORT);
        else if (k == 73)
            forceOnce = !forceOnce;
        else if (k == 71)
            waitExit = !waitExit;
        else if (k == 70)
            folder(csvFolder, tr(L"csvDir"));
        else if (k >= 60 && k < 60 + COUNT(step))
            interval = step[k - 60];
        else if (k >= 50 && k < 50 + COUNT(levels))
            priorityIndex = k - 50;
        else if (k >= 30 && k < 30 + COUNT(vals))
            minutes = vals[k - 30];
        else if (k >= 10 && k < 10 + COUNT(ls)) {
            language = k - 10;
            fonts();
            captions();
            StringCchCopyW(status, 190, tr(L"ready"));
            layout();
            RedrawWindow(mainwin, NULL, NULL, RDW_INVALIDATE | RDW_ALLCHILDREN);
        }
        break;
    }
    case B_PREVIEW:
        begin_action(PREVIEW);
        break;
    case B_CLEAN:
        begin_action(CLEAN);
        break;
    case B_TRANSLATE:
        screen_translation(FALSE);
        break;
    case B_PLAY:
        if (cn_only())
            begin_action(selected >= 0 && process_id(installed.items[selected].exe) ? OPTIMIZE : TUNE);
        else
            begin_action(PLAY);
        break;
    case B_RAM: {
        if (busy) break;
        HMENU menu = CreatePopupMenu(), capacity = CreatePopupMenu();
        add_menu(menu, 1, tr(ramKeys[0]), FALSE);
        AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
        wchar_t label[120];
        for (int i = 1; i <= 8; i++) {
            StringCchPrintfW(label, COUNT(label), L"%d MB", i * 1024);
            add_menu(capacity, 20 + i, label, ramMB == i * 1024);
        }
        StringCchPrintfW(label, COUNT(label), L"%s · %d MB", tr(L"ramSize"), ramMB);
        AppendMenuW(menu, MF_POPUP, (UINT_PTR)capacity, label);
        add_menu(menu, 10, tr(L"ramAuto"), ramAuto);
        for (int i = 1; i < COUNT(ramKeys); i++) {
            if (i == 2 || i == 6) AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
            add_menu(menu, i + 1, tr(ramKeys[i]), FALSE);
        }
        int k = popup(menu, id);
        if (k == 10 || (k >= 21 && k <= 28)) {
            if (k == 10) ramAuto = !ramAuto;
            else ramMB = (k - 20) * 1024;
            PostMessageW(mainwin, WM_COMMAND, B_RAM, 0);
        } else if (k >= 1 && k <= COUNT(ramKeys)) {
            ramOp = k - 1;
            begin_action(RAM_CACHE);
        }
        break;
    }
    case B_CACHE: {
        Action a[] = {MOVE, STATUS, INSTALL, HEAL, UNINSTALL};
        act_menu(id, a, COUNT(a));
        break;
    }
    case B_RESTORE: {
        Action a[] = {RESTORE_ALL, RESTORE_POWER, RESTORE_CACHE, RESTORE_PREVIEW};
        act_menu(id, a, COUNT(a));
        break;
    }
    case B_OPT: {
        Action a[] = {TUNE, OPTIMIZE, POWER_ONLY, FOXO};
        act_menu(id, a, COUNT(a));
        break;
    }
    case B_SETUP: {
        Action a[] = {SETUP, REMOVE_SETUP};
        act_menu(id, a, COUNT(a));
        break;
    }
    case B_DIAG:
        begin_action(DIAGNOSTICS);
        break;
    case B_MON:
        begin_action(MONITOR);
        break;
    case B_FOLDER: {
        Path *paths = calloc(64, sizeof(Path));
        if (!paths)
            break;
        size_t n = cache_folders(all, paths, 64);
        HMENU m = CreatePopupMenu();
        for (size_t i = 0; i < n; i++)
            add_menu(m, (int)i + 1, paths[i], FALSE);
        add_menu(m, 99, tr(L"cFolder"), FALSE);
        int k = popup(m, id);
        if (k) {
            const wchar_t *path = k == 99 ? appdir : paths[k - 1];
            if (!directory(path) || (INT_PTR)ShellExecuteW(mainwin, L"open", path, NULL, NULL, SW_SHOWNORMAL) <= 32)
                show_error(tr(L"folderError"), tr(L"location"), path, NULL, FALSE);
        }
        free(paths);
        break;
    }
    case B_LOG_MENU:
        expanded = !expanded;
        SetWindowTextW(btn[B_LOG_MENU - B_THEME], tr(expanded ? L"hideLogMenu" : L"logMenu"));
        layout();
        InvalidateRect(btn[B_LOG_MENU - B_THEME], NULL, TRUE);
        break;
    case B_EXPORT:
        export_log(FALSE);
        break;
    case B_LOG_DIR:
        open_logs();
        break;
    case B_COPY: {
        DWORD first, last;
        SendMessageW(logview, EM_GETSEL, (WPARAM)&first, (LPARAM)&last);
        SendMessageW(logview, EM_SETSEL, 0, -1);
        SendMessageW(logview, WM_COPY, 0, 0);
        SendMessageW(logview, EM_SETSEL, first, last);
        break;
    }
    case B_KEEP: {
        if (cn_only()) break;
        int server = selected_server();
        if (!busy && compatibilityMode && server >= 0 && server != SERVER_CN && server != SERVER_JP)
            keepLauncher[server] = !keepLauncher[server];
        break;
    }
    case B_WSL:
        if (hasWsl)
            wsl = !wsl;
        break;
    case B_AUTO:
        autoscroll = !autoscroll;
        break;
    case B_LESS:
    case B_MORE:
        waitSec = max(15, min(900, waitSec + (id == B_MORE ? 15 : -15)));
        captions();
        break;
    case B_WAIT:
        waitSec = 180;
        captions();
        break;
    case B_CLEAR:
        SetWindowTextW(logview, L"");
        break;
    case B_STOP:
        SetEvent(cancelMonitor);
        break;
    }
    if (id >= B_THEME && id < B_LAST)
        InvalidateRect(btn[id - B_THEME], NULL, FALSE);
}

static void paint_page(HWND wnd, HDC dc) {
    RECT r;
    GetClientRect(wnd, &r);
    if (IsRectEmpty(&r))
        return;
    if (gpu_begin(dc, r)) {
        draw_page(dc);
        if (gpu_finish())
            return;
    }
    HDC mem = CreateCompatibleDC(dc);
    HBITMAP bitmap = CreateCompatibleBitmap(dc, r.right, r.bottom);
    HGDIOBJ old = mem && bitmap ? SelectObject(mem, bitmap) : NULL;
    if (old && old != HGDI_ERROR) {
        draw_page(mem);
        if (!BitBlt(dc, 0, 0, r.right, r.bottom, mem, 0, 0, SRCCOPY))
            draw_page(dc);
        SelectObject(mem, old);
    } else {
        draw_page(dc);
    }
    if (bitmap) DeleteObject(bitmap);
    if (mem) DeleteDC(mem);
}
static LRESULT CALLBACK proc(HWND wnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (guideLocked && (msg == WM_COMMAND || msg == WM_NOTIFY || msg == WM_HOTKEY ||
                        msg == WM_CONTEXTMENU || (msg >= WM_APP && msg < WM_APP + 64))) return 0;
    if (guideLocked && guide && msg == WM_SETFOCUS) { SetFocus(guide_default()); return 0; }
    switch (msg) {
    case WM_CREATE: {
        mainwin = wnd;
        DWORD mode, size = sizeof(mode);
        LSTATUS result = RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, L"LauncherCompatibility",
                                      RRF_RT_REG_DWORD, NULL, &mode, &size);
        compatibilityMode = result != ERROR_SUCCESS || mode != 0;
        dpi = GetDpiForWindow(wnd);
        fonts();
        admin = IsUserAnAdmin();
        SC_HANDLE scm = OpenSCManagerW(NULL, NULL, SC_MANAGER_CONNECT);
        if (scm) {
            SC_HANDLE service = OpenServiceW(scm, L"WslService", SERVICE_QUERY_STATUS);
            if (!service)
                service = OpenServiceW(scm, L"LxssManager", SERVICE_QUERY_STATUS);
            hasWsl = service != NULL;
            if (service)
                CloseServiceHandle(service);
            CloseServiceHandle(scm);
        }
        cancelMonitor = CreateEventW(NULL, TRUE, FALSE, NULL);
        for (int i = 0; i < COUNT(buttons); i++)
            btn[i] = CreateWindowW(L"BUTTON", L"", WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | BS_OWNERDRAW |
                                       WS_TABSTOP, 0, 0, 0, 0, wnd, (HMENU)(INT_PTR)(B_THEME + i), NULL, NULL);
        SetWindowPos(btn[B_PLAY - B_THEME], btn[B_CLIENT - B_THEME], 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        logview = CreateWindowExW(0, MSFTEDIT_CLASS, L"",
                                  WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | WS_TABSTOP | WS_VSCROLL | ES_MULTILINE | ES_READONLY |
                                      ES_AUTOVSCROLL,
                                  0, 0, 0, 0, wnd, NULL, NULL, NULL);
        if (!logview)
            return -1;
        SendMessageW(logview, WM_SETFONT, (WPARAM)logFont, TRUE);
        SendMessageW(logview, EM_EXLIMITTEXT, 0, 500000);
        journal_start();
        logTip = CreateWindowExW(WS_EX_TOPMOST, TOOLTIPS_CLASSW, NULL, WS_POPUP | TTS_ALWAYSTIP, 0, 0, 0, 0,
                                 wnd, NULL, NULL, NULL);
        if (logTip) {
            SetWindowTheme(logTip, L"", L"");
            SendMessageW(logTip, WM_SETFONT, (WPARAM)font, TRUE);
        }
        TOOLINFOW ti = {sizeof(ti)};
        ti.uFlags = TTF_IDISHWND | TTF_SUBCLASS;
        ti.hwnd = wnd;
        ti.uId = (UINT_PTR)btn[B_LOG_MENU - B_THEME];
        ti.lpszText = LPSTR_TEXTCALLBACKW;
        SendMessageW(logTip, TTM_ADDTOOLW, 0, (LPARAM)&ti);
        captions();
        colors();
        layout();
        if (guide) guide_layout();
        refresh_buttons();
        StringCchCopyW(status, 190, tr(L"ready"));
        SetTimer(wnd, 1, 4000, NULL);
        guideLocked = !guide_complete();
        if (guideLocked) {
            if (!guide_open(TRUE)) return -1;
        } else start_dashboard();
        return 0;
    }
    case WM_SIZE:
        layout();
        if (guide) guide_layout();
        return 0;
    case WM_GETMINMAXINFO: {
        MINMAXINFO *p = (MINMAXINFO *)lp;
        p->ptMinTrackSize.x = px(785);
        p->ptMinTrackSize.y = px(605);
        return 0;
    }
    case WM_DPICHANGED: {
        dpi = LOWORD(wp);
        fonts();
        RECT *r = (RECT *)lp;
        SetWindowPos(wnd, NULL, r->left, r->top, r->right - r->left, r->bottom - r->top, SWP_NOZORDER);
        layout();
        if (guide) guide_layout();
        RedrawWindow(wnd, NULL, NULL, RDW_INVALIDATE | RDW_ALLCHILDREN | RDW_FRAME);
        return 0;
    }
    case WM_FONTCHANGE:
    case WM_DISPLAYCHANGE:
    case WM_SETTINGCHANGE:
        if (msg != WM_SETTINGCHANGE || wp == SPI_SETFONTSMOOTHING || wp == SPI_SETFONTSMOOTHINGTYPE ||
            wp == SPI_SETFONTSMOOTHINGCONTRAST || wp == SPI_SETFONTSMOOTHINGORIENTATION) {
            fonts();
            layout();
            if (guide) guide_layout();
            RedrawWindow(wnd, NULL, NULL, RDW_INVALIDATE | RDW_ALLCHILDREN);
        }
        if (!theme)
            colors();
        return 0;
    case WM_TIMER:
        InvalidateRect(wnd, NULL, FALSE);
        return 0;
    case WM_MEASUREITEM: {
        MEASUREITEMSTRUCT *m = (MEASUREITEMSTRUCT *)lp;
        if (m->CtlType != ODT_MENU || !m->itemData)
            break;
        const MenuLabel *item = (MenuLabel *)m->itemData;
        m->itemWidth = px(text_width(item->text) + 48);
        m->itemHeight = px(item->separator ? 7 : 30);
        return TRUE;
    }
    case WM_DRAWITEM:
        if (((DRAWITEMSTRUCT *)lp)->CtlType == ODT_MENU) {
            if (((DRAWITEMSTRUCT *)lp)->itemData)
                paint_item((DRAWITEMSTRUCT *)lp, draw_menu_item);
            return TRUE;
        }
        paint_item((DRAWITEMSTRUCT *)lp, draw_button);
        return TRUE;
    case WM_PRINTCLIENT:
        paint_page(wnd, (HDC)wp);
        return 0;
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dc = BeginPaint(wnd, &ps);
        paint_page(wnd, dc);
        EndPaint(wnd, &ps);
        return 0;
    }
    case WM_NOTIFY: {
        NMHDR *nm = (NMHDR *)lp;
        if (nm && nm->hwndFrom == logTip && nm->code == TTN_GETDISPINFOW) {
            ((NMTTDISPINFOW *)lp)->lpszText = (LPWSTR)tr(expanded ? L"hideLogMenu" : L"logMenu");
            return 0;
        }
        break;
    }
    case WM_COMMAND:
        if (HIWORD(wp) == BN_CLICKED)
            command(LOWORD(wp));
        return 0;
    case WM_CN_NOTICE:
        if (cn_only()) {
            static BOOL shown;
            if (!shown) {
                shown = TRUE;
                prompt(tr(L"cnLaunchPaused"), tr(L"cnLaunchAdvice"), NULL, NULL, NULL, NULL, TRUE);
            }
        }
        return 0;
    case WM_LOG:
        append_log((const wchar_t *)lp);
        free((void *)lp);
        return 0;
    case WM_DONE:
        if (active == SCAN) {
            Client old = {0};
            if (selected >= 0)
                old = installed.items[selected];
            installed = pending;
            selected = !old.exe[0] && installed.count == 1 ? 0 : -1;
            for (int i = 0; i < installed.count; i++) {
                if (!_wcsicmp(old.exe, installed.items[i].exe))
                    selected = i;
                say(L"%s  ·  %s", installed.items[i].key, installed.items[i].exe);
            }
        }
        stats = pendingStats;
        statsOK = computedOK;
        busy = FALSE;
        StringCchPrintfW(status, 190, L"%s   ·   %s", tr(actionKey[active]),
                         tr(wp                      ? L"complete"
                            : lp == ERROR_CANCELLED ? L"cancelled"
                                                    : L"failed"));
        append_log(status);
        refresh_buttons();
        if (active == SCAN && cn_only()) PostMessageW(wnd, WM_CN_NOTICE, 0, 0);
        InvalidateRect(btn[B_CLIENT - B_THEME], NULL, TRUE);
        if (!wp && lp != ERROR_CANCELLED)
            export_log(TRUE);
        return 0;
    case WM_VERSION: {
        MirrorRequest *job = pendingUpdate;
        LONG completion = job ? InterlockedExchange(&job->completion, 0) : 0;
        if (!completion)
            return 0;
        pendingUpdate = NULL;
        updating = FALSE;
        wp = (WPARAM)(completion - 1);
        BOOL notify = showCheckResult || job->manual;
        showCheckResult = FALSE;
        if (closeAfterUpdate) {
            CloseHandle(job->cancelCheck);
            free(job);
            PostMessageW(wnd, WM_CLOSE, 0, 0);
            return 0;
        }
        if (wp == 5 && job) {
            ErrorView view = {.title = tr(L"softwareUpdates"), .message = *job->notes ? job->notes : tr(L"new"),
                              .action = tr(L"installMirror"), .pathLabel = L"MirrorChyan", .path = job->version,
                              .secondary = tr(L"viewRelease"), .releaseNotes = TRUE};
            INT_PTR choice = present_prompt(&view);
            if (choice == IDC_ERROR_FOLDER) {
                wchar_t url[256];
                if (SUCCEEDED(StringCchPrintfW(url, COUNT(url),
                        L"https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases/tag/%s", job->version)) &&
                    (INT_PTR)ShellExecuteW(wnd, L"open", url, NULL, NULL, SW_SHOWNORMAL) <= 32)
                    show_error(tr(L"browserError"), L"GitHub", url, NULL, FALSE);
            }
            BOOL accept = choice == IDYES;
            if (accept) {
                DWORD bytes = 0;
                if (RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK", RRF_RT_REG_BINARY,
                                 NULL, NULL, &bytes) != ERROR_SUCCESS || !bytes)
                    accept = edit_mirror_cdk() &&
                        RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK", RRF_RT_REG_BINARY,
                                     NULL, NULL, &bytes) == ERROR_SUCCESS && bytes;
            }
            if (accept && busy)
                say(L"%s", tr(L"updateBusy"));
            if (accept && !busy && SUCCEEDED(StringCchCopyW(job->destination, CAP, appdir))) {
                job->manual = TRUE;
                start_update(job);
                return 0;
            }
        }
        if (!wp && job->destination[0]) {
            say(L"%s", tr(L"updateInstalled"));
            if (prompt(tr(L"softwareUpdates"), tr(L"updateInstalled"), tr(L"restartNow"), NULL, NULL, NULL, FALSE)) {
                if ((INT_PTR)ShellExecuteW(wnd, L"open", self, NULL, appdir, SW_SHOWNORMAL) > 32)
                    PostMessageW(wnd, WM_CLOSE, 0, 0);
                else
                    show_error(tr(L"failed"), tr(L"location"), self, NULL, FALSE);
            }
        }
        if (wp == 4 && edit_mirror_cdk()) {
            DWORD bytes = 0;
            if (RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, L"MirrorCDK", RRF_RT_REG_BINARY,
                             NULL, NULL, &bytes) == ERROR_SUCCESS && bytes) {
                start_update(job);
                return 0;
            }
        }
        CloseHandle(job->cancelCheck);
        free(job);
        if (wp == 3 && notify)
            prompt(tr(L"softwareUpdates"), tr(L"currentRelease"), NULL, L"MirrorChyan", OPT_VER, NULL, FALSE);
        const wchar_t *issue = wp == 2 ? L"failed" : wp == 6 ? L"updateTimeout" : wp == 7 ? L"updateConflict" :
            wp == 8 ? L"updateBusy" : wp == 9 ? L"updateRecovery" : wp == 10 ? L"keyExpired" :
            wp == 11 ? L"keyQuota" : wp == 12 ? L"keyType" : wp == 13 ? L"keyBlocked" :
            wp == 14 ? L"noMirrorRelease" : NULL;
        if (issue && (notify || wp == 9) && prompt(tr(L"update"), tr(issue),
                          tr(L"viewRelease"), NULL, NULL, NULL, FALSE)) {
            const wchar_t *url = MAINLAND
                ? L"https://github.com/ExpGiftia/azur-promilia-optimizer-cn/releases"
                : L"https://github.com/ExpGiftia/azur-promilia-optimizer/releases/latest";
            if ((INT_PTR)ShellExecuteW(wnd, L"open", url, NULL, NULL, SW_SHOWNORMAL) <= 32)
                show_error(tr(L"browserError"), L"GitHub", url, NULL, FALSE);
        }
        return 0;
    }
    case WM_CLOSE:
        if (busy) {
            prompt(tr(L"working"), tr(L"busy"), NULL, NULL, NULL, NULL, FALSE);
            return 0;
        }
        if (updating) {
            if (pendingUpdate->destination[0] &&
                !prompt(tr(L"softwareUpdates"), tr(L"cancelUpdateHint"), tr(L"cancelUpdateExit"),
                        NULL, NULL, NULL, FALSE))
                return 0;
            closeAfterUpdate = TRUE;
            SetEvent(pendingUpdate->cancelCheck);
            ShowWindow(wnd, SW_HIDE);
            return 0;
        }
        DestroyWindow(wnd);
        return 0;
    case WM_DESTROY:
        gpu_close();
        journal_end();
        release_rounded();
        KillTimer(wnd, 1);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(wnd, msg, wp, lp);
}
int WINAPI wWinMain(HINSTANCE h, HINSTANCE previous, PWSTR cmd, int show) {
    (void)previous;
    (void)cmd;
    SetDllDirectoryW(L"");
    DWORD moduleLen = GetModuleFileNameW(NULL, self, CAP);
    if (!moduleLen || moduleLen >= CAP || FAILED(StringCchCopyW(appdir, CAP, self)) ||
        !PathRemoveFileSpecW(appdir) || !integrity_start(appdir, self)) {
        if (!cmd || !*cmd)
            MessageBoxW(NULL, DEFAULT_LANGUAGE == 3
                ? L"启动自检失败。请从官方发布页重新下载完整 ZIP，解压到新目录，保留 Optimizer.exe、SHA256SUMS.txt 和 SHA256SUMS.txt.p7s。"
                : L"Integrity check failed. Extract the complete official ZIP to a new folder. Keep Optimizer.exe, SHA256SUMS.txt and SHA256SUMS.txt.p7s together.",
                L"Azur Promilia Optimizer", MB_ICONERROR | MB_OK);
        return ERROR_INVALID_DATA;
    }
    int argc = 0;
    wchar_t **args = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!args) return ERROR_INVALID_PARAMETER;
    // ShellExecute callers may add quotes or trailing spaces to the raw command line.
    if (argc == 2 && !wcscmp(args[1], L"--verify-package")) {
        LocalFree(args);
        return 0;
    }
    resource_text(h, 101);
    resource_text(h, 102);
    CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    if (argc > 1) {
        int code;
        if (argc == 2 && !wcscmp(args[1], L"--ram-cache-smoke")) {
            Job test = {0};
            test.action = RAM_CACHE;
            test.ramMB = 1024;
            code = run_ram_cache(&test) ? 0 : 1;
        } else code = worker_entry(argc, args);
        LocalFree(args);
        CoUninitialize();
        return code;
    }
    LocalFree(args);
    load_ui_fonts(h);
    LoadLibraryExW(L"Msftedit.dll", NULL, LOAD_LIBRARY_SEARCH_SYSTEM32);
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSEXW wc = {sizeof(wc)};
    wc.hInstance = h;
    wc.lpfnWndProc = proc;
    wc.hCursor = LoadCursorW(NULL, IDC_ARROW);
    wc.hIcon = (HICON)LoadImageW(h, MAKEINTRESOURCEW(IDI_OPTIMIZER), IMAGE_ICON,
                                GetSystemMetrics(SM_CXICON), GetSystemMetrics(SM_CYICON), LR_SHARED);
    wc.hIconSm = (HICON)LoadImageW(h, MAKEINTRESOURCEW(IDI_OPTIMIZER), IMAGE_ICON,
                                  GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_SHARED);
    wc.lpszClassName = L"ExpGiftia.Optimizer.Dashboard";
    RegisterClassExW(&wc);
    int sysdpi = GetDpiForSystem();
    RECT area;
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &area, 0);
    int w = min(MulDiv(970, sysdpi, 96), area.right - area.left),
        ht = min(MulDiv(765, sysdpi, 96), area.bottom - area.top);
    HWND win = CreateWindowExW(0, wc.lpszClassName, tr(L"title"), WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
                               area.left + (area.right - area.left - w) / 2,
                               area.top + (area.bottom - area.top - ht) / 2, w, ht, NULL, NULL, h, NULL);
    if (!win) {
        release_faces();
        unload_ui_fonts();
        CoUninitialize();
        return 1;
    }
    ShowWindow(win, show);
    MSG m;
    while (GetMessageW(&m, NULL, 0, 0) > 0)
        if (guideLocked && guide && m.message == WM_KEYDOWN &&
            (m.wParam == VK_RETURN || m.wParam == VK_ESCAPE || m.wParam == VK_SPACE)) {
            if (m.wParam == VK_ESCAPE && guideWarning) SendMessageW(guideNext,BM_CLICK,0,0);
            else if (!(m.lParam & (1L << 30)) && m.wParam != VK_ESCAPE &&
                (GetFocus() == guideNext || GetFocus() == guideBack))
                SendMessageW(GetFocus(),BM_CLICK,0,0);
        } else if (!IsDialogMessageW(guideLocked && guide ? guide : win, &m)) {
            TranslateMessage(&m);
            DispatchMessageW(&m);
        }
    release_faces();
    unload_ui_fonts();
    CoUninitialize();
    return 0;
}
