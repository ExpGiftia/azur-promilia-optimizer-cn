#include "optimizer.h"
#include <sddl.h>

// Keep validated files locked during the worker wait. Never run a script from the working directory.
static HANDLE materialize(WORD id, const wchar_t *path) {
    HRSRC res = FindResourceW(NULL, MAKEINTRESOURCEW(id), RT_RCDATA);
    if (!res) return INVALID_HANDLE_VALUE;
    DWORD size = SizeofResource(NULL, res), written = 0;
    const void *bytes = LockResource(LoadResource(NULL, res));
    if (!bytes || !size) return INVALID_HANDLE_VALUE;
    HANDLE f = CreateFileW(path, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
    if (f == INVALID_HANDLE_VALUE) return f;
    BOOL ok = WriteFile(f, bytes, size, &written, NULL) && written == size;
    CloseHandle(f);
    if (!ok) return INVALID_HANDLE_VALUE;
    f = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (f == INVALID_HANDLE_VALUE) return f;
    HANDLE map = CreateFileMappingW(f, NULL, PAGE_READONLY, 0, 0, NULL);
    const void *view = map ? MapViewOfFile(map, FILE_MAP_READ, 0, 0, size) : NULL;
    ok = view && GetFileSize(f, NULL) == size && !memcmp(bytes, view, size);
    if (view) UnmapViewOfFile(view);
    if (map) CloseHandle(map);
    if (!ok) {
        CloseHandle(f);
        SetLastError(ERROR_INVALID_DATA);
        return INVALID_HANDLE_VALUE;
    }
    return f;
}

static BOOL read_report(const wchar_t *path) {
    HANDLE f = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (f == INVALID_HANDLE_VALUE) return FALSE;
    char data[16384];
    DWORD n = 0;
    BOOL ok = ReadFile(f, data, sizeof(data), &n, NULL);
    CloseHandle(f);
    wchar_t text[16385];
    int len = ok && n ? MultiByteToWideChar(CP_UTF8, 0, data, n, text, COUNT(text)-1) : 0;
    if (!len) return FALSE;
    text[len] = 0;
    wchar_t *ctx = NULL;
    for (wchar_t *line = wcstok_s(text, L"\r\n", &ctx); line; line = wcstok_s(NULL, L"\r\n", &ctx))
        say(L"%s", line);
    return TRUE;
}

BOOL run_ram_cache(const Job *j) {
    static const wchar_t *const verbs[] = {L"Status", L"Setup", L"StartDisk", L"StopDisk",
                                           L"Clean", L"ArmRelease", L"Restore"};
    if (j->ramOp < 0 || j->ramOp >= COUNT(verbs) || j->ramMB < 1024 || j->ramMB > 8192)
        return failure(L"RAM", ERROR_INVALID_PARAMETER);
    Path temp, base, system, host, script, component, report;
    wchar_t guid[48], args[CAP + 512];
    GUID id;
    DWORD n = GetTempPathW(CAP, temp);
    UINT m = GetSystemDirectoryW(system, CAP);
    if (!n || n >= CAP || !m || m >= CAP || FAILED(CoCreateGuid(&id)) ||
        !StringFromGUID2(&id, guid, COUNT(guid)) || !pathjoin(base, temp, guid) ||
        !pathjoin(host, system, L"WindowsPowerShell\\v1.0\\powershell.exe") ||
        !pathjoin(script, base, L"RamCache.ps1") || !pathjoin(component, base, L"RamDyn.exe") ||
        !pathjoin(report, base, L"result.txt"))
        return failure(L"RAM", ERROR_BAD_PATHNAME);
    HANDLE token;
    LPWSTR sid = NULL;
    BYTE user[512];
    DWORD cb;
    if (OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
        if (GetTokenInformation(token, TokenUser, user, sizeof(user), &cb))
            ConvertSidToStringSidW(((TOKEN_USER *)user)->User.Sid, &sid);
        CloseHandle(token);
    }
    if (!sid) return failure(L"RAM", ERROR_NO_TOKEN);
    HRESULT hr = StringCchPrintfW(args, COUNT(args),
        L"-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File \"%s\" "
        L"-NativeReport -NoPause -CallerSid %s -Action %s -SizeMB %d%s%s",
        script, sid, verbs[j->ramOp], j->ramMB, j->ramAuto ? L"" : L" -Manual", j->ramOp == 4 ? L" -Force" : L"");
    LocalFree(sid);
    if (FAILED(hr)) return failure(L"RAM", ERROR_FILENAME_EXCED_RANGE);
    if (!CreateDirectoryW(base, NULL)) return failure(base, GetLastError());
    HANDLE ps = materialize(212, script), dyn = materialize(213, component);
    DWORD error = ERROR_INVALID_DATA;
    SHELLEXECUTEINFOW run = {sizeof(run)};
    run.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI;
    run.hwnd = mainwin;
    run.lpVerb = j->ramOp && !IsUserAnAdmin() ? L"runas" : L"open";
    run.lpFile = host;
    run.lpDirectory = system;
    run.lpParameters = args;
    run.nShow = SW_HIDE;
    if (ps != INVALID_HANDLE_VALUE && dyn != INVALID_HANDLE_VALUE) {
        if (!ShellExecuteExW(&run)) error = GetLastError();
        else if (run.hProcess) {
            DWORD wait = WaitForSingleObject(run.hProcess, j->ramOp == 0 ? 45000 : WAIT_UPDATE_MS);
            if (wait == WAIT_OBJECT_0) {
                if (!GetExitCodeProcess(run.hProcess, &error)) error = GetLastError();
                if (!read_report(report) && !error) error = ERROR_INVALID_DATA;
            } else {
                error = wait == WAIT_TIMEOUT ? ERROR_TIMEOUT : GetLastError();
                say(L"%s", tr(L"ramTimeout"));
            }
            CloseHandle(run.hProcess);
        }
    }
    if (ps != INVALID_HANDLE_VALUE) CloseHandle(ps);
    if (dyn != INVALID_HANDLE_VALUE) CloseHandle(dyn);
    if (error != ERROR_TIMEOUT) {
        DeleteFileW(report);
        DeleteFileW(component);
        DeleteFileW(script);
        RemoveDirectoryW(base);
    }
    if (error == ERROR_CANCELLED) {
        SetLastError(error);
        return FALSE;
    }
    return !error || failure(tr(L"ramDisk"), error);
}
