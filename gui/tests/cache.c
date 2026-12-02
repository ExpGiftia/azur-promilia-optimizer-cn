#include "optimizer.h"
/* This executable links only the cache implementation and common Win32 helpers.
   The sandbox must be a newly created directory with the supplied marker. */
const wchar_t *tr(const wchar_t *id) { return id; }
BOOL reset_tasks(void) { return TRUE; }
BOOL game_busy(void) { return FALSE; }
#define CHECK(x)                                                                                               \
    do {                                                                                                       \
        if (!(x)) {                                                                                            \
            fwprintf(stderr, L"line %d; Win32 error %lu\n", __LINE__, GetLastError());                         \
            return 1;                                                                                          \
        }                                                                                                      \
    } while (0)
static BOOL sample(const wchar_t *root, const wchar_t *name) {
    Path dir, p;
    pathjoin(dir, root, name);
    if (SHCreateDirectoryExW(NULL, dir, NULL) != ERROR_SUCCESS && !directory(dir))
        return FALSE;
    pathjoin(p, dir, L"test.spcb");
    FILE *f = _wfopen(p, L"wb");
    if (!f)
        return FALSE;
    fwrite("cache", 1, 5, f);
    return fclose(f) == 0;
}
int wmain(int argc, wchar_t **args) {
    if (argc != 2)
        return 1;
    Path tmp, marker, backup, shader, real;
    pathjoin(marker, args[1], L".native-cache-test");
    CHECK(file(marker));
    pathjoin(tmp, args[1], L"temp");
    CHECK(CreateDirectoryW(tmp, NULL));
    CHECK(SetEnvironmentVariableW(L"TMP", tmp) && SetEnvironmentVariableW(L"TEMP", tmp));
    Path verify;
    GetTempPathW(CAP, verify);
    PathRemoveBackslashW(verify);
    CHECK(!_wcsicmp(tmp, verify));
    CHECK(sample(tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache"));
    CHECK(sample(tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache.ram-backup"));
    Path sibling;
    CHECK(sample(tmp, L"manjuu\\OtherGame\\ShaderProgramCodeCache"));
    pathjoin(sibling, tmp, L"manjuu\\OtherGame\\ShaderProgramCodeCache\\test.spcb");
    pathjoin(shader, tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache\\test.spcb");
    pathjoin(backup, tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache.ram-backup\\test.spcb");
    Stats s = {0};
    CHECK(snapshot_cache(FALSE, &s) && s.files == 1 && s.bytes == 5 && file(shader));
    Job j = {0};
    j.action = MOVE;
    pathjoin(j.dest, tmp, L"AzurPromilia_Cache");
    CHECK(!cache_action(&j) && file(shader));
    pathjoin(j.dest, args[1], L"AzurPromilia_Cache");
    CHECK(cache_action(&j));
    CHECK(cache_action(&j));
    pathjoin(real, j.dest, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache\\test.spcb");
    CHECK(file(shader) && file(real));
    Path emptyDest;
    pathjoin(emptyDest, j.dest, L"manju\\AzurPromilia");
    CHECK(RemoveDirectoryW(emptyDest));
    j.action = HEAL;
    CHECK(cache_action(&j) && directory(emptyDest) && file(sibling));
    j.action = CLEAN;
    CHECK(cache_action(&j) && !file(shader) && !file(real) && file(backup) && file(sibling));
    Path root;
    pathjoin(root, tmp, L"manjuu\\AzurPromilia");
    CHECK(GetFileAttributesW(root) & FILE_ATTRIBUTE_REPARSE_POINT);
    j.action = RESTORE_CACHE;
    CHECK(cache_action(&j) && !directory(root));
    pathjoin(backup, j.dest, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache.ram-backup\\test.spcb");
    CHECK(file(backup));
    CHECK(sample(tmp, L"YostarJP\\AzurPromiliaJP\\ShaderProgramCodeCache"));
    CHECK(sample(tmp, L"nexon\\AzurPromiliaKR\\ShaderProgramCodeCache"));
    CHECK(sample(tmp, L"nexon\\OtherGame\\ShaderProgramCodeCache"));
    CHECK(snapshot_cache(FALSE, &s) && s.files == (MAINLAND ? 0 : 2));
    CHECK(snapshot_cache(TRUE, &s) && s.files == 2 && s.bytes == 10);
    CHECK(sample(tmp, L"manjuu\\AzurPromilia\\ShaderProgramCodeCache.ram-backup"));
    j.action = MOVE;
    CHECK(!cache_action(&j));
    CHECK(!(GetFileAttributesW(root) & FILE_ATTRIBUTE_REPARSE_POINT));
    wprintf(L"PASS preview, cleanup, backup preservation, junction migration, retry, restore, overlap and "
            L"collision.\n");
    return 0;
}
