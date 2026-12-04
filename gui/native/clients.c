#include "optimizer.h"
static BOOL game_folder(const wchar_t *dir) {
    Path pattern;
    if (!pathjoin(pattern, dir, L"AzurPromilia*_Data"))
        return FALSE;
    WIN32_FIND_DATAW entry;
    HANDLE h = FindFirstFileW(pattern, &entry);
    if (h == INVALID_HANDLE_VALUE)
        return FALSE;
    BOOL found = FALSE;
    do {
        found = (entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
    } while (!found && FindNextFileW(h, &entry));
    FindClose(h);
    return found;
}
static BOOL find_file(const wchar_t *dir, const wchar_t *pattern, int depth, Path found, unsigned *budget,
                      BOOL game) {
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
            Path candidate, data;
            if (!(f.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) &&
                pathjoin(candidate, dir, f.cFileName)) {
                if (game) {
                    StringCchCopyW(data, CAP, candidate);
                    PathRemoveExtensionW(data);
                    if (FAILED(StringCchCatW(data, CAP, L"_Data")) || !directory(data))
                        continue;
                }
                StringCchCopyW(found, CAP, candidate);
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
            pathjoin(p, dir, f.cFileName) && (game || !game_folder(p)))
            ok = find_file(p, pattern, depth - 1, found, budget, game);
    } while (!ok && *budget && FindNextFileW(h, &f));
    FindClose(h);
    return ok;
}
// The official CN installer keeps the game and versioned launcher directories side by side.
static BOOL cn_sibling_launcher(const wchar_t *gameDir, Path found) {
    Path base, search, candidate, sub;
    StringCchCopyW(base, CAP, gameDir);
    if (!_wcsicmp(PathFindFileNameW(base), L"AzurPromilia_Game") && !PathRemoveFileSpecW(base))
        return FALSE;
    const wchar_t *folder = PathFindFileNameW(base);
    if ((_wcsicmp(folder, L"AzurPromilia") && _wcsicmp(folder, L"AzurPromilia bilibili")) ||
        !pathjoin(search, base, L"*"))
        return FALSE;
    unsigned one = 1;
    if (find_file(base, L"launcher.exe", 0, found, &one, FALSE))
        return TRUE;
    WIN32_FIND_DATAW item;
    HANDLE h = FindFirstFileW(search, &item);
    if (h == INVALID_HANDLE_VALUE)
        return FALSE;
    wchar_t newest[MAX_PATH] = L"";
    do {
        const wchar_t *name = item.cFileName;
        size_t len = wcslen(name);
        unsigned dots = 0;
        for (const wchar_t *ch = name; *ch; ++ch)
            dots += *ch == L'.';
        if (!(item.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ||
            (item.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) ||
            !len || name[0] == L'.' || name[len - 1] == L'.' || wcsstr(name, L"..") ||
            wcsspn(name, L"0123456789.") != len || dots != 3 ||
            (*newest && StrCmpLogicalW(name, newest) <= 0) || !pathjoin(sub, base, name))
            continue;
        one = 1;
        if (find_file(sub, L"launcher.exe", 0, candidate, &one, FALSE)) {
            StringCchCopyW(newest, COUNT(newest), name);
            StringCchCopyW(found, CAP, candidate);
        }
    } while (FindNextFileW(h, &item));
    FindClose(h);
    return *newest != 0;
}
static BOOL resolve_client(Client *c, const wchar_t *key, const wchar_t *root, BOOL allowGeneric) {
    if (!root || !directory(root))
        return FALSE;
    if (PathIsRootW(root) || PathIsUNCW(root) || PathIsRelativeW(root))
        return FALSE;
    ZeroMemory(c, sizeof(*c));
    BOOL jp = !wcscmp(key, L"JP");
    BOOL tw = !wcscmp(key, L"TW"), kr = !wcscmp(key, L"KR");
    if (!jp && !tw && !kr && wcscmp(key, L"CN"))
        return FALSE;
    unsigned budget = 420;
    const wchar_t *exe = jp                    ? L"AzurPromiliaJP.exe"
                         : !wcscmp(key, L"CN") ? L"AzurPromilia.exe"
                         : !wcscmp(key, L"TW") ? L"AzurPromiliaTW.exe"
                                               : L"AzurPromiliaKR.exe";
    if (!find_file(root, exe, 4, c->exe, &budget, TRUE)) {
        budget = 420;
        if (!allowGeneric || (!tw && !kr) || !find_file(root, L"AzurPromilia.exe", 4, c->exe, &budget, TRUE))
            return FALSE;
    }
    Path gameDir;
    StringCchCopyW(gameDir, CAP, c->exe);
    PathRemoveFileSpecW(gameDir);
    budget = 420;
    const wchar_t *launch = jp                    ? L"AZUPRO_JP_Gamelauncher.exe"
                            : !wcscmp(key, L"KR") ? L"nexon*.exe"
                                                  : L"launcher.exe";
    BOOL paired = !wcscmp(key, L"CN") && cn_sibling_launcher(gameDir, c->launcher);
    if (!paired && !find_file(gameDir, launch, 3, c->launcher, &budget, FALSE)) {
        budget = 420;
        if (tw)
            find_file(gameDir, L"launcher*.exe", 3, c->launcher, &budget, FALSE);
        // JP uses a uniquely named sibling launcher. Generic launchers must belong to this game.
        if (jp) {
            budget = 420;
            Path siblingRoot, sibling;
            StringCchCopyW(siblingRoot, CAP, gameDir);
            if (!_wcsicmp(PathFindFileNameW(gameDir), L"AZUPRO_JP") && PathRemoveFileSpecW(siblingRoot) &&
                pathjoin(sibling, siblingRoot, L"AZUPRO_JP_Gamelauncher") && directory(sibling))
                find_file(sibling, launch, 0, c->launcher, &budget, FALSE);
            if (!c->launcher[0] && _wcsicmp(root, gameDir)) {
                // A selected container may have its own launcher; never search unrelated sibling installations.
                budget = 420;
                find_file(root, launch, 3, c->launcher, &budget, FALSE);
            }
        } else if (!c->launcher[0] && allowGeneric && _wcsicmp(root, gameDir) && !game_folder(root) &&
                   (!kr || _wcsicmp(PathFindFileNameW(root), L"Nexon"))) {
            // An installation can keep its launcher directly beside the game folder.
            budget = 1;
            if (!find_file(root, launch, 0, c->launcher, &budget, FALSE) && tw && allowGeneric) {
                budget = 1;
                find_file(root, L"launcher*.exe", 0, c->launcher, &budget, FALSE);
            }
        }
    }
    StringCchCopyW(c->root, CAP, root);
    StringCchCopyW(c->key, 4, key);
    return TRUE;
}
BOOL client_at(Client *c, const wchar_t *key, const wchar_t *root) {
    if (!resolve_client(c, key, root, TRUE))
        return FALSE;
    if (!wcscmp(key, L"CN") || _wcsicmp(PathFindFileNameW(c->exe), L"AzurPromilia.exe"))
        return TRUE;
    /* A manual region label alone cannot identify a generic CN/TW/KR executable. */
    Clients *known = calloc(1, sizeof(*known));
    if (!known)
        return FALSE;
    BOOL matched = FALSE, registered = FALSE;
    if (discover(known, TRUE))
        for (int i = 0; i < known->count; ++i)
            if (!_wcsicmp(c->exe, known->items[i].exe)) {
                registered = TRUE;
                matched = !wcscmp(key, known->items[i].key);
                break;
            }
    free(known);
    if (registered)
        return matched;
    const wchar_t *name = PathFindFileNameW(c->launcher);
    return (!wcscmp(key, L"TW") && PathMatchSpecW(name, L"launcherTW*.exe")) ||
           (!wcscmp(key, L"KR") && PathMatchSpecW(name, L"Nexon*.exe"));
}
void retain_selected_client(Clients *v, const Client *previous, BOOL all) {
    if (!previous->exe[0] || v->count >= COUNT(v->items) ||
        (MAINLAND && !all && wcscmp(previous->key, L"CN")) || (!MAINLAND && !wcscmp(previous->key, L"CN")))
        return;
    for (int i = 0; i < v->count; ++i)
        if (!_wcsicmp(previous->exe, v->items[i].exe))
            return;
    Client verified;
    if (client_at(&verified, previous->key, previous->root) && !_wcsicmp(previous->exe, verified.exe))
        v->items[v->count++] = verified;
}
static void add(Clients *v, const wchar_t *key, const wchar_t *dir, BOOL all, BOOL allowGeneric) {
    if (!dir[0] || (!MAINLAND && !wcscmp(key, L"CN")) || (MAINLAND && !all && wcscmp(key, L"CN")) ||
        v->count >= COUNT(v->items))
        return;
    Client c;
    if (!resolve_client(&c, key, dir, allowGeneric))
        return;
    for (int i = 0; i < v->count; i++)
        if (!_wcsicmp(c.exe, v->items[i].exe)) {
            if (!wcscmp(c.key, v->items[i].key) && !v->items[i].launcher[0] && c.launcher[0])
                v->items[i] = c;
            return;
        }
    v->items[v->count++] = c;
}
static void scan_drive(Clients *v, const wchar_t *drive, BOOL all) {
    Path dir;
    if (pathjoin(dir, drive, L"AzurPromilia")) {
        if (MAINLAND)
            add(v, L"CN", dir, all, FALSE);
        // A generic game EXE under this shared directory does not identify a TW installation.
        add(v, L"TW", dir, all, FALSE);
    }
    if (MAINLAND && pathjoin(dir, drive, L"AzurPromilia bilibili"))
        add(v, L"CN", dir, all, FALSE);
    if (MAINLAND && !all)
        return;
    if (pathjoin(dir, drive, L"YostarGames"))
        add(v, L"JP", dir, all, TRUE);
    if (pathjoin(dir, drive, L"JIMI"))
        add(v, L"TW", dir, all, TRUE);
    if (pathjoin(dir, drive, L"Nexon"))
        add(v, L"KR", dir, all, TRUE);
}
static BOOL jp_icon_game_dir(HKEY base, const wchar_t *sub, Path gameDir) {
    Path icon, parent;
    DWORD size = sizeof(icon);
    if (RegGetValueW(base, sub, L"DisplayIcon", RRF_RT_REG_SZ, NULL, icon, &size))
        return FALSE;
    PathParseIconLocationW(icon);
    if (PathIsRelativeW(icon) || PathIsUNCW(icon) ||
        _wcsicmp(PathFindFileNameW(icon), L"AZUPRO_JP_Gamelauncher.exe") || !file(icon))
        return FALSE;
    StringCchCopyW(parent, CAP, icon);
    if (!PathRemoveFileSpecW(parent) || _wcsicmp(PathFindFileNameW(parent), L"AZUPRO_JP_Gamelauncher"))
        return FALSE;
    return PathRemoveFileSpecW(parent) && pathjoin(gameDir, parent, L"AZUPRO_JP") && directory(gameDir);
}
BOOL discover(Clients *v, BOOL all) {
    v->count = 0;
    const wchar_t *uninstall = L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall";
    for (int view = 0; view < 4; view++) {
        HKEY base;
        if (RegOpenKeyExW(view >= 2 ? HKEY_CURRENT_USER : HKEY_LOCAL_MACHINE, uninstall, 0,
                          KEY_READ | ((view & 1) ? KEY_WOW64_32KEY : KEY_WOW64_64KEY), &base))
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
                if (!key && (StrStrIW(name, L"Azur Promilia") || StrStrIW(name, L"AzurPromilia"))) {
                    wchar_t publisher[256] = L"";
                    size = sizeof(publisher);
                    RegGetValueW(base, sub, L"Publisher", RRF_RT_REG_SZ, NULL, publisher, &size);
                    if (StrStrIW(publisher, L"Nexon") || StrStrIW(dir, L"Nexon"))
                        key = L"KR";
                    else if (StrStrIW(publisher, L"Yostar") || StrStrIW(dir, L"Yostar"))
                        key = L"JP";
                    else if (StrStrIW(publisher, L"JIMI") || StrStrIW(dir, L"JIMI"))
                        key = L"TW";
                    else if (StrStrIW(publisher, L"Manjuu"))
                        key = L"CN";
                    else {
                        add(v, L"TW", dir, TRUE, FALSE);
                        add(v, L"JP", dir, TRUE, FALSE);
                        add(v, L"KR", dir, TRUE, FALSE);
                    }
                }
                if (key)
                    add(v, key, dir, TRUE, TRUE);
            }
            if (key && !wcscmp(key, L"JP") && jp_icon_game_dir(base, sub, dir))
                add(v, key, dir, TRUE, TRUE);
        }
        RegCloseKey(base);
    }
    DWORD mask = GetLogicalDrives();
    for (int i = 0; i < 26; i++)
        if (mask & (1u << i)) {
            Path drive = L"A:\\";
            drive[0] = (wchar_t)(L'A' + i);
            if (GetDriveTypeW(drive) != DRIVE_FIXED)
                continue;
            scan_drive(v, drive, all);
        }
    // Keep registry identities during disk discovery: a registered TW client may use the CN filename.
    if (MAINLAND && !all) {
        int count = 0;
        for (int i = 0; i < v->count; ++i)
            if (!wcscmp(v->items[i].key, L"CN")) {
                if (count != i)
                    v->items[count] = v->items[i];
                ++count;
            }
        v->count = count;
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
            if (PathMatchSpecW(e.szExeFile, L"launcher*.exe") || !_wcsnicmp(e.szExeFile, L"nexon", 5)) {
                HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, e.th32ProcessID);
                Path image;
                DWORD n = CAP;
                if (!p || !QueryFullProcessImageNameW(p, 0, image, &n) || StrStrIW(image, L"AzurPromilia") ||
                    StrStrIW(image, L"Nexon") || StrStrIW(image, L"JIMI"))
                    busy = TRUE;
                if (p)
                    CloseHandle(p);
            }
        } while (!busy && Process32NextW(h, &e));
    CloseHandle(h);
    return busy;
}
