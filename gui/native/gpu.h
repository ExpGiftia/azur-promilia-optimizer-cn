#pragma once
#include <windows.h>

// All calls run on the UI thread. A failed frame must be repainted with the native drawing path.
BOOL gpu_begin(HDC dc, RECT bounds);
BOOL gpu_fill(HDC dc, RECT rect, COLORREF color, int diameter);
BOOL gpu_label(HDC dc, RECT rect, const wchar_t *text, HFONT font, COLORREF color, UINT flags);
BOOL gpu_finish(void);
void gpu_close(void);
