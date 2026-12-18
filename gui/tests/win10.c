#include "optimizer.h"
#include <powrprof.h>
#include <stdlib.h>
#include <string.h>
/* The harness redirects HKCU and substitutes the power and elevation providers.
   Client processes, NTFS junctions and scheduler registrations use disposable fixtures. */
static GUID plan;
static BOOL deny, missingPlans, hideFixture;
static Client fixture;
static DWORD get_plan(HKEY key, GUID **out) {
    *out = LocalAlloc(LPTR, sizeof(GUID));
    if (!*out)
        return ERROR_OUTOFMEMORY;
    **out = plan;
    return 0;
}
static DWORD set_plan(HKEY key, const GUID *id) {
    if (missingPlans && (id->Data1 == 0x8c5e7fda || id->Data1 == 0xe9a42b02))
        return ERROR_NOT_FOUND;
    plan = *id;
    return 0;
}
static DWORD dup_plan(HKEY key, const GUID *id, GUID **out) {
    *out = LocalAlloc(LPTR, sizeof(GUID));
    if (!*out)
        return ERROR_OUTOFMEMORY;
    return SUCCEEDED(CoCreateGuid(*out)) ? 0 : 1;
}
static DWORD drop_plan(HKEY key, const GUID *id) { return 0; }
static BOOL testClientManifest;
static DWORD simulatedCreateError;
static unsigned clientPrompts;
static const wchar_t *expectedClientArgs;
static BOOL WINAPI client_create(LPCWSTR exe, LPWSTR cmd, LPSECURITY_ATTRIBUTES pa, LPSECURITY_ATTRIBUTES ta,
                                BOOL inherit, DWORD flags, LPVOID env, LPCWSTR cwd,
                                LPSTARTUPINFOW si, LPPROCESS_INFORMATION pi) {
    if (testClientManifest) {
        SetLastError(simulatedCreateError);
        return FALSE;
    }
    return CreateProcessW(exe, cmd, pa, ta, inherit, flags, env, cwd, si, pi);
}
static BOOL elevation(SHELLEXECUTEINFOW *p) {
    if (testClientManifest) {
        ++clientPrompts;
        if (wcscmp(p->lpVerb, L"open") || wcscmp(p->lpFile, fixture.launcher) ||
            wcscmp(p->lpDirectory, fixture.root) ||
            ((p->lpParameters || expectedClientArgs) &&
             (!p->lpParameters || !expectedClientArgs || wcscmp(p->lpParameters, expectedClientArgs)))) {
            SetLastError(ERROR_INVALID_PARAMETER);
            return FALSE;
        }
        if (!deny)
            return TRUE;
    }
    if (deny) {
        SetLastError(ERROR_CANCELLED);
        return FALSE;
    }
    Path cmd;
    GetSystemDirectoryW(cmd, CAP);
    PathAppendW(cmd, L"cmd.exe");
    wchar_t args[] = L"cmd.exe /d /c exit 0";
    STARTUPINFOW si = {sizeof(si)};
    PROCESS_INFORMATION pi = {0};
    if (!CreateProcessW(cmd, args, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi))
        return FALSE;
    CloseHandle(pi.hThread);
    p->hProcess = pi.hProcess;
    return TRUE;
}
static BOOL fixture_discover(Clients *clients, BOOL all) {
    clients->items[0] = fixture;
    clients->count = hideFixture ? 0 : 1;
    return TRUE;
}
// The cache test must not depend on launchers running in a different session.
BOOL fixture_busy(void) { return process_id(fixture.exe) || process_id(fixture.launcher); }
#define discover fixture_discover
#define PowerGetActiveScheme get_plan
#define PowerSetActiveScheme set_plan
#define PowerDuplicateScheme dup_plan
#define PowerDeleteScheme drop_plan
#define ShellExecuteExW elevation
#define CreateProcessW client_create
#define MessageBoxW(...) IDYES
// On a non-interactive SSH window station the desktop itself is hidden.
// Check the fixture window's own WS_VISIBLE bit there. Interactive runs
// and all production code continue to require IsWindowVisible.
static BOOL fixture_visible(HWND window) {
    if (IsWindowVisible(GetDesktopWindow())) return IsWindowVisible(window);
    return !!(GetWindowLongPtrW(window, GWL_STYLE) & WS_VISIBLE);
}
#define IsWindowVisible fixture_visible
#include "../native/performance.c"
#undef IsWindowVisible
#undef MessageBoxW
#undef CreateProcessW
#include "../native/maintenance.c"
#undef discover
const wchar_t *tr(const wchar_t *id) { return id; }
#define TEST(x)                                                                                                \
    do {                                                                                                       \
        if (!(x)) {                                                                                            \
            fwprintf(stderr, L"FAILED line %d, Win32 %lu\n", __LINE__, GetLastError());                        \
            return 1;                                                                                          \
        }                                                                                                      \
    } while (0)
static BOOL write_sample(const wchar_t *dir, const wchar_t *leaf, Path out) {
    int e = SHCreateDirectoryExW(NULL, dir, NULL);
    if (e && e != ERROR_ALREADY_EXISTS)
        return FALSE;
    if (!pathjoin(out, dir, leaf))
        return FALSE;
    FILE *f = _wfopen(out, L"wb");
    if (!f)
        return FALSE;
    fputs("sample", f);
    return fclose(f) == 0;
}
static BOOL create_client(const wchar_t *root, const wchar_t *key, BOOL automatic) {
    Path dir, p, src, name;
    if (!pathjoin(dir, root, key) || !write_sample(dir, L".fixture", p))
        return FALSE;
    if (automatic && !write_sample(dir, L"spawn-game", p))
        return FALSE;
    pathjoin(src, root, L"fixture.exe");
    const wchar_t *game = !wcscmp(key, L"JP") ? L"AzurPromiliaJP"
                          : !wcscmp(key, L"TW") ? L"AzurPromiliaTW"
                          : !wcscmp(key, L"KR") ? L"AzurPromiliaKR"
                                                : L"AzurPromilia";
    StringCchPrintfW(name, CAP, L"%s.exe", game);
    pathjoin(p, dir, name);
    if (!CopyFileW(src, p, TRUE))
        return FALSE;
    StringCchPrintfW(name, CAP, L"%s_Data", game);
    pathjoin(p, dir, name);
    if (!CreateDirectoryW(p, NULL))
        return FALSE;
    const wchar_t *launcher = !wcscmp(key, L"JP") ? L"AZUPRO_JP_Gamelauncher.exe"
                              : !wcscmp(key, L"TW") ? L"launcherTW.exe"
                              : !wcscmp(key, L"KR") ? L"NexonLauncher.exe"
                                                    : L"launcher.exe";
    pathjoin(p, dir, launcher);
    return CopyFileW(src, p, TRUE) && client_at(&fixture, key, dir);
}
static void stop_fixture(const wchar_t *exe) {
    DWORD pid = process_id(exe);
    if (pid)
        adjust(exe, pid, TRUE, NORMAL_PRIORITY_CLASS);
}
static int check_game_recording(const Client *client, const wchar_t *root, DWORD expectedPid) {
    Job record = {0};
    record.action = DIAGNOSTICS;
    record.client = *client;
    TEST(pathjoin(record.csvFolder, root, expectedPid ? L"record-running" : L"record-stopped"));
    TEST(CreateDirectoryW(record.csvFolder, NULL));
    TEST(execute_job(&record));
    Path path;
    WIN32_FIND_DATAW entry;
    TEST(pathjoin(path, record.csvFolder, L"performance-*.csv"));
    HANDLE search = FindFirstFileW(path, &entry);
    TEST(search != INVALID_HANDLE_VALUE);
    FindClose(search);
    TEST(pathjoin(path, record.csvFolder, entry.cFileName));
    FILE *f = _wfopen(path, L"rt");
    TEST(f);
    char header[512], row[512];
    BOOL read = fgets(header, sizeof(header), f) && fgets(row, sizeof(row), f);
    fclose(f);
    TEST(read && strstr(header, "GamePrivateCommit_MiB") && strstr(header, "DriveAvgRead_ms"));
    char *column[15] = {row};
    int count = 1;
    for (char *s = row; *s; ++s) {
        if (*s == ',') {
            TEST(count < COUNT(column));
            *s = 0;
            column[count++] = s + 1;
        }
    }
    TEST(count == COUNT(column) && !strcmp(column[5], "TW") && !*column[10] && !*column[11]);
    if (expectedPid) {
        TEST(strtoul(column[6], NULL, 10) == expectedPid && *column[7]);
        TEST(atof(column[8]) > 0 && atof(column[9]) > 0);
    } else {
        TEST(!*column[6] && !*column[7] && !*column[8] && !*column[9]);
    }
    return 0;
}
static DWORD capture(void) {
    DWORD x = 123, n = sizeof(x);
    return RegGetValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", RRF_RT_REG_DWORD, NULL, &x, &n)
               ? MAXDWORD
               : x;
}
typedef struct {
    BOOL exists, refuse;
} FakePolicy;
static HRESULT policy_read(void *ctx, const wchar_t *path, BOOL *found) {
    *found = ((FakePolicy *)ctx)->exists;
    return S_OK;
}
static HRESULT policy_write(void *ctx, const wchar_t *path, BOOL remove) {
    FakePolicy *p = ctx;
    if (p->refuse)
        return E_ACCESSDENIED;
    p->exists = !remove;
    return S_OK;
}
static int check_ownership(void) {
    HKEY ledger;
    TEST(!RegCreateKeyW(HKEY_CURRENT_USER, L"FixtureOwnership", &ledger));
    FakePolicy f = {TRUE, FALSE};
    const wchar_t *p = L"Fixture";
    TEST(SUCCEEDED(owned_exclusion(ledger, 1, FALSE, p, &f, policy_read, policy_write)));
    TEST(SUCCEEDED(owned_exclusion(ledger, 1, TRUE, p, &f, policy_read, policy_write)) && f.exists);
    f.exists = FALSE;
    TEST(SUCCEEDED(owned_exclusion(ledger, 1, FALSE, p, &f, policy_read, policy_write)) && f.exists);
    TEST(SUCCEEDED(owned_exclusion(ledger, 2, FALSE, p, &f, policy_read, policy_write)));
    TEST(SUCCEEDED(owned_exclusion(ledger, 1, TRUE, p, &f, policy_read, policy_write)) && f.exists);
    f.refuse = TRUE;
    TEST(FAILED(owned_exclusion(ledger, 2, TRUE, p, &f, policy_read, policy_write)) && f.exists);
    f.refuse = FALSE;
    TEST(SUCCEEDED(owned_exclusion(ledger, 2, TRUE, p, &f, policy_read, policy_write)) && !f.exists);
    RegCloseKey(ledger);
    wprintf(L"PASS exclusion ownership, shared restore, denied restore and retry (mock provider)\n");
    return 0;
}
static int check_portable_foxo(const wchar_t *root) {
    Path folder, packaged, saved, found, source, marker;
    TEST(SetEnvironmentVariableW(L"AZUR_FOXO_HOME", root));
    TEST(!find_foxo_exe(found) && !*found);
    TEST(pathjoin(folder, root, L"Foxo") && write_sample(folder, L".fixture", marker));
    TEST(pathjoin(source, root, L"fixture.exe") && pathjoin(packaged, folder, L"Foxo.exe"));
    TEST(CopyFileW(source, packaged, TRUE) && find_foxo_exe(found) && !_wcsicmp(found, packaged));
    TEST(pathjoin(folder, root, L"custom Foxo 安装") && write_sample(folder, L".fixture", marker));
    TEST(pathjoin(saved, folder, L"Foxo.exe") && CopyFileW(source, saved, TRUE));
    TEST(!remember_foxo_exe(source) && remember_foxo_exe(saved));
    TEST(find_foxo_exe(found) && !_wcsicmp(found, saved));
    TEST(start_foxo_exe(saved));
    Sleep(300);
    DWORD pid = process_id(saved);
    TEST(pid && start_foxo_exe(saved) && process_id(saved) == pid);
    stop_fixture(saved);
    TEST(DeleteFileW(saved) && !start_foxo_exe(saved));
    TEST(find_foxo_exe(found) && !_wcsicmp(found, packaged));
    TEST(DeleteFileW(packaged) && !find_foxo_exe(found));
    TEST(CopyFileW(source, saved, TRUE) && SetEnvironmentVariableW(L"AZUR_FOXO_HOME", folder));
    HKEY prefs;
    TEST(RegOpenKeyExW(HKEY_CURRENT_USER, foxo_key, 0, KEY_SET_VALUE, &prefs) == ERROR_SUCCESS);
    TEST(RegDeleteValueW(prefs, L"FoxoExe") == ERROR_SUCCESS);
    RegCloseKey(prefs);
    TEST(find_foxo_exe(found) && !_wcsicmp(found, saved));
    TEST(DeleteFileW(saved) && !find_foxo_exe(found));
    wprintf(L"PASS portable Foxo discovery, remembered selection, working directory, duplicate launch and moved folder\n");
    return 0;
}
static BOOL launched_by(const Client *c, DWORD parent) {
    DWORD game = process_id(c->exe);
    if (!game || !parent)
        return FALSE;
    for (int i = 0; i < 40 && !ready(game); ++i)
        Sleep(50);
    if (!ready(game))
        return FALSE;
    HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snapshot == INVALID_HANDLE_VALUE)
        return FALSE;
    PROCESSENTRY32W pe = {sizeof(pe)};
    BOOL matched = FALSE;
    for (BOOL ok = Process32FirstW(snapshot, &pe); ok; ok = Process32NextW(snapshot, &pe)) {
        if (pe.th32ProcessID == game) {
            matched = pe.th32ParentProcessID == parent;
            break;
        }
    }
    CloseHandle(snapshot);
    return matched;
}
static int check_launcher_layouts(const wchar_t *root) {
    Path cn, game, data, older, newer, expected, tmp;
    Client found;
    TEST(pathjoin(cn, root, L"AzurPromilia") && pathjoin(game, cn, L"AzurPromilia_Game"));
    TEST(pathjoin(data, game, L"AzurPromilia_Data") && write_sample(data, L"fixture", tmp));
    TEST(write_sample(game, L"AzurPromilia.exe", tmp));
    TEST(pathjoin(older, cn, L"1.0.2.2") && write_sample(older, L"launcher.exe", tmp));
    TEST(pathjoin(newer, cn, L"1.0.2.10") && write_sample(newer, L"launcher.exe", expected));
    TEST(client_at(&found, L"CN", game) && !_wcsicmp(found.launcher, expected));
    TEST(client_at(&found, L"CN", cn) && !_wcsicmp(found.launcher, expected));
    Path channel;
    TEST(pathjoin(channel, root, L"AzurPromilia bilibili") && MoveFileW(cn, channel));
    TEST(pathjoin(newer, channel, L"1.0.2.10") && pathjoin(expected, newer, L"launcher.exe"));
    TEST(pathjoin(game, channel, L"AzurPromilia_Game") && client_at(&found, L"CN", game) &&
         !_wcsicmp(found.launcher, expected));
    TEST(client_at(&found, L"CN", channel) && !_wcsicmp(found.launcher, expected));
    TEST(!client_at(&found, L"TW", channel) && !client_at(&found, L"KR", channel));
    Job blocked = {0};
    TEST(client_at(&blocked.client, L"CN", channel));
    for (int mode = 0; mode <= 1; ++mode) {
        blocked.compatibilityMode = mode;
        blocked.action = PLAY;
        TEST(!execute_job(&blocked) && GetLastError() == ERROR_ACCESS_DISABLED_BY_POLICY);
    }
    Path jp;
    TEST(pathjoin(jp, root, L"JP-game-only") && pathjoin(data, jp, L"AzurPromiliaJP_Data") &&
         write_sample(data, L"fixture", tmp) && write_sample(jp, L"AzurPromiliaJP.exe", expected));
    Path unrelated;
    TEST(pathjoin(unrelated, root, L"another-install") && write_sample(unrelated, L"AZUPRO_JP_Gamelauncher.exe", tmp));
    TEST(client_at(&found, L"JP", jp) && !_wcsicmp(found.exe, expected) && !*found.launcher);
    return 0;
}

static int check_client_manifest(void) {
    testClientManifest = TRUE;
    simulatedCreateError = ERROR_ELEVATION_REQUIRED;
    expectedClientArgs = NULL;
    TEST(launch(fixture.launcher, L"", fixture.root, START_CLIENT) && clientPrompts == 1);
    expectedClientArgs = L"source=2";
    TEST(launch(fixture.launcher, expectedClientArgs, fixture.root, START_CLIENT) && clientPrompts == 2);
    deny = TRUE;
    TEST(!launch(fixture.launcher, expectedClientArgs, fixture.root, START_CLIENT) &&
         GetLastError() == ERROR_CANCELLED && clientPrompts == 3);
    deny = FALSE;
    simulatedCreateError = ERROR_FILE_NOT_FOUND;
    TEST(!launch(fixture.launcher, L"", fixture.root, START_CLIENT) &&
         GetLastError() == ERROR_FILE_NOT_FOUND && clientPrompts == 3);
    testClientManifest = FALSE;
    wprintf(L"PASS split CN launcher, JP game-only discovery, manifest elevation, cancellation and missing EXE\n");
    return 0;
}
static int check_launcher_options(const wchar_t *root) {
    const wchar_t *keys[] = {L"CN", L"JP", L"TW", L"KR"};
    Path base, src, target, marker;
    TEST(pathjoin(base, root, L"launcher-options") && write_sample(base, L".fixture", marker));
    TEST(pathjoin(src, root, L"fixture.exe") && pathjoin(target, base, L"fixture.exe") && CopyFileW(src, target, TRUE));
    for (int i = 0; i < COUNT(keys); i++) {
        TEST(create_client(base, keys[i], TRUE));
        Job j = {0};
        j.all = TRUE;
        j.client = fixture;
        j.wait = 12;
        j.priority = ABOVE_NORMAL_PRIORITY_CLASS;
        j.action = PLAY;
        j.compatibilityMode = TRUE;
        j.keep = TRUE;
        if (!wcscmp(keys[i], L"CN")) {
            DWORD previousCapture = capture();
            GUID previousPlan = plan;
            for (int compatibility = 0; compatibility <= 1; ++compatibility) {
                j.compatibilityMode = compatibility;
                j.action = PLAY;
                TEST(!execute_job(&j) && GetLastError() == ERROR_ACCESS_DISABLED_BY_POLICY);
                j.action = FOXO;
                TEST(!execute_job(&j) && GetLastError() == ERROR_ACCESS_DISABLED_BY_POLICY);
            }
            TEST(!process_id(fixture.exe) && !process_id(fixture.launcher));
            TEST(capture() == previousCapture && IsEqualGUID(&plan, &previousPlan));
            j.action = TUNE;
            TEST(execute_job(&j) && !process_id(fixture.exe) && !process_id(fixture.launcher));
            /* Simulate the player opening the official launcher outside the optimizer. */
            TEST(launch(fixture.launcher, L"source=2", fixture.root, START_TOOL));
            j.action = OPTIMIZE;
            j.keep = FALSE;
            TEST(execute_job(&j) && process_id(fixture.exe) && process_id(fixture.launcher));
            j.action = PLAY;
            TEST(!execute_job(&j) && GetLastError() == ERROR_ACCESS_DISABLED_BY_POLICY);
            j.action = RESTORE_POWER;
            TEST(execute_job(&j));
            stop_fixture(fixture.launcher);
            stop_fixture(fixture.exe);
            wprintf(L"PASS CN launch policy, manual launch, optimization and launcher retention\n");
            continue;
        }
        TEST(execute_job(&j));
        DWORD game = process_id(fixture.exe);
        DWORD launcher = process_id(fixture.launcher);
        TEST(launched_by(&fixture, process_id(fixture.launcher)));
        j.compatibilityMode = FALSE;
        j.keep = FALSE;
        TEST(execute_job(&j) && process_id(fixture.exe) == game && process_id(fixture.launcher) == launcher);
        j.compatibilityMode = TRUE;
        j.action = OPTIMIZE;
        BOOL jp = !wcscmp(keys[i], L"JP");
        TEST(execute_job(&j) && process_id(fixture.exe) == game &&
             process_id(fixture.launcher) == (jp ? launcher : 0));
        if (jp)
            stop_fixture(fixture.launcher);
        stop_fixture(fixture.exe);

        TEST(write_sample(fixture.root, L"direct-game", marker));
        j.compatibilityMode = FALSE;
        j.action = PLAY;
        j.client.launcher[0] = 0;
        TEST(execute_job(&j) && launched_by(&fixture, GetCurrentProcessId()) && !process_id(fixture.launcher));
        game = process_id(fixture.exe);
        j.compatibilityMode = TRUE;
        TEST(execute_job(&j) && process_id(fixture.exe) == game && !process_id(fixture.launcher));
        stop_fixture(fixture.exe);
        TEST(DeleteFileW(marker));
        j.client = fixture;
        j.action = RESTORE_POWER;
        TEST(execute_job(&j));
        wprintf(L"PASS %s launcher %s and verified both launch parents and exact arguments\n", keys[i],
                jp ? L"always kept in compatibility mode" : L"keep and close");
    }
    return 0;
}

static int exercise(const wchar_t *root) {
    Job j = {0};
    j.all = TRUE;
    j.wait = 4;
    j.priority = ABOVE_NORMAL_PRIORITY_CLASS;
    Path tmp, marker, cache, shader, another, extra, state;
    pathjoin(marker, root, L".fixture");
    TEST(file(marker) && pathjoin(tmp, root, L"temp") && directory(tmp));
    TEST(SetEnvironmentVariableW(L"TEMP", tmp) && SetEnvironmentVariableW(L"TMP", tmp));
    Path verify;
    GetTempPathW(CAP, verify);
    PathRemoveBackslashW(verify);
    TEST(!_wcsicmp(tmp, verify));
    StringCchCopyW(appdir, CAP, root);
    TEST(!check_portable_foxo(root));
    GetModuleFileNameW(NULL, self, CAP);
    power_state_path(state);
    cancelMonitor = CreateEventW(NULL, TRUE, FALSE, NULL);
    TEST(cancelMonitor);
    wchar_t taskIds[3][96];
    GUID id;
    CoCreateGuid(&id);
    for (int i = 0; i < 3; i++) {
        StringCchPrintfW(taskIds[i], 96, L"Optimizer-Isolated-%08lX-%d", id.Data1, i);
        tasknames[i] = taskIds[i];
    }
    TEST(!check_launcher_layouts(root));
    TEST(!check_ownership());
    plan = balanced;
    TEST(create_client(root, L"TW", FALSE));
    TEST(!check_client_manifest());
    j.client = fixture;
    j.compatibilityMode = TRUE;
    j.keep = TRUE;
    j.action = PLAY;
    StringCchCopyW(j.client.launcher, CAP, L"missing-launcher.exe");
    TEST(!execute_job(&j) && !process_id(fixture.exe));
    StringCchCopyW(j.client.launcher, CAP, fixture.exe);
    TEST(!execute_job(&j) && !process_id(fixture.exe));
    j.client = fixture;
    // Invalid saved data forces the launch-only path after switching power.
    ULONGLONG invalid = CAPTURE_ABSENT + 1;
    TEST(!RegSetKeyValueW(HKEY_CURRENT_USER, recoveryKey, captureBackup, REG_QWORD, &invalid, sizeof(invalid)));
    testClientManifest = TRUE;
    expectedClientArgs = NULL;
    simulatedCreateError = ERROR_ELEVATION_REQUIRED;
    j.wait = 0;
    TEST(!execute_job(&j) && GetLastError() == WAIT_TIMEOUT);
    TEST(!file(state) && IsEqualGUID(&plan, &balanced) && capture() == MAXDWORD);
    testClientManifest = FALSE;
    j.wait = 4;
    TEST(execute_job(&j) && process_id(fixture.launcher));
    TEST(!file(state) && IsEqualGUID(&plan, &balanced) && capture() == MAXDWORD);
    stop_fixture(fixture.launcher);
    TEST(!RegDeleteKeyValueW(HKEY_CURRENT_USER, recoveryKey, captureBackup));
    wprintf(L"PASS launch-only rollback, missing process timeout, launcher confirmation\n");
    Path spawn;
    TEST(write_sample(fixture.root, L"spawn-game", spawn));
    TEST(execute_job(&j) && launched_by(&fixture, process_id(fixture.launcher)));
    DWORD firstGame = process_id(fixture.exe), firstLauncher = process_id(fixture.launcher);
    TEST(execute_job(&j) && process_id(fixture.exe) == firstGame && process_id(fixture.launcher) == firstLauncher);
    stop_fixture(fixture.launcher);
    stop_fixture(fixture.exe);
    TEST(DeleteFileW(spawn));
    j.keep = FALSE;
    j.action = RESTORE_POWER;
    TEST(execute_job(&j));
    wprintf(L"PASS official launcher, exact arguments and working directory, missing launcher and repeat launch\n");
    TEST(capture() == MAXDWORD); // The original value was absent.
    j.compatibilityMode = TRUE;
    j.client = fixture;
    j.action = STATUS;
    TEST(execute_job(&j));
    j.action = REPORT;
    TEST(execute_job(&j));
    j.action = RESTORE_PREVIEW;
    TEST(execute_job(&j));
    pathjoin(cache, tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache");
    TEST(write_sample(cache, L"first.spcb", shader));
    pathjoin(extra, tmp, L"manju\\AzurPromilia\\ShaderProgramCodeCache");
    TEST(write_sample(extra, L"second.spcb", another));
    pathjoin(j.dest, root, L"AzurPromilia_Cache");
    HANDLE locked = CreateFileW(another, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, NULL);
    TEST(locked != INVALID_HANDLE_VALUE);
    j.action = MOVE;
    TEST(!execute_job(&j) && file(shader) && file(another) && !directory(j.dest));
    j.action = CLEAN;
    TEST(!execute_job(&j) && file(shader) && file(another));
    CloseHandle(locked);
    j.action = PLAY;
    j.wait = 0;
    TEST(!execute_job(&j) && GetLastError() == WAIT_TIMEOUT && file(shader) && file(another) && !file(state));
    stop_fixture(fixture.launcher);
    TEST(IsEqualGUID(&plan, &balanced) && capture() == MAXDWORD);
    wprintf(L"PASS locked later root, launch timeout, cache, power and missing DVR value restored\n");
    DWORD previous = 1;
    TEST(!RegSetKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", REG_DWORD, &previous, 4));
    deny = TRUE;
    j.action = SETUP;
    TEST(!execute_job(&j) && GetLastError() == ERROR_CANCELLED && capture() == 1);
    deny = FALSE;
    j.action = SETUP;
    TEST(execute_job(&j) && capture() == 0);
    j.action = REMOVE_SETUP;
    TEST(execute_job(&j));
    j.action = OPTIMIZE;
    j.wait = 60;
    SetEvent(cancelMonitor);
    TEST(!execute_job(&j) && GetLastError() == ERROR_CANCELLED);
    ResetEvent(cancelMonitor);
    TEST(!file(state) && IsEqualGUID(&plan, &balanced));
    j.action = POWER_ONLY;
    missingPlans = TRUE;
    TEST(execute_job(&j) && file(state) && !IsEqualGUID(&plan, &balanced));
    j.action = RESTORE_POWER;
    TEST(execute_job(&j) && !file(state) && IsEqualGUID(&plan, &balanced));
    missingPlans = FALSE;
    TEST(capture() == 1);
    j.action = TUNE;
    TEST(execute_job(&j) && execute_job(&j) && capture() == 0);
    j.action = RESTORE_POWER;
    TEST(execute_job(&j) && capture() == 1);
    j.action = TUNE;
    TEST(execute_job(&j));
    DWORD changed = 2;
    TEST(!RegSetKeyValueW(HKEY_CURRENT_USER, dvrKey, L"AppCaptureEnabled", REG_DWORD, &changed, 4));
    j.action = RESTORE_POWER;
    TEST(execute_job(&j) && capture() == changed);
    wprintf(L"PASS persistent Game DVR recovery and user override\n");
    j.action = TUNE;
    TEST(execute_job(&j) && file(state));
    j.action = RESTORE_POWER;
    TEST(execute_job(&j));
    TEST(write_sample(fixture.root, L"spawn-game", extra));
    j.wait = 12;
    j.action = PLAY;
    TEST(execute_job(&j) && process_id(fixture.exe) && !process_id(fixture.launcher) && file(shader) && file(another));
    HANDLE game = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id(fixture.exe));
    TEST(game && GetPriorityClass(game) == ABOVE_NORMAL_PRIORITY_CLASS);
    CloseHandle(game);
    TEST(!check_game_recording(&fixture, root, process_id(fixture.exe)));
    j.action = RESTORE_POWER;
    TEST(execute_job(&j));
    stop_fixture(fixture.exe);
    TEST(!check_game_recording(&fixture, root, 0));
    TEST(create_client(root, L"JP", TRUE));
    j.client = fixture;
    j.action = PLAY;
    j.compatibilityMode = FALSE;
    TEST(write_sample(fixture.root, L"direct-game", extra) && execute_job(&j));
    TEST(launched_by(&fixture, GetCurrentProcessId()) && !process_id(fixture.launcher));
    stop_fixture(fixture.exe);
    stop_fixture(fixture.launcher);
    TEST(DeleteFileW(extra));
    j.compatibilityMode = TRUE;
    TEST(execute_job(&j) && process_id(fixture.exe) && process_id(fixture.launcher));
    j.action = OPTIMIZE;
    TEST(execute_job(&j) && process_id(fixture.launcher));
    Job blocked = j;
    blocked.action = INSTALL;
    TEST(!execute_job(&blocked) && GetLastError() == ERROR_BUSY);
    wprintf(L"PASS cache install blocked while fixture game is running\n");
    hideFixture = TRUE;
    wchar_t pid[20], level[20];
    StringCchPrintfW(pid, COUNT(pid), L"%lu", process_id(fixture.exe));
    StringCchPrintfW(level, COUNT(level), L"%lu", (DWORD)NORMAL_PRIORITY_CLASS);
    wchar_t *manual[] = {L"test", L"--adjust", pid, L"0", level, fixture.exe, fixture.key, fixture.root};
    TEST(!worker_entry(COUNT(manual), manual));
    manual[5] = fixture.launcher;
    TEST(worker_entry(COUNT(manual), manual) != 0);
    StringCchPrintfW(pid, COUNT(pid), L"%lu", process_id(fixture.launcher));
    manual[3] = L"1";
    TEST(worker_entry(COUNT(manual), manual) != 0 && process_id(fixture.launcher));
    hideFixture = FALSE;
    wprintf(L"PASS manual client selection and mismatched executable refusal\n");
    if (MAINLAND) {
        Path fox, bin, entry, exe, src, pythonw;
        pathjoin(fox, root, L"Foxo");
        pathjoin(bin, fox, L".venv312\\Scripts");
        TEST(SetEnvironmentVariableW(L"AZUR_FOXO_HOME", fox));
        j.action = FOXO;
        TEST(!execute_job(&j));
        TEST(write_sample(bin, L".fixture", extra));
        pathjoin(entry, fox, L"foxo");
        TEST(write_sample(entry, L"__main__.py", extra));
        pathjoin(src, root, L"fixture.exe");
        pathjoin(exe, bin, L"python.exe");
        pathjoin(pythonw, bin, L"pythonw.exe");
        TEST(CopyFileW(src, exe, TRUE) && CopyFileW(src, pythonw, TRUE));
        TEST(execute_job(&j) && process_id(pythonw) && process_id(fixture.launcher));
        stop_fixture(pythonw);
        wprintf(L"PASS optional Foxo validation and launch using a private fixture\n");
    }
    stop_fixture(fixture.exe);
    stop_fixture(fixture.launcher);
    wprintf(L"PASS CN launch/priority/launcher exit, JP launcher retention, UAC refusal, power fallback, "
            L"cancellation\n");
    j.action = INSTALL;
    BOOL installed = execute_job(&j);
    if (!installed) {
        DWORD e = GetLastError();
        TEST(e == (DWORD)E_ACCESSDENIED || e == ERROR_ACCESS_DENIED);
        TEST(!directory(j.dest));
        wprintf(L"PASS scheduler access denied, installation rolled back\n");
    } else {
        Path original;
        TEST(pathjoin(original, root, L"saved-plan.bak") && MoveFileW(state, original));
        TEST(write_sample(root, PathFindFileNameW(state), extra));
        j.action = RESTORE_ALL;
        BOOL failed = !execute_job(&j);
        wchar_t query[220];
        StringCchPrintfW(query, COUNT(query), L"/query /tn \"%s\"", tasknames[MAINLAND ? 1 : 2]);
        BOOL taskBack = run_system(L"schtasks.exe", query, NULL);
        Path link;
        pathjoin(link, tmp, L"manjuu\\AzurPromilia");
        BOOL linkBack = (GetFileAttributesW(link) & FILE_ATTRIBUTE_REPARSE_POINT) != 0;
        TEST(DeleteFileW(state) && MoveFileW(original, state));
        if (!taskBack || !linkBack || !failed) {
            j.action = UNINSTALL;
            schedule_action(&j);
        }
        TEST(failed && taskBack && linkBack);
        wprintf(L"PASS combined restore failure recreates removed schedule and cache links\n");
        j.action = STATUS;
        TEST(execute_job(&j));
        j.action = HEAL;
        TEST(execute_job(&j));
        j.action = UNINSTALL;
        TEST(execute_job(&j));
        wprintf(L"PASS isolated scheduler install/status/heal/uninstall\n");
    }
    j.action = MOVE;
    TEST(execute_job(&j));
    j.action = RESTORE_ALL;
    TEST(execute_job(&j) && !file(state));
    j.action = RESTORE_CACHE;
    TEST(execute_job(&j));
    j.minutes = 0;
    j.interval = 1;
    j.action = DIAGNOSTICS;
    TEST(execute_job(&j));
    j.action = MONITOR;
    TEST(execute_job(&j));
    wprintf(L"PASS status, reports, both CSV recorders, all three restore choices\n");
    return check_launcher_options(root);
}
int wmain(int argc, wchar_t **args) {
    if (argc != 2)
        return 2;
    wchar_t reg[140];
    StringCchPrintfW(reg, 140, L"Software\\Optimizer-Integration-%lu", GetCurrentProcessId());
    HKEY sandbox;
    DWORD disp;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, reg, 0, NULL, REG_OPTION_NON_VOLATILE, KEY_ALL_ACCESS, NULL,
                        &sandbox, &disp) ||
        disp != REG_CREATED_NEW_KEY)
        return 3;
    if (RegOverridePredefKey(HKEY_CURRENT_USER, sandbox))
        return 4;
    CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (!IsWindowVisible(GetDesktopWindow()))
        wprintf(L"HEADLESS fixture window visibility uses WS_VISIBLE on a hidden desktop\n");
    int result = exercise(args[1]);
    stop_fixture(fixture.exe);
    stop_fixture(fixture.launcher);
    RegOverridePredefKey(HKEY_CURRENT_USER, NULL);
    RegCloseKey(sandbox);
    RegDeleteTreeW(HKEY_CURRENT_USER, reg);
    CoUninitialize();
    return result;
}
