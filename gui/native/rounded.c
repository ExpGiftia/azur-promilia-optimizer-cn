#include "optimizer.h"

// The four corners are reused at native resolution. Flat interiors stay ordinary GDI fills.
static struct {
    int diameter;
    COLORREF color;
    HBITMAP bitmap;
} tiles[32];
static unsigned nextTile;
static HDC tileDC;

static HBITMAP circle_tile(int d, COLORREF color) {
    for (int i = 0; i < COUNT(tiles); ++i)
        if (tiles[i].bitmap && tiles[i].diameter == d && tiles[i].color == color)
            return tiles[i].bitmap;

    BITMAPINFO info = {0};
    info.bmiHeader = (BITMAPINFOHEADER){sizeof(BITMAPINFOHEADER), d, -d, 1, 32, BI_RGB};
    uint32_t *pixels = NULL;
    HBITMAP tile = CreateDIBSection(NULL, &info, DIB_RGB_COLORS, (void **)&pixels, NULL, 0);
    if (!tile)
        return NULL;
    // Coordinates in sixteenths of a pixel put eight sample centers along each axis.
    int radius = 8 * d;
    for (int y = 0; y < (d + 1) / 2; ++y) {
        for (int x = 0; x < (d + 1) / 2; ++x) {
            int dx = radius - 16 * x, dy = radius - 16 * y, hits = 0;
            if (dx * dx + dy * dy <= radius * radius) {
                hits = 64;
            } else {
                for (int sy = 1; sy < 16; sy += 2)
                    for (int sx = 1; sx < 16; sx += 2)
                        hits += (dx - sx) * (dx - sx) + (dy - sy) * (dy - sy) <= radius * radius;
            }
            uint32_t a = (255 * hits + 32) / 64;
            uint32_t pixel = (a << 24) | (((GetRValue(color) * a + 127) / 255) << 16) |
                             (((GetGValue(color) * a + 127) / 255) << 8) | ((GetBValue(color) * a + 127) / 255);
            pixels[y * d + x] = pixels[y * d + d - x - 1] = pixel;
            pixels[(d - y - 1) * d + x] = pixels[(d - y - 1) * d + d - x - 1] = pixel;
        }
    }
    unsigned slot = nextTile++ % COUNT(tiles);
    if (tiles[slot].bitmap)
        DeleteObject(tiles[slot].bitmap);
    tiles[slot].diameter = d;
    tiles[slot].color = color;
    return tiles[slot].bitmap = tile;
}

BOOL fill_rounded(HDC dc, RECT r, COLORREF color, int d) {
    if (!tileDC)
        tileDC = CreateCompatibleDC(NULL);
    HBITMAP tile = tileDC ? circle_tile(d, color) : NULL;
    HGDIOBJ old = tile ? SelectObject(tileDC, tile) : NULL;
    if (!old || old == HGDI_ERROR)
        return FALSE;
    int corner = d / 2;
    RECT center = {r.left + corner, r.top, r.right - corner, r.bottom};
    RECT middle = {r.left, r.top + corner, r.right, r.bottom - corner};
    HBRUSH brush = GetStockObject(DC_BRUSH);
    SetDCBrushColor(dc, color);
    FillRect(dc, &center, brush);
    FillRect(dc, &middle, brush);
    BLENDFUNCTION blend = {AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    BOOL ok = TRUE;
    for (int y = 0; y < 2; ++y)
        for (int x = 0; x < 2; ++x)
            if (!GdiAlphaBlend(dc, x ? r.right - corner : r.left, y ? r.bottom - corner : r.top, corner, corner,
                               tileDC, x ? d - corner : 0, y ? d - corner : 0, corner, corner, blend))
                ok = FALSE;
    SelectObject(tileDC, old);
    return ok;
}

void release_rounded(void) {
    if (tileDC)
        DeleteDC(tileDC);
    for (int i = 0; i < COUNT(tiles); ++i)
        if (tiles[i].bitmap)
            DeleteObject(tiles[i].bitmap);
}
