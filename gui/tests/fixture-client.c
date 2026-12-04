#include <windows.h>
#include <shlwapi.h>
#include <strsafe.h>
/* Private GUI processes used by the integration test, never installed. */
int WINAPI wWinMain(HINSTANCE h, HINSTANCE prev, PWSTR args, int show) {
    wchar_t dir[MAX_PATH], name[128], p[MAX_PATH], other[MAX_PATH];
    GetModuleFileNameW(NULL, dir, MAX_PATH);
    StringCchCopyW(name, 128, PathFindFileNameW(dir));
    PathRemoveFileSpecW(dir);
    PathCombineW(p, dir, L".fixture");
    if (GetFileAttributesW(p) == INVALID_FILE_ATTRIBUTES)
        return 2;
    if (!_wcsicmp(name, L"python.exe"))
        return wcsstr(args, L"-c ") ? 0 : 1;
    if (!_wcsicmp(name, L"Foxo.exe")) {
        wchar_t cwd[MAX_PATH];
        if (*args || !GetCurrentDirectoryW(MAX_PATH, cwd) || _wcsicmp(cwd, dir))
            return 5;
    }
    BOOL launcher = StrStrIW(name, L"launcher") != NULL;
    if (launcher || !_wcsnicmp(name, L"AzurPromilia", 11)) {
        wchar_t cwd[MAX_PATH];
        if (!GetCurrentDirectoryW(MAX_PATH, cwd) || _wcsicmp(cwd, dir))
            return 6;
        const wchar_t *expected = L"";
        if (launcher && !_wcsicmp(name, L"launcher.exe"))
            expected = L"source=2";
        if (!launcher) {
            PathCombineW(p, dir, L"direct-game");
            if (GetFileAttributesW(p) != INVALID_FILE_ATTRIBUTES)
                expected = L"-start=azurpromilia_launcher";
        }
        if (wcscmp(args, expected))
            return 3;
    }
    if (launcher) {
        PathCombineW(p, dir, L"spawn-game");
        if (GetFileAttributesW(p) != INVALID_FILE_ATTRIBUTES) {
            const wchar_t *game = StrStrIW(name, L"JP") ? L"AzurPromiliaJP.exe"
                                  : StrStrIW(name, L"TW") ? L"AzurPromiliaTW.exe"
                                  : StrStrIW(name, L"Nexon") ? L"AzurPromiliaKR.exe"
                                                             : L"AzurPromilia.exe";
            PathCombineW(other, dir, game);
            STARTUPINFOW si = {sizeof(si)};
            PROCESS_INFORMATION pi;
            wchar_t cmd[MAX_PATH + 3];
            if (FAILED(StringCchPrintfW(cmd, ARRAYSIZE(cmd), L"\"%s\"", other)))
                return 4;
            if (!CreateProcessW(other, cmd, NULL, NULL, FALSE, 0, NULL, dir, &si, &pi))
                return 4;
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
        }
    }
    HWND w = CreateWindowW(L"STATIC", L"Optimizer isolated client", WS_OVERLAPPEDWINDOW, 0, 0, 180, 90, NULL,
                           NULL, h, NULL);
    ShowWindow(w, SW_SHOWMINNOACTIVE);
    ULONGLONG end = GetTickCount64() + 45000;
    while (IsWindow(w) && GetTickCount64() < end) {
        MSG m;
        while (PeekMessageW(&m, NULL, 0, 0, PM_REMOVE)) {
            TranslateMessage(&m);
            DispatchMessageW(&m);
        }
        Sleep(20);
    }
    return 0;
}
