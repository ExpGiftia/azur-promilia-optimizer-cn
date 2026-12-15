#pragma once
#include <windows.h>

void load_ui_fonts(HMODULE module);
void unload_ui_fonts(void);
BOOL foxo_icon_loaded(void);
const wchar_t *ui_font_family(int language, int weight);

HFONT ui_face(const wchar_t *name, int size, int dpi, int weight);
