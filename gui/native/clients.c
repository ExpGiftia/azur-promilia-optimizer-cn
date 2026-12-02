#include "optimizer.h"
static BOOL find_file(const wchar_t *dir, const wchar_t *pattern, int depth, Path found, unsigned *budget) {
    if (!*budget || !directory(dir))
        return FALSE;
    --*budget;
    Path search, p;
    WIN32_FIND_DATAW f;
    if (!pathjoin(search, dir, pattern))
        return FALSE;
    HANDLE h = FindFirstFileW(search, &f);
    if (h != INVALID_HANDLE_VALUE) {
        do {
            if (!(f.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) &&
                pathjoin(found, dir, f.cFileName)) {
                FindClose(h);
                return TRUE;
            }
        } while (FindNextFileW(h, &f));
        FindClose(h);
    }
    if (!depth || !pathjoin(search, dir, L"*"))
        return FALSE;
    h = FindFirstFileW(search, &f);
    if (h == INVALID_HANDLE_VALUE)
        return FALSE;
    BOOL ok = FALSE;
    do {
        if ((f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) &&
            !(f.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) && f.cFileName[0] != L'.' &&
            !StrStrIW(f.cFileName, L"_Data") && !StrStrIW(f.cFileName, L"AntiCheat") &&
            pathjoin(p, dir, f.cFileName))
            ok = find_file(p, pattern, depth - 1, found, budget);
    } while (!ok && *budget && FindNextFileW(h, &f));
    FindClose(h);
    return ok;
}
BOOL client_at(Client *c, const wchar_t *key, const wchar_t *root) {
    if (!root || !directory(root))
        return FALSE;
    if (PathIsRootW(root) || PathIsUNCW(root) || PathIsRelativeW(root))
        return FALSE;
    ZeroMemory(c, sizeof(*c));
    BOOL jp = !wcscmp(key, L"JP");
    unsigned budget = 420;
    const wchar_t *exe = jp                    ? L"AzurPromiliaJP.exe"
                         : !wcscmp(key, L"CN") ? L"AzurPromilia.exe"
                         : !wcscmp(key, L"TW") ? L"AzurPromiliaTW.exe"
                                               : L"AzurPromiliaKR.exe";
    if (!find_file(root, exe, 4, c->exe, &budget)) {
        if (jp || !wcscmp(key, L"CN") || !find_file(root, L"AzurPromilia.exe", 4, c->exe, &budget))
            return FALSE;
    }
    Path data;
    StringCchCopyW(data, CAP, c->exe);
    PathRemoveExtensionW(data);
    if (FAILED(StringCchCatW(data, CAP, L"_Data")) || !directory(data))
        return FALSE;
    budget = 420;
    const wchar_t *launch = jp                    ? L"AZUPRO_JP_Gamelauncher.exe"
                            : !wcscmp(key, L"KR") ? L"nexon*.exe"
                                                  : L"launcher.exe";
    if (!find_file(root, launch, 3, c->launcher, &budget)) {
        Path parent;
        StringCchCopyW(parent, CAP, root);
        PathRemoveFileSpecW(parent);
        if (!PathIsRootW(parent) && (jp || !wcscmp(key, L"CN")))
            find_file(parent, launch, 2, c->launcher, &budget);
    }
    if (jp && !c->launcher[0])
        return FALSE;
    StringCchCopyW(c->root, CAP, root);
    StringCchCopyW(c->key, 4, key);
    return TRUE;
}
static void add(Clients *v, const wchar_t *key, const wchar_t *dir, BOOL all) {
    if (!dir[0] || (!MAINLAND && !wcscmp(key, L"CN")) || (MAINLAND && !all && wcscmp(key, L"CN")) ||
        v->count >= COUNT(v->items))
        return;
    Client c;
    if (!client_at(&c, key, dir))
        return;
    for (int i = 0; i < v->count; i++)
        if (!_wcsicmp(c.exe, v->items[i].exe))
            return;
    v->items[v->count++] = c;
}
BOOL discover(Clients *v, BOOL all) {
    v->count = 0;
    const wchar_t *uninstall = L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall";
    for (int view = 0; view < 3; view++) {
        HKEY base;
        if (RegOpenKeyExW(view == 2 ? HKEY_CURRENT_USER : HKEY_LOCAL_MACHINE, uninstall, 0,
                          KEY_READ | (view == 1 ? KEY_WOW64_32KEY : KEY_WOW64_64KEY), &base))
            continue;
        for (DWORD i = 0;; i++) {
            wchar_t sub[256], name[320] = L"", dir[CAP] = L"";
            DWORD size = COUNT(sub);
            LONG result = RegEnumKeyExW(base, i, sub, &size, NULL, NULL, NULL, NULL);
            if (result == ERROR_NO_MORE_ITEMS)
                break;
            if (result)
                continue;
            size = sizeof(name);
            if (RegGetValueW(base, sub, L"DisplayName", RRF_RT_REG_SZ, NULL, name, &size))
                continue;
            const wchar_t *key = StrStrIW(name, L"蓝色星原")                                          ? L"CN"
                                 : StrStrIW(name, L"藍色星原")                                        ? L"TW"
                                 : StrStrIW(name, L"アズールプロミリア") || StrStrIW(name, L"AZUPRO") ? L"JP"
                                 : StrStrIW(name, L"아주르")                                          ? L"KR"
                                                                                                      : NULL;
            size = sizeof(dir);
            if (!RegGetValueW(base, sub, L"InstallLocation", RRF_RT_REG_SZ, NULL, dir, &size)) {
                if (!key && (StrStrIW(name, L"Azur Promilia") || StrStrIW(name, L"AzurPromilia")))
                    key = StrStrIW(dir, L"Nexon") ? L"KR" : StrStrIW(dir, L"Yostar") ? L"JP" : NULL;
                if (key)
                    add(v, key, dir, all);
            }
        }
        RegCloseKey(base);
    }
    DWORD mask = GetLogicalDrives();
    for (int i = 0; i < 26; i++)
        if (mask & (1u << i)) {
            Path drive = L"A:\\", p;
            drive[0] = (wchar_t)(L'A' + i);
            if (GetDriveTypeW(drive) != DRIVE_FIXED)
                continue;
            pathjoin(p, drive, L"AzurPromilia");
            if (MAINLAND)
                add(v, L"CN", p, all);
            else {
                Path tw;
                unsigned budget = 120;
                if (find_file(p, L"AzurPromiliaTW.exe", 3, tw, &budget))
                    add(v, L"TW", p, all);
            }
            pathjoin(p, drive, L"YostarGames");
            add(v, L"JP", p, all);
            pathjoin(p, drive, L"Nexon");
            add(v, L"KR", p, all);
        }
    return TRUE;
}
DWORD process_id(const wchar_t *exe) {
    if (!exe || !*exe)
        return 0;
    DWORD pid = 0;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE)
        return 0;
    PROCESSENTRY32W e = {sizeof(e)};
    if (Process32FirstW(snap, &e))
        do {
            if (_wcsicmp(e.szExeFile, PathFindFileNameW(exe)))
                continue;
            HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, e.th32ProcessID);
            if (h) {
                Path path;
                DWORD cap = CAP;
                if (QueryFullProcessImageNameW(h, 0, path, &cap) && !_wcsicmp(exe, path))
                    pid = e.th32ProcessID;
                CloseHandle(h);
            }
        } while (!pid && Process32NextW(snap, &e));
    CloseHandle(snap);
    return pid;
}
BOOL game_busy(void) {
    HANDLE h = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (h == INVALID_HANDLE_VALUE)
        return TRUE;
    BOOL busy = FALSE;
    PROCESSENTRY32W e = {sizeof(e)};
    if (Process32FirstW(h, &e))
        do {
            if ((!_wcsnicmp(e.szExeFile, L"AzurPromilia", 11) && !StrStrIW(e.szExeFile, L"Optimizer")) ||
                !_wcsicmp(e.szExeFile, L"AZUPRO_JP_Gamelauncher.exe"))
                busy = TRUE;
            if (!_wcsicmp(e.szExeFile, L"launcher.exe") || !_wcsnicmp(e.szExeFile, L"nexon", 5)) {
                HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, e.th32ProcessID);
                Path image;
                DWORD n = CAP;
                if (!p || !QueryFullProcessImageNameW(p, 0, image, &n) || StrStrIW(image, L"AzurPromilia") ||
                    StrStrIW(image, L"Nexon"))
                    busy = TRUE;
                if (p)
                    CloseHandle(p);
            }
        } while (!busy && Process32NextW(h, &e));
    CloseHandle(h);
    return busy;
}
