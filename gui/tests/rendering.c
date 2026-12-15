#include "optimizer.h"
#include "gpu.h"
#include "fonts.h"

// Link the normal GUI resources, fonts.c and gpu.c. Exercise identical fonts and pixel positions on both paths.
const wchar_t *tr(const wchar_t *key) { return key; }
void say(const wchar_t *format, ...) { (void)format; }
typedef struct {
    HDC dc;
    HBITMAP bitmap;
    HGDIOBJ old;
    DWORD *bits;
} Sample;
static BOOL create_sample(Sample *s, int width, int height) {
    BITMAPINFO info = {0};
    info.bmiHeader = (BITMAPINFOHEADER){sizeof(BITMAPINFOHEADER), width, -height, 1, 32, BI_RGB};
    s->dc = CreateCompatibleDC(NULL);
    s->bitmap = CreateDIBSection(NULL, &info, DIB_RGB_COLORS, (void **)&s->bits, NULL, 0);
    if (!s->dc || !s->bitmap)
        return FALSE;
    s->old = SelectObject(s->dc, s->bitmap);
    return s->old && s->old != HGDI_ERROR;
}
static void release_sample(Sample *s) {
    if (s->old)
        SelectObject(s->dc, s->old);
    if (s->bitmap)
        DeleteObject(s->bitmap);
    if (s->dc)
        DeleteDC(s->dc);
}
static void fill(HDC dc, RECT r, COLORREF color) {
    if (!gpu_fill(dc, r, color, 0)) {
        SetDCBrushColor(dc, color);
        FillRect(dc, &r, GetStockObject(DC_BRUSH));
    }
}
static void label(HDC dc, RECT r, const wchar_t *s, HFONT font, COLORREF color, UINT flags) {
    if (!gpu_label(dc, r, s, font, color, flags)) {
        SelectObject(dc, font);
        SetTextColor(dc, color);
        SetBkMode(dc, TRANSPARENT);
        DrawTextW(dc, s, -1, &r, flags);
    }
}
static int resource_for_text(int language, int weight) {
    HMODULE module = GetModuleHandleW(NULL);
    int first = language == 2 ? 206 : language == 1 ? 203 : 200;
    if (!language && !FindResourceW(module, MAKEINTRESOURCEW(first), RT_RCDATA))
        first = 203;
    return first + (weight == 400 ? 0 : weight == 600 ? 1 : 2);
}
static BOOL matches_embedded_font(HDC dc, int id) {
    HMODULE module = GetModuleHandleW(NULL);
    HRSRC res = FindResourceW(module, MAKEINTRESOURCEW(id), RT_RCDATA);
    if (!res) return FALSE;
    const BYTE *data = LockResource(LoadResource(module, res));
    DWORD bytes = SizeofResource(module, res);
    if (!data || bytes < 12) return FALSE;
    unsigned tables = data[4] * 256 + data[5];
    for (unsigned i = 0; i < tables && 12 + 16 * (i + 1) <= bytes; i++) {
        const BYTE *entry = data + 12 + 16 * i;
        if (memcmp(entry, "head", 4)) continue;
        DWORD off = ((DWORD)entry[8] << 24) | ((DWORD)entry[9] << 16) | (entry[10] << 8) | entry[11];
        BYTE head[54];
        return off <= bytes && sizeof(head) <= bytes - off &&
               GetFontData(dc, 0x64616568, 0, head, sizeof(head)) == sizeof(head) &&
               !memcmp(head, data + off, sizeof(head));
    }
    return FALSE;
}
static BOOL compare(Sample *a, Sample *b, int dpi, BOOL dark, const wchar_t *text, const wchar_t *family,
                    int weight, int resource) {
    RECT area = {7, 5, 599, 235}, row = {15, 12, 580, 115}, clipped = {17, 120, 156, 228};
    RECT cover = {105, 55, 125, 70};
    COLORREF bg = dark ? RGB(25, 25, 28) : RGB(244, 245, 248);
    COLORREF fg = dark ? RGB(244, 244, 248) : RGB(26, 29, 38);
    HFONT font = ui_face(family, resource == 210 ? 19 : 14, dpi, weight);
    UINT flags = DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS | DT_NOPREFIX;
    if (!font || !gpu_begin(a->dc, area))
        return FALSE;
    HGDIOBJ probe = SelectObject(b->dc, font);
    BYTE os2[6];
    wchar_t actual[LF_FACESIZE];
    // GDI may translate the face name. Verify the actual font data and weight.
    BOOL match = GetTextFaceW(b->dc, LF_FACESIZE, actual) &&
                 GetFontData(b->dc, 0x322f534f, 0, os2, sizeof(os2)) == sizeof(os2) &&
                 (os2[4] * 256 + os2[5]) == weight &&
                 matches_embedded_font(b->dc, resource);
    if (resource == 210) {
        WORD glyph = 0xffff;
        match = match && GetGlyphIndicesW(b->dc, text, 1, &glyph, GGI_MARK_NONEXISTING_GLYPHS) == 1 && glyph != 0xffff && glyph != 0;
    }
    SelectObject(b->dc, probe);
    if (!match) fwprintf(stderr, L"Expected bundled face %ls at %d, selected %ls\n", family, weight, actual);
    fill(a->dc, area, bg);
    label(a->dc, row, text, font, fg, flags);
    fill(a->dc, cover, bg); // Check that a later shape still covers the earlier text.
    label(a->dc, clipped, text, font, fg, flags);
    BOOL ok = gpu_finish();
    HGDIOBJ old = SelectObject(b->dc, font);
    SetBkMode(b->dc, TRANSPARENT);
    SetTextColor(b->dc, fg);
    HBRUSH brush = CreateSolidBrush(bg);
    FillRect(b->dc, &area, brush);
    DrawTextW(b->dc, text, -1, &row, flags);
    FillRect(b->dc, &cover, brush);
    DrawTextW(b->dc, text, -1, &clipped, flags);
    GdiFlush();
    unsigned changed = 0, wrong = 0, edges = 0;
    DWORD empty = b->bits[6 * 608 + 8] & 0xffffff;
    for (int y = area.top; y < area.bottom; ++y)
        for (int x = area.left; x < area.right; ++x) {
            DWORD src = a->bits[y * 608 + x] & 0xffffff, ref = b->bits[y * 608 + x] & 0xffffff;
            changed += ref != empty;
            unsigned gray = (ref >> 8) & 255;
            if (gray > 45 && gray < 225) ++edges;
            wrong += src != ref;
        }
    if (!ok || wrong || changed < 30 || !edges)
        fwprintf(stderr, L"DPI %d dark=%d mismatch=%u ink=%u edges=%u\n", dpi, dark, wrong, changed, edges);
    SelectObject(b->dc, old);
    DeleteObject(brush);
    SelectObject(a->dc, GetStockObject(SYSTEM_FONT));
    DeleteObject(font);
    return match && ok && !wrong && changed >= 30 && edges;
}
int wmain(void) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    load_ui_fonts(GetModuleHandleW(NULL));
    Sample a = {0}, b = {0};
    int result = 1;
    if (create_sample(&a, 608, 240) && create_sample(&b, 608, 240)) {
        const wchar_t *labels[] = {L"Optimize & launch game", L"最適化してゲームを起動", L"最佳化並啟動遊戲",
                                   L"优化并启动游戏"};
        const int locales[] = {0, 3};
        const int weights[] = {400, 600, 700};
        int scales[385];
        for (int i = 0; i < COUNT(scales); ++i) scales[i] = 96 + i;
        result = 0;
        for (unsigned i = 0; i < COUNT(scales); ++i)
            for (unsigned j = 0; j < COUNT(locales); ++j)
                for (int dark = 0; dark <= 1; ++dark)
                    for (unsigned w = 0; w < COUNT(weights); ++w)
                        if (!compare(&a, &b, scales[i], dark, labels[locales[j]], ui_font_family(locales[j], weights[w]),
                                     weights[w], resource_for_text(locales[j], weights[w])))
                            result = 1;
        for (unsigned i = 0; i < COUNT(scales); ++i)
            for (int dark = 0; dark <= 1; ++dark)
                if (!compare(&a, &b, scales[i], dark, L"\uE001", L"Azur Foxo Button", 400, 210))
                    result = 1;
    }
    gpu_close();
    release_sample(&b);
    release_sample(&a);
    unload_ui_fonts();
    if (!result)
        puts("PASS Foxo outline and native text pixel parity: all edition languages x 3 weights x 385 DPI settings (96 through 480) x 2 themes, with clipping and "
             "overlap");
    return result;
}
