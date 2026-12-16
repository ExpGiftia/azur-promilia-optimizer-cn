#include "optimizer.h"
#include <powrprof.h>
#include <pdh.h>
#include <psapi.h>
#include <initguid.h>
static const GUID performance = {0x8c5e7fda, 0xe8bf, 0x4a96, {0x9a, 0x85, 0xa6, 0xe2, 0x3a, 0x8c, 0x63, 0x5c}};
static const GUID ultimate = {0xe9a42b02, 0xd5df, 0x448d, {0xaa, 0, 3, 0xf1, 0x47, 0x49, 0xeb, 0x61}};
static const GUID balanced = {0x381b4222, 0xf694, 0x41f0, {0x96, 0x85, 0xff, 0x5b, 0xb2, 0x60, 0xdf, 0x2e}};
static const wchar_t *dvrKey = L"Software\\Microsoft\\Windows\\CurrentVersion\\GameDVR";
static BOOL dvr(void) {
    DWORD v = 0, n = sizeof(v);
    const wchar_t *key = dvrKey;
    LONG e = RegSetKeyValueW(HKEY_CURRENT_USER, key, L"AppCaptureEnabled", REG_DWORD, &v, sizeof(v));
    if (!e)
        e = RegGetValueW(HKEY_CURRENT_USER, key, L"AppCaptureEnabled", RRF_RT_REG_DWORD, NULL, &v, &n);
    return (!e && !v) || failure(L"Game DVR", e ? e : ERROR_INVALID_DATA);
}
static BOOL activate(const GUID *id) {
    GUID *active = NULL;
    BOOL ok =
        !PowerSetActiveScheme(NULL, id) && !PowerGetActiveScheme(NULL, &active) && IsEqualGUID(id, active);
    if (active)
        LocalFree(active);
    return ok;
}
static BOOL elevated(const wchar_t *args);
static BOOL power_state_path(Path state) {
    return pathjoin(state, appdir, MAINLAND ? L"状态-电源方案.txt" : L"power-scheme-state.txt");
}
static __declspec(thread) GUID createdPlan;
static BOOL enable_performance(void) {
    if (activate(&performance) || activate(&ultimate))
        return TRUE;
    GUID *copy = NULL;
    DWORD e = PowerDuplicateScheme(NULL, &performance, &copy);
    if (e)
        return failure(L"PowerDuplicateScheme", e);
    BOOL ok = activate(copy);
    if (!ok)
        PowerDeleteScheme(NULL, copy);
    else
        createdPlan = *copy;
    LocalFree(copy);
    return ok;
}
static BOOL power_plan(BOOL restore) {
    Path state;
    if (!power_state_path(state))
        return FALSE;
    if (restore) {
        GUID orig = balanced;
        if (file(state)) {
            FILE *f = _wfopen(state, L"rt, ccs=UTF-8");
            wchar_t buf[128] = {0}, guid[50];
            if (!f)
                return failure(state, ERROR_ACCESS_DENIED);
            BOOL read = fgetws(buf, COUNT(buf), f) != NULL;
            fclose(f);
            buf[wcscspn(buf, L"\r\n")] = 0;
            if (!read || wcslen(buf) != 36 || FAILED(StringCchPrintfW(guid, 50, L"{%s}", buf)) ||
                FAILED(CLSIDFromString(guid, &orig)))
                return failure(state, ERROR_INVALID_DATA);
        }
        if (!activate(&orig))
            return failure(L"PowerSetActiveScheme", ERROR_ACCESS_DENIED);
        return !file(state) || DeleteFileW(state) || failure(state, GetLastError());
    }
    GUID *old = NULL;
    DWORD e = PowerGetActiveScheme(NULL, &old);
    if (e)
        return failure(L"PowerGetActiveScheme", e);
    if (!file(state)) {
        wchar_t wide[46];
        char utf8[48] = {0};
        StringFromGUID2(old, wide, 46);
        wide[37] = 0;
        WideCharToMultiByte(CP_UTF8, 0, wide + 1, -1, utf8, sizeof(utf8), NULL, NULL);
        HANDLE h = CreateFileW(state, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
        if (h == INVALID_HANDLE_VALUE) {
            LocalFree(old);
            return failure(state, GetLastError());
        }
        DWORD written;
        BOOL ok = WriteFile(h, utf8, 36, &written, NULL) && written == 36 && FlushFileBuffers(h);
        CloseHandle(h);
        if (!ok) {
            DeleteFileW(state);
            LocalFree(old);
            return failure(state, ERROR_WRITE_FAULT);
        }
    }
    LocalFree(old);
    return enable_performance() || (!IsUserAnAdmin() && elevated(L"--power"));
}
static BOOL elevated(const wchar_t *args) {
    SHELLEXECUTEINFOW s = {sizeof(s)};
    s.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC;
    s.hwnd = mainwin;
    s.lpVerb = L"runas";
    s.lpFile = self;
    s.lpParameters = args;
    s.nShow = SW_HIDE;
    if (!ShellExecuteExW(&s))
        return failure(L"UAC", GetLastError());
    if (!wait_process(s.hProcess, WAIT_ELEVATED_MS, L"UAC")) {
        CloseHandle(s.hProcess);
        return FALSE;
    }
    DWORD code = 1;
    GetExitCodeProcess(s.hProcess, &code);
    CloseHandle(s.hProcess);
    return !code || failure(L"UAC", code);
}
typedef struct {
    DWORD pid;
    HWND window;
} WindowMatch;
static BOOL CALLBACK match_window(HWND win, LPARAM arg) {
    WindowMatch *m = (WindowMatch *)arg;
    DWORD pid;
    GetWindowThreadProcessId(win, &pid);
    if (pid == m->pid && IsWindowVisible(win) && !GetWindow(win, GW_OWNER)) {
        m->window = win;
        return FALSE;
    }
    return TRUE;
}
static HWND ready(DWORD pid) {
    WindowMatch m = {pid, NULL};
    EnumWindows(match_window, (LPARAM)&m);
    return m.window;
}
static BOOL adjust(const wchar_t *path, DWORD pid, BOOL close, DWORD priority) {
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION |
                               (close ? (PROCESS_TERMINATE | SYNCHRONIZE) : PROCESS_SET_INFORMATION),
                           FALSE, pid);
    if (!h)
        return FALSE;
    Path full;
    DWORD sz = CAP;
    BOOL ok = QueryFullProcessImageNameW(h, 0, full, &sz) && !_wcsicmp(full, path);
    if (ok) {
        if (close) {
            ok = TerminateProcess(h, 0) && WaitForSingleObject(h, 5000) == WAIT_OBJECT_0;
        } else
            ok = SetPriorityClass(h, priority);
    }
    DWORD err = GetLastError();
    CloseHandle(h);
    SetLastError(err);
    return ok;
}
static BOOL with_rights(const Client *c, BOOL close, DWORD priority) {
    const wchar_t *path = close ? c->launcher : c->exe;
    DWORD pid = process_id(path);
    if (!pid)
        return close || priority == NORMAL_PRIORITY_CLASS;
    if (adjust(path, pid, close, priority))
        return TRUE;
    DWORD e = GetLastError();
    if (e != ERROR_ACCESS_DENIED)
        return failure(path, e);
    wchar_t args[2 * CAP + 160];
    if (FAILED(StringCchPrintfW(args, COUNT(args), L"--adjust %lu %d %lu \"%s\" %s \"%s\"", pid, close,
                                priority, path, c->key, c->root)))
        return failure(path, ERROR_FILENAME_EXCED_RANGE);
    return elevated(args);
}
typedef enum { START_TOOL, WAIT_TOOL, START_CLIENT } LaunchMode;
static BOOL launch(const wchar_t *exe, const wchar_t *args, const wchar_t *cwd, LaunchMode mode) {
    BOOL wait = mode == WAIT_TOOL;
    wchar_t cmd[2800];
    if (FAILED(StringCchPrintfW(cmd, COUNT(cmd), L"\"%s\"%s%s", exe, *args ? L" " : L"", args)))
        return FALSE;
    STARTUPINFOW si = {sizeof(si)};
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(exe, cmd, NULL, NULL, FALSE, wait ? CREATE_NO_WINDOW : 0, NULL, cwd, &si, &pi)) {
        DWORD error = GetLastError();
        if (mode != START_CLIENT || error != ERROR_ELEVATION_REQUIRED)
            return failure(exe, error);
        // Let Windows honor the selected EXE's manifest, just as when opened in Explorer.
        SHELLEXECUTEINFOW shell = {sizeof(shell)};
        shell.fMask = SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI;
        shell.hwnd = mainwin;
        shell.lpVerb = L"open";
        shell.lpFile = exe;
        shell.lpParameters = *args ? args : NULL;
        shell.lpDirectory = cwd;
        shell.nShow = SW_SHOWNORMAL;
        return ShellExecuteExW(&shell) || failure(exe, GetLastError());
    }
    DWORD result = 0;
    if (wait) {
        if (!wait_process(pi.hProcess, WAIT_LAUNCH_MS, exe)) {
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
            return FALSE;
        }
        GetExitCodeProcess(pi.hProcess, &result);
    }
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return !result || failure(exe, result);
}
static const wchar_t foxo_key[] = L"Software\\ExpGiftia\\AzurPromiliaOptimizer";

static BOOL foxo_file(const wchar_t *exe) {
    return *exe && !PathIsRelativeW(exe) && !_wcsicmp(PathFindFileNameW(exe), L"Foxo.exe") && file(exe);
}

BOOL find_foxo_exe(Path exe) {
    DWORD bytes = sizeof(Path);
    if (RegGetValueW(HKEY_CURRENT_USER, foxo_key, L"FoxoExe", RRF_RT_REG_SZ, NULL, exe, &bytes) == ERROR_SUCCESS &&
        foxo_file(exe))
        return TRUE;
    Path root;
    DWORD n = GetEnvironmentVariableW(L"AZUR_FOXO_HOME", root, CAP);
    if (n && n < CAP && pathjoin(exe, root, L"Foxo.exe") && foxo_file(exe))
        return TRUE;
    if (pathjoin(exe, appdir, L"Foxo\\Foxo.exe") && foxo_file(exe))
        return TRUE;
    if (pathjoin(exe, appdir, L"Foxo.exe") && foxo_file(exe))
        return TRUE;
    exe[0] = 0;
    return FALSE;
}

BOOL remember_foxo_exe(const wchar_t *exe) {
    if (!foxo_file(exe))
        return FALSE;
    return RegSetKeyValueW(HKEY_CURRENT_USER, foxo_key, L"FoxoExe", REG_SZ, exe,
                           (DWORD)((wcslen(exe) + 1) * sizeof(*exe))) == ERROR_SUCCESS;
}

BOOL start_foxo_exe(const wchar_t *exe) {
    if (!foxo_file(exe))
        return failure(exe, ERROR_FILE_NOT_FOUND);
    if (process_id(exe)) {
        say(L"%s", tr(L"foxoAlready"));
        return TRUE;
    }
    Path root;
    if (FAILED(StringCchCopyW(root, CAP, exe)) || !PathRemoveFileSpecW(root))
        return failure(exe, ERROR_BAD_PATHNAME);
    if (!launch(exe, L"", root, START_TOOL))
        return FALSE;
    say(L"%s", tr(L"foxoStarted"));
    return TRUE;
}

static BOOL foxo(Path root, Path pythonw) {
    if (!GetEnvironmentVariableW(L"AZUR_FOXO_HOME", root, CAP)) {
        Path parent;
        StringCchCopyW(parent, CAP, appdir);
        PathRemoveFileSpecW(parent);
        pathjoin(root, parent, L"work\\Foxo");
    }
    Path python, entry;
    pathjoin(python, root, L".venv312\\Scripts\\python.exe");
    pathjoin(pythonw, root, L".venv312\\Scripts\\pythonw.exe");
    pathjoin(entry, root, L"foxo\\__main__.py");
    if (!file(python) || !file(pythonw) || !file(entry))
        return failure(L"Foxo · AZUR_FOXO_HOME", ERROR_FILE_NOT_FOUND);
    return launch(python,
                  L"-c \"import sys,requests,mss,numpy,PIL; from PySide6 import QtWidgets; "
                  L"sys.exit(sys.version_info[:2] != (3,12))\"",
                  root, WAIT_TOOL);
}
typedef struct {
    Client client;
    DWORD pid, priority;
} PreviousPriority;
typedef struct {
    GUID *plan;
    DWORD capture;
    BOOL noCapture, newBackup, touchDvr, newPowerState, touchPower;
    Path state;
    PreviousPriority priorities[48];
    unsigned count;
} BeforeSystem;
static BOOL remember_priority(BeforeSystem *before, const Client *c, DWORD desired) {
    DWORD pid = process_id(c->exe);
    if (!pid)
        return desired == NORMAL_PRIORITY_CLASS || failure(c->exe, ERROR_NOT_FOUND);
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!h)
        return failure(c->exe, GetLastError());
    DWORD old = GetPriorityClass(h), e = GetLastError();
    CloseHandle(h);
    if (!old)
        return failure(c->exe, e);
    if (old == desired)
        return TRUE;
    if (before->count >= COUNT(before->priorities))
        return failure(c->exe, ERROR_BUFFER_OVERFLOW);
    PreviousPriority *p = &before->priorities[before->count];
    p->client = *c;
    p->pid = pid;
    p->priority = old;
    if (!with_rights(c, FALSE, desired))
        return FALSE;
    before->count++;
    return TRUE;
}
// Shared across editions, like the current user's Game DVR preference.
// Use a QWORD so absence is distinct from every possible DWORD.
static const wchar_t recoveryKey[] = L"Software\\ExpGiftia\\AzurPromiliaOptimizer\\Recovery";
static const wchar_t captureBackup[] = L"OriginalAppCaptureEnabled";
#define CAPTURE_ABSENT (1ULL << 32)
static LONG read_backup(ULONGLONG *value) {
    DWORD size = sizeof(*value);
    LONG e = RegGetValueW(HKEY_CURRENT_USER, recoveryKey, captureBackup, RRF_RT_REG_QWORD,
                          NULL, value, &size);
    if (!e && (size != sizeof(*value) || *value > CAPTURE_ABSENT))
        return ERROR_INVALID_DATA;
    return e;
}
static BOOL forget_capture(void) {
    LONG e = RegDeleteKeyValueW(HKEY_CURRENT_USER, recoveryKey, captureBackup);
    return !e || e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND || failure(L"Game DVR", e);
}
static BOOL disable_capture(BeforeSystem *s) {
    if (!s->noCapture && !s->capture)
        return TRUE;
    ULONGLONG value;
    LONG e = read_backup(&value);
    if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND) {
        value = s->noCapture ? CAPTURE_ABSENT : s->capture;
        e = RegSetKeyValueW(HKEY_CURRENT_USER, recoveryKey, captureBackup, REG_QWORD, &value, sizeof(value));
        s->newBackup = !e;
    }
    if (e)
        return failure(L"Game DVR", e);
    return dvr();
}
static BOOL restore_capture(void) {
    ULONGLONG original;
    LONG e = read_backup(&original);
    if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND)
        return TRUE;
    if (e)
        return failure(L"Game DVR", e);
    DWORD now, size = sizeof(now);
    e = RegGetValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", RRF_RT_REG_DWORD, NULL, &now, &size);
    if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND || (!e && now != 0))
        return forget_capture(); // The user changed the value after optimization.
    if (e)
        return failure(L"Game DVR", e);
    DWORD value = (DWORD)original;
    e = original == CAPTURE_ABSENT
            ? RegDeleteKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled")
            : RegSetKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", REG_DWORD, &value, sizeof(value));
    return e ? failure(L"Game DVR", e) : forget_capture();
}
static BOOL rollback_settings(BeforeSystem *s) {
    say(L"%s", tr(L"recover"));
    BOOL recovered = TRUE;
    while (s->count) {
        PreviousPriority *p = &s->priorities[--s->count];
        if (process_id(p->client.exe) != p->pid)
            continue;
        if (!with_rights(&p->client, FALSE, p->priority))
            recovered = FALSE;
    }
    if (s->touchDvr) {
        DWORD now = 1, n = sizeof(now);
        LONG re =
            RegGetValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", RRF_RT_REG_DWORD, NULL, &now, &n);
        if (!re && now == 0 && (s->noCapture || s->capture != 0))
            re = s->noCapture ? RegDeleteKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled")
                              : RegSetKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", REG_DWORD,
                                                &s->capture, sizeof(s->capture));
        if (re && re != ERROR_FILE_NOT_FOUND && re != ERROR_PATH_NOT_FOUND) {
            failure(L"Game DVR", re);
            recovered = FALSE;
        }
    }
    if (s->newBackup && recovered && !forget_capture())
        recovered = FALSE;
    if (s->touchPower) {
        GUID *now = NULL;
        DWORD pe = PowerGetActiveScheme(NULL, &now);
        BOOL restored = !pe && (IsEqualGUID(now, s->plan) || activate(s->plan));
        LocalFree(now);
        if (!restored) {
            failure(L"PowerSetActiveScheme", pe ? pe : ERROR_ACCESS_DENIED);
            recovered = FALSE;
        }
        if (restored && !IsEqualGUID(&createdPlan, &GUID_NULL)) {
            pe = PowerDeleteScheme(NULL, &createdPlan);
            if (pe) {
                failure(L"PowerDeleteScheme", pe);
                recovered = FALSE;
            }
        }
        if (restored && s->newPowerState && file(s->state) && !DeleteFileW(s->state)) {
            failure(s->state, GetLastError());
            recovered = FALSE;
        }
    }
    if (!recovered)
        say(L"%s", tr(L"recoverFail"));
    return recovered;
}

static BOOL run_settings(const Job *j, BeforeSystem *before) {
    if (j->action == SETUP || j->action == REMOVE_SETUP) {
        if (j->action == SETUP && !disable_capture(before))
            return FALSE;
        return elevated(j->action == REMOVE_SETUP
                            ? (j->all ? L"--remove-exclusions-all" : L"--remove-exclusions")
                            : (j->all ? L"--add-exclusions-all" : L"--add-exclusions"));
    }
    if (j->action == RESTORE_POWER || j->action == RESTORE_ALL) {
        Clients *v = calloc(1, sizeof(*v));
        if (!v)
            return FALSE;
        discover(v, TRUE);
        BOOL ok = TRUE;
        for (int i = 0; i < v->count; i++)
            if (!remember_priority(before, &v->items[i], NORMAL_PRIORITY_CLASS)) {
                ok = FALSE;
                break;
            }
        free(v);
        return ok && restore_capture() && power_plan(TRUE);
    }
    Client c = j->client;
    BOOL start = j->action == PLAY || j->action == FOXO;
    if ((start || j->action == OPTIMIZE) && !file(c.exe))
        return failure(tr(L"none"), ERROR_FILE_NOT_FOUND);
    if (start && j->compatibilityMode && !process_id(c.exe) && (!file(c.launcher) || !_wcsicmp(c.launcher, c.exe)))
        return failure(tr(L"launcherMissing"), ERROR_FILE_NOT_FOUND);
    Path root, pyw, portable = L"";
    if (j->action == FOXO && (!MAINLAND || wcscmp(c.key, L"JP") || (!find_foxo_exe(portable) && !foxo(root, pyw))))
        return FALSE;
    if (j->action == POWER_ONLY)
        return power_plan(FALSE);
    BOOL launchOnly = FALSE;
    if (!power_plan(FALSE) || !disable_capture(before)) {
        /* 电源计划 / Game DVR 属于锦上添花：失败不应挡住游戏启动。 */
        if (!start)
            return FALSE;
        say(L"%s", tr(L"skipOptimize"));
        if (MessageBoxW(mainwin, tr(L"skipOptimizePrompt"), tr(L"title"),
                        MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON1) != IDYES)
            return FALSE;
        // Launching without optimization must not commit a partial power/DVR change.
        BOOL recovered = rollback_settings(before);
        before->touchPower = before->touchDvr = before->newBackup = FALSE;
        if (!recovered)
            return FALSE;
        launchOnly = TRUE;
    }
    if (j->action == TUNE)
        return !j->wsl || run_system(L"wsl.exe", L"--shutdown", NULL);
    if (start && !process_id(c.exe)) {
        const wchar_t *exe = j->compatibilityMode ? c.launcher : c.exe;
        const wchar_t *args = L"";
        if (!j->compatibilityMode)
            args = L"-start=azurpromilia_launcher";
        Path cwd;
        StringCchCopyW(cwd, CAP, exe);
        PathRemoveFileSpecW(cwd);
        say(L"%s · %s %s", tr(L"launch"), exe, args);
        if (!process_id(exe) && !launch(exe, args, cwd, START_CLIENT))
            return FALSE;
    }
    /* 跳过优化时保留一个短确认窗口：游戏或启动器出现即算启动成功，避免根本没起来却报成功。 */
    ULONGLONG wait = (ULONGLONG)j->wait * 1000;
    if (launchOnly && wait > LAUNCH_CONFIRM_MS)
        wait = LAUNCH_CONFIRM_MS;
    BOOL acceptLauncher = launchOnly && j->compatibilityMode;
    ULONGLONG end = GetTickCount64() + wait;
    DWORD pid = 0;
    while (!(pid = process_id(c.exe)) && !(acceptLauncher && process_id(c.launcher)) &&
           GetTickCount64() < end)
        if (WaitForSingleObject(cancelMonitor, 400) == WAIT_OBJECT_0)
            return failure(c.exe, ERROR_CANCELLED);
    if (!pid && !(acceptLauncher && process_id(c.launcher)))
        return failure(c.exe, WAIT_TIMEOUT);
    if (!launchOnly && !remember_priority(before, &c, j->priority))
        return FALSE;
    if (j->action == FOXO) {
        BOOL ok = *portable ? start_foxo_exe(portable) : process_id(pyw) || launch(pyw, L"-m foxo", root, START_TOOL);
        if (!ok)
            return FALSE;
    }
    if (launchOnly)
        return TRUE;
    if (j->wsl && !run_system(L"wsl.exe", L"--shutdown", NULL))
        return FALSE;
    if (!j->compatibilityMode || !_wcsicmp(c.key, L"CN"))
        return TRUE;
    if (!wcscmp(c.key, L"JP"))
        say(L"%s", tr(L"jpHint"));
    else if (!j->keep && process_id(c.launcher)) {
        while (!ready(pid) && GetTickCount64() < end && process_id(c.exe) == pid)
            if (WaitForSingleObject(cancelMonitor, 400) == WAIT_OBJECT_0)
                return failure(c.exe, ERROR_CANCELLED);
        if (ready(pid)) {
            if (WaitForSingleObject(cancelMonitor, 5000) == WAIT_OBJECT_0)
                return failure(c.exe, ERROR_CANCELLED);
            if (ready(pid) && process_id(c.exe) == pid)
                return with_rights(&c, TRUE, j->priority);
        }
        say(L"%s", tr(L"keep"));
    }
    return TRUE;
}
BOOL system_action(const Job *j) {
    if ((j->action == PLAY || j->action == FOXO) && !_wcsicmp(j->client.key, L"CN"))
        return failure(tr(L"cnLaunchPaused"), ERROR_ACCESS_DISABLED_BY_POLICY);
    BeforeSystem *s = calloc(1, sizeof(*s));
    if (!s)
        return failure(tr(L"failed"), ERROR_OUTOFMEMORY);
    s->touchPower = j->action != SETUP && j->action != REMOVE_SETUP;
    s->touchDvr = j->action != POWER_ONLY && j->action != RESTORE_ALL && j->action != RESTORE_POWER &&
                  j->action != REMOVE_SETUP;
    DWORD e = ERROR_SUCCESS;
    if (s->touchPower) {
        e = PowerGetActiveScheme(NULL, &s->plan);
        if (!e && !power_state_path(s->state))
            e = ERROR_FILENAME_EXCED_RANGE;
        s->newPowerState = !file(s->state);
    }
    if (!e && s->touchDvr) {
        DWORD size = sizeof(s->capture);
        e = RegGetValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", RRF_RT_REG_DWORD, NULL, &s->capture,
                         &size);
        if (e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND) {
            s->noCapture = TRUE;
            e = 0;
        }
    }
    ZeroMemory(&createdPlan, sizeof(createdPlan));
    BOOL ok = !e && run_settings(j, s);
    if (e)
        failure(tr(L"failed"), e);
    if (!ok && !e) {
        e = GetLastError();
        if (s->touchPower || s->touchDvr || s->count)
            rollback_settings(s);
    }
    if (s->plan)
        LocalFree(s->plan);
    free(s);
    SetLastError(e);
    return ok;
}
int worker_entry(int argc, wchar_t **v) {
    if (argc == 2 && !wcscmp(v[1], L"--power"))
        return enable_performance() ? 0 : ERROR_ACCESS_DENIED;
    if (argc == 2 && (!wcscmp(v[1], L"--add-exclusions") || !wcscmp(v[1], L"--remove-exclusions") ||
                      !wcscmp(v[1], L"--add-exclusions-all") || !wcscmp(v[1], L"--remove-exclusions-all")))
        return setup_defender(wcsstr(v[1], L"remove") != NULL, wcsstr(v[1], L"-all") != NULL) ? 0
                                                                                              : GetLastError();
    if (argc == 4 && !wcscmp(v[1], L"--heal")) {
        Job j = {0};
        j.action = HEAL;
        j.all = !wcscmp(v[2], L"all");
        if (FAILED(StringCchCopyW(j.dest, CAP, v[3])))
            return 1;
        HANDLE gate = CreateMutexW(NULL, FALSE, L"Local\\ExpGiftia.Optimizer.Native.Operation");
        DWORD state = gate ? WaitForSingleObject(gate, 0) : WAIT_FAILED;
        BOOL owned = state == WAIT_ABANDONED || state == WAIT_OBJECT_0;
        BOOL ok = owned && cache_action(&j);
        if (owned)
            ReleaseMutex(gate);
        if (gate)
            CloseHandle(gate);
        return ok ? 0 : 1;
    }
    if ((argc == 6 || argc == 8) && !wcscmp(v[1], L"--adjust")) {
        DWORD pid = wcstoul(v[2], NULL, 10);
        BOOL close = !wcscmp(v[3], L"1");
        DWORD priority = wcstoul(v[4], NULL, 10);
        if (priority != NORMAL_PRIORITY_CLASS && priority != ABOVE_NORMAL_PRIORITY_CLASS &&
            priority != HIGH_PRIORITY_CLASS)
            return ERROR_INVALID_PARAMETER;
        Clients *known = calloc(1, sizeof(*known));
        if (!known)
            return 1;
        discover(known, TRUE);
        if (argc == 8 && known->count < COUNT(known->items) &&
            ((!wcscmp(v[6], L"CN") && MAINLAND) || !wcscmp(v[6], L"JP") || !wcscmp(v[6], L"KR") ||
             !wcscmp(v[6], L"TW"))) {
            Client manual;
            Path canonical;
            DWORD len = GetFullPathNameW(v[7], CAP, canonical, NULL);
            if (len && len < CAP && !_wcsicmp(canonical, v[7]) && client_at(&manual, v[6], canonical)) {
                /* A manual pick may not elevate a launcher found above its selected install. */
                const wchar_t *candidate = close ? manual.launcher : manual.exe;
                size_t n = wcslen(canonical);
                if (!_wcsnicmp(candidate, canonical, n) &&
                    (canonical[n - 1] == L'\\' || candidate[n] == L'\\'))
                    known->items[known->count++] = manual;
            }
        }
        BOOL ok = FALSE;
        for (int i = 0; i < known->count; i++) {
            Client *c = &known->items[i];
            const wchar_t *p = close ? c->launcher : c->exe;
            if (_wcsicmp(p, v[5]) || pid != process_id(p))
                continue;
            if (close && (!_wcsicmp(c->key, L"CN") || !wcscmp(c->key, L"JP") || !ready(process_id(c->exe))))
                continue;
            ok = adjust(p, pid, close, priority);
            break;
        }
        free(known);
        return ok ? 0 : ERROR_ACCESS_DENIED;
    }
    return ERROR_INVALID_PARAMETER;
}

void describe_power(void) {
    GUID *plan = NULL;
    DWORD err = PowerGetActiveScheme(NULL, &plan);
    if (err) {
        failure(L"PowerGetActiveScheme", err);
        return;
    }
    wchar_t id[40];
    StringFromGUID2(plan, id, COUNT(id));
    say(L"Power · %s", id);
    LocalFree(plan);
    Path state;
    pathjoin(state, appdir, MAINLAND ? L"状态-电源方案.txt" : L"power-scheme-state.txt");
    say(L"%s · %s", tr(L"restorePower"), file(state) ? state : L"Balanced");
}
