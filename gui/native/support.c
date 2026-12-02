#include "optimizer.h"
#include <stdlib.h>

static char *session;
static size_t used, capacity;
static BOOL incomplete;
static Path logDir;

void journal_append(const wchar_t *line) {
    int n = WideCharToMultiByte(CP_UTF8, 0, line, -1, NULL, 0, NULL, NULL);
    if (n <= 1)
        return;
    if ((size_t)n > SIZE_MAX - used) {
        incomplete = TRUE;
        return;
    }
    if (used + n > capacity) {
        size_t extra = max((size_t)n, capacity ? capacity : 8192);
        if (capacity > SIZE_MAX - extra) {
            incomplete = TRUE;
            return;
        }
        char *buf = realloc(session, capacity + extra);
        if (!buf) {
            incomplete = TRUE;
            return;
        }
        session = buf;
        capacity += extra;
    }
    if (WideCharToMultiByte(CP_UTF8, 0, line, -1, session + used, n, NULL, NULL))
        used += n - 1;
    else
        incomplete = TRUE;
}
static BOOL ensure_log_dir(BOOL fallback) {
    Path base, dir;
    if (fallback) {
        if (FAILED(SHGetFolderPathW(NULL, CSIDL_LOCAL_APPDATA, NULL, SHGFP_TYPE_CURRENT, base)))
            return FALSE;
        if (!pathjoin(dir, base,
                      MAINLAND ? L"ExpGiftia\\Promilia-CN\\logs" : L"ExpGiftia\\Promilia-International\\logs"))
            return FALSE;
    } else if (!pathjoin(dir, appdir, L"logs"))
        return FALSE;
    int error = SHCreateDirectoryExW(NULL, dir, NULL);
    if (error != ERROR_SUCCESS && error != ERROR_ALREADY_EXISTS && error != ERROR_FILE_EXISTS)
        return FALSE;
    if (!directory(dir))
        return FALSE;
    StringCchCopyW(logDir, CAP, dir);
    return TRUE;
}
void journal_start(void) {
    if (!ensure_log_dir(FALSE))
        ensure_log_dir(TRUE);
    wchar_t build[40] = L"?", line[350];
    DWORD n = sizeof(build);
    RegGetValueW(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion", L"CurrentBuildNumber",
                 RRF_RT_REG_SZ, NULL, build, &n);
    StringCchPrintfW(line, COUNT(line),
                     L"Azur Promilia Optimizer | native x64 | " OPT_VER L" | %s | Windows build %s | UI %d\r\n",
                     MAINLAND ? L"CN" : L"International", build, language);
    journal_append(line);
}
void journal_job(const Job *j) {
    wchar_t line[2600];
    StringCchPrintfW(line, COUNT(line),
                     L"  scope=%s server=%s wait=%ds compatibilityMode=%d keepLauncher=%d shutdownWSL=%d priority=%lu duration=%dm "
                     L"interval=%ds\r\n",
                     j->all ? L"all" : L"default", j->client.key, j->wait, j->compatibilityMode, j->keep, j->wsl, j->priority,
                     j->minutes, j->interval ? j->interval : (j->action == MONITOR ? 5 : 3));
    journal_append(line);
    if (*j->client.exe) {
        StringCchPrintfW(line, COUNT(line), L"  game=%s\r\n", j->client.exe);
        journal_append(line);
    }
    if (*j->dest) {
        StringCchPrintfW(line, COUNT(line), L"  destination=%s\r\n", j->dest);
        journal_append(line);
    }
}
static BOOL write_all(HANDLE h, const char *s, size_t size) {
    while (size) {
        DWORD part = (DWORD)min(size, (size_t)(1u << 20)), done = 0;
        if (!WriteFile(h, s, part, &done, NULL) || !done)
            return FALSE;
        s += done;
        size -= done;
    }
    return TRUE;
}
static BOOL save_log(Path out) {
    SYSTEMTIME t;
    GetLocalTime(&t);
    static unsigned seq;
    DWORD error = ERROR_PATH_NOT_FOUND;
    for (int where = 0; where < 2; where++) {
        if (!ensure_log_dir(where != 0))
            continue;
        for (int attempt = 0; attempt < 32; attempt++) {
            wchar_t leaf[160];
            StringCchPrintfW(leaf, COUNT(leaf), L"Optimizer-%s-%04d%02d%02d-%02d%02d%02d-%lu-%u.log",
                             MAINLAND ? L"CN" : L"INT", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute,
                             t.wSecond, GetCurrentProcessId(), ++seq);
            if (!pathjoin(out, logDir, leaf))
                break;
            HANDLE h =
                CreateFileW(out, GENERIC_WRITE, FILE_SHARE_READ, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
            if (h == INVALID_HANDLE_VALUE) {
                error = GetLastError();
                if (error == ERROR_FILE_EXISTS)
                    continue;
                break;
            }
            const char *warning =
                "\r\n[Some entries could not be retained because of insufficient memory.]\r\n";
            BOOL ok = write_all(h, "\xef\xbb\xbf", 3) && write_all(h, session, used) &&
                      (!incomplete || write_all(h, warning, strlen(warning))) && FlushFileBuffers(h);
            error = ok ? 0 : GetLastError();
            CloseHandle(h);
            if (ok)
                return TRUE;
            DeleteFileW(out);
            break;
        }
    }
    return failure(tr(L"exportLog"), error);
}
static BOOL show_dir(void) {
    return ((*logDir && directory(logDir)) || ensure_log_dir(FALSE) || ensure_log_dir(TRUE)) &&
           (INT_PTR)ShellExecuteW(mainwin, L"open", logDir, NULL, NULL, SW_SHOWNORMAL) > 32;
}
void open_logs(void) {
    if (!show_dir())
        show_error(tr(L"folderError"), tr(L"openLogs"), *logDir ? logDir : NULL, logDir, FALSE);
}
void export_log(BOOL errorReport) {
    Path out;
    if (!save_log(out)) {
        show_error(tr(L"noLogDir"), NULL, NULL, logDir, FALSE);
        return;
    }
    say(L"%s · %s", tr(L"exportLog"), out);
    BOOL opened = show_dir();
    if (errorReport && show_error(tr(L"reportHint"), tr(L"logPath"), out, logDir, TRUE)) {
        const wchar_t *url = MAINLAND ? L"https://github.com/ExpGiftia/azur-promilia-optimizer-cn/issues/new"
                                      : L"https://github.com/ExpGiftia/azur-promilia-optimizer/issues/new";
        if ((INT_PTR)ShellExecuteW(mainwin, L"open", url, NULL, NULL, SW_SHOWNORMAL) <= 32)
            show_error(tr(L"browserError"), L"GitHub Issues", url, logDir, FALSE);
    } else if (!errorReport && !opened)
        show_error(tr(L"folderError"), tr(L"logPath"), out, logDir, FALSE);
}
void journal_end(void) {
    free(session);
    session = NULL;
    used = capacity = 0;
}
