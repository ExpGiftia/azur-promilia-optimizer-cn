#pragma once
#include <windows.h>

void load_ui_fonts(HMODULE module);
void unload_ui_fonts(void);
const wchar_t *ui_font_family(int language, int weight);
