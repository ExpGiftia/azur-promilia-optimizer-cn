#include "fonts.h"

// IDs in resources.rc are grouped by region, then by weight (400, 600, 700).
typedef struct {
    int resource;
    const wchar_t *regular, *semibold;
    HANDLE handles[3];
} FontRegion;
static FontRegion regions[] = {
    {200, L"Azur UI CN", L"Azur UI CN Semibold"},
    {203, L"Azur UI JP", L"Azur UI JP Semibold"},
    {206, L"Azur UI TW", L"Azur UI TW Semibold"}
};

static HANDLE foxoIcon;

static HANDLE load_font_resource(HMODULE module, int id) {
    HRSRC resource = FindResourceW(module, MAKEINTRESOURCEW(id), RT_RCDATA);
    HGLOBAL data = resource ? LoadResource(module, resource) : NULL;
    DWORD count = 0;
    return data ? AddFontMemResourceEx(LockResource(data), SizeofResource(module, resource), NULL, &count) : NULL;
}

void load_ui_fonts(HMODULE module) {
    for (int i = 0; i < ARRAYSIZE(regions); ++i)
        for (int w = 0; w < 3; ++w)
            regions[i].handles[w] = load_font_resource(module, regions[i].resource + w);
    foxoIcon = load_font_resource(module, 210);
}

BOOL foxo_icon_loaded(void) { return foxoIcon != NULL; }

const wchar_t *ui_font_family(int language, int weight) {
    int index = language == 1 ? 1 : language == 2 ? 2 : 0;
    // English shares the edition's default regional face; its Latin design is identical.
    if (language == 0 && !regions[0].handles[0])
        index = 1;
    const FontRegion *region = &regions[index];
    int slot = weight == FW_SEMIBOLD ? 1 : weight == FW_BOLD ? 2 : 0;
    if (region->handles[slot])
        return slot == 1 ? region->semibold : region->regular;
    const wchar_t *fallbacks[] = {L"Segoe UI", L"Yu Gothic UI", L"Microsoft JhengHei UI", L"Microsoft YaHei UI"};
    return fallbacks[language];
}

void unload_ui_fonts(void) {
    if (foxoIcon) {
        RemoveFontMemResourceEx(foxoIcon);
        foxoIcon = NULL;
    }
    for (int i = 0; i < ARRAYSIZE(regions); ++i)
        for (int w = 0; w < 3; ++w)
            if (regions[i].handles[w]) {
                RemoveFontMemResourceEx(regions[i].handles[w]);
                regions[i].handles[w] = NULL;
            }
}

// Rasterize at the destination DPI. Do not rescale glyph bitmaps or use
// subpixel color on a display configured for grayscale smoothing.
HFONT ui_face(const wchar_t *name, int size, int dpi, int weight) {
    UINT mode = 0;
    BOOL smooth = FALSE;
    BOOL lcd = SystemParametersInfoW(SPI_GETFONTSMOOTHING, 0, &smooth, 0) && smooth &&
               SystemParametersInfoW(SPI_GETFONTSMOOTHINGTYPE, 0, &mode, 0) && mode == FE_FONTSMOOTHINGCLEARTYPE;
    return CreateFontW(-max(1, MulDiv(size, dpi, 96)), 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET,
                       OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, lcd ? CLEARTYPE_NATURAL_QUALITY : ANTIALIASED_QUALITY,
                       DEFAULT_PITCH, name);
}
