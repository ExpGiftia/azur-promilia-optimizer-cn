#include "optimizer.h"
Path appdir, self;
HWND mainwin;
HANDLE cancelMonitor;
int language = DEFAULT_LANGUAGE;
BOOL pathjoin(Path out, const wchar_t *dir, const wchar_t *name) {
    if (!dir || !*dir || !name)
        return FALSE;
    return SUCCEEDED(
        StringCchPrintfW(out, CAP, L"%s%s%s", dir, dir[wcslen(dir) - 1] == L'\\' ? L"" : L"\\", name));
}
BOOL directory(const wchar_t *p) {
    DWORD a = GetFileAttributesW(p);
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}
BOOL file(const wchar_t *p) {
    DWORD a = GetFileAttributesW(p);
    return a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY);
}
void say(const wchar_t *fmt, ...) {
    wchar_t line[2600];
    va_list args;
    va_start(args, fmt);
    StringCchVPrintfW(line, COUNT(line), fmt, args);
    va_end(args);
    if (mainwin) {
        wchar_t *s = _wcsdup(line);
        if (s && !PostMessageW(mainwin, WM_LOG, 0, (LPARAM)s))
            free(s);
    } else
        OutputDebugStringW(line);
}
BOOL failure(const wchar_t *where, DWORD err) {
    wchar_t buf[512] = L"";
    FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, err, 0, buf, COUNT(buf),
                   NULL);
    say(L"%s  [%lu] %s", where, err, buf);
    SetLastError(err);
    return FALSE;
}
BOOL wait_process(HANDLE process, DWORD milliseconds, const wchar_t *name) {
    DWORD wait = WaitForSingleObject(process, milliseconds);
    if (wait == WAIT_OBJECT_0)
        return TRUE;
    if (wait == WAIT_TIMEOUT) {
        /* 外部程序卡死时结束它并保留明确错误，避免整个优化流程永久挂起。 */
        TerminateProcess(process, ERROR_TIMEOUT);
        WaitForSingleObject(process, 5000);
        return failure(name, ERROR_TIMEOUT);
    }
    return failure(name, GetLastError());
}
BOOL run_system(const wchar_t *name, const wchar_t *args, DWORD *code) {
    Path sys, exe;
    wchar_t cmd[4096];
    GetSystemDirectoryW(sys, CAP);
    if (!pathjoin(exe, sys, name) || FAILED(StringCchPrintfW(cmd, COUNT(cmd), L"\"%s\" %s", exe, args)))
        return FALSE;
    STARTUPINFOW si = {sizeof(si)};
    PROCESS_INFORMATION pi = {0};
    if (!CreateProcessW(exe, cmd, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi))
        return failure(name, GetLastError());
    BOOL finished = wait_process(pi.hProcess, WAIT_SYSTEM_MS, name);
    DWORD result = 1;
    GetExitCodeProcess(pi.hProcess, &result);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    if (code)
        *code = result;
    return finished && (result == 0 || failure(name, result));
}
