#include <wctype.h>
#include "optimizer.h"
#include <winioctl.h>
#include <stddef.h>
typedef struct {
    DWORD tag;
    WORD length, reserved, subOffset, subLength, printOffset, printLength;
    wchar_t names[2 * CAP + 10];
} Mount;
static BOOL junction(const wchar_t *p, Path target) {
    HANDLE h = CreateFileW(p, 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL, OPEN_EXISTING,
                           FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS, NULL);
    if (h == INVALID_HANDLE_VALUE)
        return FALSE;
    BYTE buf[MAXIMUM_REPARSE_DATA_BUFFER_SIZE];
    DWORD used = 0;
    BOOL ok = DeviceIoControl(h, FSCTL_GET_REPARSE_POINT, NULL, 0, buf, sizeof(buf), &used, NULL);
    CloseHandle(h);
    Mount *m = (Mount *)buf;
    if (!ok || used < 16 || m->tag != IO_REPARSE_TAG_MOUNT_POINT || 16u + m->subOffset + m->subLength > used)
        return FALSE;
    const wchar_t *s = (wchar_t *)((BYTE *)m->names + m->subOffset);
    size_t n = m->subLength / 2;
    if (n < 7 || n >= CAP || wcsncmp(s, L"\\??\\", 4))
        return FALSE;
    return SUCCEEDED(StringCchCopyNW(target, CAP, s + 4, n - 4));
}
static BOOL create_link(const wchar_t *p, const wchar_t *dest) {
    Mount m = {0};
    size_t n = wcslen(dest);
    if (n >= CAP - 5)
        return FALSE;
    StringCchPrintfW(m.names, COUNT(m.names), L"\\??\\%s", dest);
    m.tag = IO_REPARSE_TAG_MOUNT_POINT;
    m.subLength = (WORD)((n + 4) * 2);
    m.printOffset = m.subLength + 2;
    m.printLength = (WORD)(n * 2);
    wcscpy_s(m.names + m.printOffset / 2, COUNT(m.names) - m.printOffset / 2, dest);
    m.length = 8 + m.printOffset + m.printLength + 2;
    if (!CreateDirectoryW(p, NULL))
        return failure(p, GetLastError());
    HANDLE h = CreateFileW(p, GENERIC_WRITE, 0, NULL, OPEN_EXISTING,
                           FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    DWORD used;
    BOOL ok = h != INVALID_HANDLE_VALUE &&
              DeviceIoControl(h, FSCTL_SET_REPARSE_POINT, &m, 8 + m.length, NULL, 0, &used, NULL);
    DWORD err = GetLastError();
    if (h != INVALID_HANDLE_VALUE)
        CloseHandle(h);
    if (!ok) {
        RemoveDirectoryW(p);
        return failure(p, err);
    }
    return TRUE;
}
static BOOL rooted(const wchar_t *p, const wchar_t *root) {
    size_t n = wcslen(root);
    while (n && root[n - 1] == L'\\')
        n--;
    return !_wcsnicmp(p, root, n) && (p[n] == 0 || p[n] == L'\\');
}
static BOOL physical(const wchar_t *p) {
    Path part;
    if (FAILED(StringCchCopyW(part, CAP, p)) || PathIsRelativeW(part) || PathIsUNCW(part))
        return FALSE;
    do {
        DWORD a = GetFileAttributesW(part);
        if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_REPARSE_POINT))
            return FALSE;
    } while (!PathIsRootW(part) && PathRemoveFileSpecW(part));
    return TRUE;
}
typedef enum { MOVE_FILE, STAGE_CLEAN, MAKE_DIR, DROP_DIR, MAKE_LINK, DROP_LINK } ChangeType;
struct CacheChange {
    CacheChange *previous;
    ChangeType kind;
    wchar_t *from, *to;
};
static BOOL move_file(const wchar_t *from, const wchar_t *to) {
    if (MoveFileExW(from, to, MOVEFILE_WRITE_THROUGH))
        return TRUE;
    if (GetLastError() != ERROR_NOT_SAME_DEVICE || !CopyFileW(from, to, TRUE))
        return FALSE;
    if (DeleteFileW(from))
        return TRUE;
    DWORD e = GetLastError();
    if (!DeleteFileW(to))
        failure(to, GetLastError());
    SetLastError(e);
    return FALSE;
}
static BOOL change(CacheChange **log, ChangeType type, const wchar_t *from, const wchar_t *to) {
    CacheChange *c = calloc(1, sizeof(*c));
    if (!c || !(c->from = _wcsdup(from)) || (to && !(c->to = _wcsdup(to)))) {
        if (c) {
            free(c->from);
            free(c);
        }
        return failure(from, ERROR_OUTOFMEMORY);
    }
    BOOL ok;
    switch (type) {
    case MAKE_LINK:
        ok = create_link(from, to);
        break;
    case MAKE_DIR:
        ok = CreateDirectoryW(from, NULL);
        break;
    case DROP_LINK:
    case DROP_DIR:
        ok = RemoveDirectoryW(from);
        break;
    default:
        ok = move_file(from, to);
        break;
    }
    if (!ok) {
        DWORD err = GetLastError();
        free(c->from);
        free(c->to);
        free(c);
        return failure(from, err);
    }
    c->previous = *log;
    c->kind = type;
    *log = c;
    return TRUE;
}
static BOOL mkdir_p(const wchar_t *p, CacheChange **log) {
    if (directory(p))
        return TRUE;
    Path parent;
    if (FAILED(StringCchCopyW(parent, CAP, p)) || !PathRemoveFileSpecW(parent) || !_wcsicmp(p, parent))
        return failure(p, ERROR_PATH_NOT_FOUND);
    return mkdir_p(parent, log) && change(log, MAKE_DIR, p, NULL);
}
BOOL cache_finish(CacheChange *c, BOOL ok) {
    DWORD original = GetLastError();
    if (!ok && c)
        say(L"%s", tr(L"recover"));
    BOOL complete = TRUE;
    while (c) {
        CacheChange *prev = c->previous;
        BOOL done = TRUE;
        if (!ok) {
            switch (c->kind) {
            case MAKE_DIR:
            case MAKE_LINK:
                done = RemoveDirectoryW(c->from);
                break;
            case DROP_LINK:
                done = create_link(c->from, c->to);
                break;
            case DROP_DIR:
                done = CreateDirectoryW(c->from, NULL);
                break;
            default:
                done = move_file(c->to, c->from);
                break;
            }
        } else if (c->kind == STAGE_CLEAN && !DeleteFileW(c->to)) {
            original = GetLastError();
            failure(c->to, original);
            complete = FALSE;
            done = move_file(c->to, c->from);
        }
        if (!done) {
            DWORD e = GetLastError();
            failure(c->from, e);
            if (c->to)
                say(L"%s", c->to);
            complete = FALSE;
        }
        free(c->from);
        free(c->to);
        free(c);
        c = prev;
    }
    if (!complete)
        say(L"%s", tr(L"recoverFail"));
    SetLastError(original);
    return ok && complete;
}
static BOOL stage_clean(const wchar_t *src, DWORD attributes, CacheChange **log) {
    if (attributes & FILE_ATTRIBUTE_READONLY)
        return failure(src, ERROR_ACCESS_DENIED);
    GUID id;
    wchar_t guid[40];
    Path tmp;
    if (FAILED(CoCreateGuid(&id)) || !StringFromGUID2(&id, guid, COUNT(guid)) ||
        FAILED(StringCchPrintfW(tmp, CAP, L"%s.%s.pending", src, guid)))
        return failure(src, ERROR_FILENAME_EXCED_RANGE);
    return change(log, STAGE_CLEAN, src, tmp);
}
static BOOL walk(const wchar_t *dir, const wchar_t *dest, BOOL clean, BOOL shader, Stats *stats, unsigned depth,
                 BOOL (*visitor)(void *, const wchar_t *, ULONGLONG), void *context, CacheChange **log) {
    if (depth > 32)
        return failure(dir, ERROR_DIRECTORY);
    Path pattern;
    if (!pathjoin(pattern, dir, L"*"))
        return failure(dir, ERROR_FILENAME_EXCED_RANGE);
    WIN32_FIND_DATAW d;
    HANDLE h = FindFirstFileW(pattern, &d);
    if (h == INVALID_HANDLE_VALUE) {
        DWORD e = GetLastError();
        return e == ERROR_FILE_NOT_FOUND || failure(dir, e);
    }
    BOOL ok = TRUE;
    do {
        if (!wcscmp(d.cFileName, L".") || !wcscmp(d.cFileName, L".."))
            continue;
        Path src, to;
        if (!pathjoin(src, dir, d.cFileName) || (dest && !pathjoin(to, dest, d.cFileName))) {
            ok = failure(dir, ERROR_FILENAME_EXCED_RANGE);
            break;
        }
        BOOL isDir = (d.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
        BOOL isShader = isDir && !_wcsicmp(d.cFileName, L"ShaderProgramCodeCache");
        if (d.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) {
            if (dest) {
                ok = failure(src, ERROR_REPARSE_TAG_MISMATCH);
                break;
            }
            Path target;
            if (!isShader || !junction(src, target) || (clean && StrStrIW(target, L"\\AzurShader\\")))
                continue;
        }
        if (isDir) {
            if (!dest && (StrStrIW(d.cFileName, L".ram-backup") || StrStrIW(d.cFileName, L".azur-ram-backup")))
                continue;
            if (dest && (!physical(to) || !mkdir_p(to, log))) {
                ok = FALSE;
                break;
            }
            ok =
                walk(src, dest ? to : NULL, clean, shader || isShader, stats, depth + 1, visitor, context, log);
            if (ok && dest)
                ok = change(log, DROP_DIR, src, NULL);
        } else if (dest) {
            ok = change(log, MOVE_FILE, src, to);
        } else if (shader && !_wcsicmp(PathFindExtensionW(src), L".spcb")) {
            if (visitor && !visitor(context, src, ((ULONGLONG)d.nFileSizeHigh << 32) | d.nFileSizeLow)) {
                ok = FALSE;
                break;
            }
            stats->files++;
            stats->bytes += ((ULONGLONG)d.nFileSizeHigh << 32) | d.nFileSizeLow;
            if (clean)
                ok = stage_clean(src, d.dwFileAttributes, log);
        }
    } while (ok && FindNextFileW(h, &d));
    DWORD err = GetLastError();
    FindClose(h);
    SetLastError(err);
    return ok && (err == ERROR_NO_MORE_FILES || failure(dir, err));
}
typedef BOOL (*RootFn)(const wchar_t *, const wchar_t *, void *);
static BOOL each_root(BOOL all, RootFn fn, void *ctx) {
    Path temp, p, nexon;
    if (!GetTempPathW(CAP, temp))
        return FALSE;
    const wchar_t *names[] = {L"manjuu\\AzurPromilia", L"manju\\AzurPromilia", L"YostarJP\\AzurPromiliaJP"};
    for (int i = 0; i < (MAINLAND && !all ? 2 : 3); i++) {
        if (!pathjoin(p, temp, names[i]) || !fn(p, names[i], ctx))
            return FALSE;
    }
    if (MAINLAND && !all)
        return TRUE;
    pathjoin(nexon, temp, L"nexon");
    if (!directory(nexon) || !physical(nexon))
        return TRUE;
    Path pattern;
    pathjoin(pattern, nexon, L"AzurPromilia*");
    WIN32_FIND_DATAW d;
    HANDLE h = FindFirstFileW(pattern, &d);
    if (h == INVALID_HANDLE_VALUE) {
        DWORD e = GetLastError();
        return e == ERROR_FILE_NOT_FOUND || failure(nexon, e);
    }
    BOOL ok = TRUE;
    do {
        if (d.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            Path leaf;
            StringCchPrintfW(leaf, CAP, L"nexon-%s", d.cFileName);
            ok = pathjoin(p, nexon, d.cFileName) && fn(p, leaf, ctx);
        }
    } while (ok && FindNextFileW(h, &d));
    DWORD e = GetLastError();
    FindClose(h);
    SetLastError(e);
    return ok && (e == ERROR_NO_MORE_FILES || failure(nexon, e));
}
typedef struct {
    const Job *job;
    Stats s;
    CacheChange **log;
} Context;
static BOOL can_move(const wchar_t *from, const wchar_t *to, unsigned depth) {
    if (depth > 32)
        return failure(from, ERROR_DIRECTORY);
    Path pattern;
    if (!pathjoin(pattern, from, L"*"))
        return FALSE;
    WIN32_FIND_DATAW item;
    HANDLE h = FindFirstFileW(pattern, &item);
    if (h == INVALID_HANDLE_VALUE) {
        DWORD e = GetLastError();
        return e == ERROR_FILE_NOT_FOUND || failure(from, e);
    }
    BOOL ok = TRUE;
    do {
        if (!wcscmp(item.cFileName, L".") || !wcscmp(item.cFileName, L".."))
            continue;
        Path src, dest;
        if (!pathjoin(src, from, item.cFileName) || !pathjoin(dest, to, item.cFileName)) {
            ok = FALSE;
            break;
        }
        if (item.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) {
            ok = failure(src, ERROR_REPARSE_TAG_MISMATCH);
            break;
        }
        DWORD attr = GetFileAttributesW(dest);
        BOOL dir = (item.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
        if (attr != INVALID_FILE_ATTRIBUTES &&
            (!dir || !(attr & FILE_ATTRIBUTE_DIRECTORY) || (attr & FILE_ATTRIBUTE_REPARSE_POINT))) {
            ok = failure(dest, ERROR_ALREADY_EXISTS);
            break;
        }
        if (dir)
            ok = can_move(src, dest, depth + 1);
    } while (ok && FindNextFileW(h, &item));
    DWORD err = GetLastError();
    FindClose(h);
    SetLastError(err);
    return ok && (err == ERROR_NO_MORE_FILES || failure(from, err));
}
/* A legacy publisher junction may also serve other games. Detach it only when
   it contains the expected game alone. Its destination and files are retained. */
static BOOL exclusive_legacy_root(const wchar_t *target, const wchar_t *game) {
    Path pattern;
    if (!pathjoin(pattern, target, L"*"))
        return FALSE;
    WIN32_FIND_DATAW d;
    HANDLE h = FindFirstFileW(pattern, &d);
    if (h == INVALID_HANDLE_VALUE) {
        DWORD e = GetLastError();
        return e == ERROR_FILE_NOT_FOUND || failure(target, e);
    }
    BOOL ok = TRUE;
    do {
        if (wcscmp(d.cFileName, L".") && wcscmp(d.cFileName, L"..") && _wcsicmp(d.cFileName, game)) {
            Path sibling;
            if (pathjoin(sibling, target, d.cFileName))
                say(L"%s: %s", tr(L"sharedPublisher"), sibling);
            ok = FALSE;
            break;
        }
    } while (FindNextFileW(h, &d));
    DWORD e = ok ? GetLastError() : ERROR_DIR_NOT_EMPTY;
    FindClose(h);
    return (ok && e == ERROR_NO_MORE_FILES) || failure(target, e);
}
static BOOL operate(const wchar_t *root, const wchar_t *name, void *data) {
    Context *ctx = data;
    const Job *j = ctx->job;
    Path parent;
    StringCchCopyW(parent, CAP, root);
    PathRemoveFileSpecW(parent);
    DWORD pa = GetFileAttributesW(parent);
    BOOL legacy = wcschr(name, L'\\') && pa != INVALID_FILE_ATTRIBUTES && (pa & FILE_ATTRIBUTE_REPARSE_POINT);
    if (legacy) {
        Path actual;
        if (!junction(parent, actual))
            return failure(parent, ERROR_REPARSE_TAG_MISMATCH);
        if (j->action == STATUS) {
            say(L"%s  →  %s", parent, actual);
        }
        if (j->action == RESTORE_ALL || j->action == RESTORE_CACHE) {
            if (!exclusive_legacy_root(actual, PathFindFileNameW(root)))
                return FALSE;
            return change(ctx->log, DROP_LINK, parent, actual);
        }
        if (j->action == MOVE || j->action == HEAL || j->action == INSTALL) {
            Path expected, child, temp;
            if (!GetTempPathW(CAP, temp) || !pathjoin(expected, j->dest, PathFindFileNameW(parent)) ||
                _wcsicmp(expected, actual) || rooted(expected, temp) || !physical(expected))
                return failure(parent, ERROR_ALREADY_ASSIGNED);
            if (!pathjoin(child, expected, PathFindFileNameW(root)) || !physical(child))
                return failure(parent, ERROR_BAD_PATHNAME);
            return mkdir_p(child, ctx->log) && (directory(root) || failure(root, ERROR_PATH_NOT_FOUND));
        }
    }
    DWORD a = GetFileAttributesW(root);
    BOOL exists = a != INVALID_FILE_ATTRIBUTES;
    if (!exists && GetLastError() != ERROR_FILE_NOT_FOUND && GetLastError() != ERROR_PATH_NOT_FOUND)
        return failure(root, GetLastError());
    Path target = L"";
    BOOL link = exists && (a & FILE_ATTRIBUTE_REPARSE_POINT);
    if (link && !junction(root, target))
        return failure(root, ERROR_REPARSE_TAG_MISMATCH);
    if (j->action == STATUS) {
        say(L"%s   %s", root, link ? target : exists ? L"•" : L"—");
        return TRUE;
    }
    if (j->action == RESTORE_CACHE || j->action == RESTORE_ALL) {
        return !link || change(ctx->log, DROP_LINK, root, target);
    }
    if (j->action == MOVE || j->action == HEAL || j->action == INSTALL) {
        Path dest, temp;
        GetTempPathW(CAP, temp);
        if (!pathjoin(dest, j->dest, name) || !physical(dest) || rooted(dest, temp) || rooted(root, dest))
            return failure(j->dest, ERROR_BAD_PATHNAME);
        if (link) {
            if (_wcsicmp(dest, target))
                return failure(root, ERROR_ALREADY_ASSIGNED);
            return mkdir_p(dest, ctx->log) && (directory(root) || failure(root, ERROR_PATH_NOT_FOUND));
        }
        if (exists && !can_move(root, dest, 0))
            return FALSE;
        if (!mkdir_p(dest, ctx->log))
            return FALSE;
        if (exists && (!walk(root, dest, FALSE, FALSE, &ctx->s, 0, NULL, NULL, ctx->log) ||
                       !change(ctx->log, DROP_DIR, root, NULL)))
            return FALSE;
        return mkdir_p(parent, ctx->log) && change(ctx->log, MAKE_LINK, root, dest) &&
               (directory(root) || failure(root, ERROR_PATH_NOT_FOUND));
    }
    if (!exists)
        return TRUE;
    return walk(root, NULL, j->action == CLEAN, FALSE, &ctx->s, 0, NULL, NULL,
                ctx->log);
}
BOOL snapshot_cache(BOOL all, Stats *s) {
    Job j = {0};
    j.action = PREVIEW;
    Context c = {&j};
    BOOL ok = each_root(all, operate, &c);
    *s = c.s;
    return ok;
}
static BOOL check_ram_cache(const wchar_t *root, const wchar_t *name, void *data) {
    (void)name;
    (void)data;
    Path shader, backup, target;
    if (!pathjoin(shader, root, L"ShaderProgramCodeCache") ||
        !pathjoin(backup, root, L"ShaderProgramCodeCache.azur-ram-backup"))
        return failure(root, ERROR_FILENAME_EXCED_RANGE);
    DWORD attr = GetFileAttributesW(shader);
    if (directory(backup) || (attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_REPARSE_POINT) &&
        junction(shader, target) && StrStrIW(target, L"\\AzurShader\\")))
        return failure(tr(L"ramBusy"), ERROR_BUSY);
    return TRUE;
}

BOOL cache_apply(const Job *j, CacheChange **changes) {
    if (j->action == MOVE && j->waitExit) {
        ULONGLONG limit = GetTickCount64() + 8ull * 60 * 60 * 1000;
        while (game_busy()) {
            if (GetTickCount64() >= limit)
                return failure(tr(L"waitExit"), WAIT_TIMEOUT);
            if (WaitForSingleObject(cancelMonitor, 1000) == WAIT_OBJECT_0)
                return failure(tr(L"waitExit"), ERROR_CANCELLED);
        }
    }
    if (j->action != PREVIEW && j->action != STATUS &&
        !(j->forceOnce && (j->action == CLEAN || j->action == MOVE)) && game_busy())
        return failure(tr(L"cacheHint"), ERROR_BUSY);
    BOOL all = j->all || j->action == RESTORE_CACHE || j->action == RESTORE_ALL;
    if (j->action == MOVE || j->action == INSTALL || j->action == HEAL) {
        Path canonical;
        DWORD n = GetFullPathNameW(j->dest, CAP, canonical, NULL);
        if (!n || n >= CAP || _wcsicmp(canonical, j->dest) ||
            _wcsicmp(PathFindFileNameW(canonical), L"AzurPromilia_Cache"))
            return failure(j->dest, ERROR_BAD_PATHNAME);
    }
    if ((j->action == MOVE || j->action == INSTALL || j->action == HEAL ||
         j->action == RESTORE_CACHE || j->action == RESTORE_ALL) && !each_root(all, check_ram_cache, NULL))
        return FALSE;
    Context c = {j, {0}, changes};
    BOOL ok = each_root(all, operate, &c);
    if (ok && (j->action == PREVIEW || j->action == CLEAN))
        say(L"%llu %s   ·   %.1f MiB", c.s.files, tr(c.s.files == 1 ? L"file" : L"files"), c.s.bytes / 1048576.0);
    return ok;
}
BOOL cache_action(const Job *j) {
    CacheChange *changes = NULL;
    BOOL ok = cache_apply(j, &changes);
    if (ok && (j->action == RESTORE_ALL || j->action == RESTORE_CACHE))
        ok = reset_tasks();
    return cache_finish(changes, ok);
}

typedef struct SeenFile {
    struct SeenFile *next;
    wchar_t path[1];
} SeenFile;
typedef struct RootBaseline {
    struct RootBaseline *next;
    Path path;
    ULONGLONG bytes;
    BOOL initialized;
} RootBaseline;
typedef struct {
    FILE *csv;
    SeenFile *seen[1021];
    RootBaseline *roots;
    ULONGLONG newFiles, newBytes;
    BOOL initial;
} CacheRecording;
static BOOL visit_file(void *context, const wchar_t *path, ULONGLONG bytes) {
    CacheRecording *r = context;
    unsigned hash = 2166136261u;
    for (const wchar_t *c = path; *c; c++)
        hash = (hash ^ (unsigned)towlower(*c)) * 16777619u;
    unsigned i = hash % COUNT(r->seen);
    for (SeenFile *node = r->seen[i]; node; node = node->next)
        if (!_wcsicmp(node->path, path))
            return TRUE;
    size_t len = wcslen(path);
    SeenFile *node = malloc(sizeof(*node) + len * sizeof(wchar_t));
    if (!node)
        return FALSE;
    wcscpy_s(node->path, len + 1, path);
    node->next = r->seen[i];
    r->seen[i] = node;
    if (!r->initial) {
        r->newFiles++;
        r->newBytes += bytes;
    }
    return TRUE;
}
static BOOL record_root(const wchar_t *root, const wchar_t *name, void *ctx) {
    CacheRecording *r = ctx;
    RootBaseline *base = r->roots;
    while (base && _wcsicmp(base->path, root))
        base = base->next;
    if (!base) {
        base = calloc(1, sizeof(*base));
        if (!base)
            return FALSE;
        StringCchCopyW(base->path, CAP, root);
        base->next = r->roots;
        r->roots = base;
    }
    Stats sample = {0};
    r->newFiles = r->newBytes = 0;
    if (directory(root) && !walk(root, NULL, FALSE, FALSE, &sample, 0, visit_file, r, NULL))
        return FALSE;
    if (!base->initialized) {
        base->bytes = sample.bytes;
        base->initialized = TRUE;
    }
    SYSTEMTIME t;
    GetLocalTime(&t);
    char utf8[4 * CAP];
    if (!WideCharToMultiByte(CP_UTF8, 0, root, -1, utf8, sizeof(utf8), NULL, NULL))
        return FALSE;
    fprintf(r->csv, "%04u-%02u-%02u %02u:%02u:%02u,\"%s\",%llu,%.2f,%llu,%.2f,%.2f\n", t.wYear, t.wMonth,
            t.wDay, t.wHour, t.wMinute, t.wSecond, utf8, sample.files, sample.bytes / 1048576.0, r->newFiles,
            r->newBytes / 1048576.0, ((LONGLONG)sample.bytes - (LONGLONG)base->bytes) / 1048576.0);
    if (r->newFiles || r->initial)
        say(L"%s   ·   %llu %s   ·   %.1f MiB", name, sample.files, tr(sample.files == 1 ? L"file" : L"files"),
            sample.bytes / 1048576.0);
    return !ferror(r->csv);
}
BOOL record_cache(const Job *j, FILE *out) {
    CacheRecording r = {0};
    r.csv = out;
    r.initial = TRUE;
    fprintf(out, "Time,Path,FileCount,TotalMB,NewFiles,NewMB,DeltaFromStartMB\n");
    ULONGLONG end = GetTickCount64() + 60000ull * j->minutes;
    BOOL ok;
    do {
        ok = each_root(j->all, record_root, &r) && fflush(out) == 0;
        r.initial = FALSE;
    } while (ok && GetTickCount64() < end &&
             WaitForSingleObject(cancelMonitor, j->interval > 0 ? j->interval * 1000 : 5000) == WAIT_TIMEOUT);
    for (size_t i = 0; i < COUNT(r.seen); i++)
        while (r.seen[i]) {
            SeenFile *p = r.seen[i];
            r.seen[i] = p->next;
            free(p);
        }
    while (r.roots) {
        RootBaseline *p = r.roots;
        r.roots = p->next;
        free(p);
    }
    return ok;
}

typedef struct {
    Path *paths;
    size_t count, cap;
} Folders;
static BOOL list_existing(const wchar_t *root, const wchar_t *name, void *ctx) {
    (void)name;
    Folders *f = ctx;
    if (directory(root) && f->count < f->cap)
        StringCchCopyW(f->paths[f->count++], CAP, root);
    return TRUE;
}
size_t cache_folders(BOOL all, Path *paths, size_t cap) {
    Folders f = {paths, 0, cap};
    each_root(all, list_existing, &f);
    return f.count;
}
