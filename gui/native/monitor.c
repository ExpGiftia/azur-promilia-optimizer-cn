#include "optimizer.h"
#include <pdh.h>
#include <pdhmsg.h>
#include <psapi.h>
#include <winhttp.h>
static double peak_gpu(PDH_HCOUNTER c) {
    DWORD bytes = 0, count = 0;
    if (!c || PdhGetFormattedCounterArrayW(c, PDH_FMT_DOUBLE, &bytes, &count, NULL) != PDH_MORE_DATA)
        return -1;
    PDH_FMT_COUNTERVALUE_ITEM_W *items = malloc(bytes);
    if (!items)
        return -1;
    double max = -1;
    if (PdhGetFormattedCounterArrayW(c, PDH_FMT_DOUBLE, &bytes, &count, items) == ERROR_SUCCESS)
        for (DWORD i = 0; i < count; i++)
            if (items[i].FmtValue.CStatus <= 1 && items[i].FmtValue.doubleValue > max)
                max = items[i].FmtValue.doubleValue;
    free(items);
    return max;
}
typedef struct {
    HANDLE handle;
    DWORD pid;
    ULONGLONG lastTick;
    IO_COUNTERS lastIo;
} GameProbe;

static void refresh_game(GameProbe *probe, const wchar_t *exe) {
    DWORD exitCode;
    if (probe->handle) {
        if (GetExitCodeProcess(probe->handle, &exitCode) && exitCode == STILL_ACTIVE)
            return;
        CloseHandle(probe->handle);
        ZeroMemory(probe, sizeof(*probe));
    }
    DWORD pid = process_id(exe);
    if (!pid)
        return;
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    Path actual;
    DWORD count = CAP;
    if (h && QueryFullProcessImageNameW(h, 0, actual, &count) && !_wcsicmp(actual, exe)) {
        probe->handle = h;
        probe->pid = pid;
    } else if (h) {
        CloseHandle(h);
    }
}

static ULONGLONG file_ticks(FILETIME ft) {
    return ((ULONGLONG)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
}

static void write_game_sample(FILE *f, GameProbe *probe, const Client *client) {
    refresh_game(probe, client->exe);
    fprintf(f, ",%ls", client->key);
    if (!probe->handle) {
        fputs(",,,,,,", f);
        return;
    }
    fprintf(f, ",%lu,", probe->pid);
    FILETIME birth, exitTime, kernel, user, now;
    GetSystemTimeAsFileTime(&now);
    if (GetProcessTimes(probe->handle, &birth, &exitTime, &kernel, &user) && file_ticks(now) >= file_ticks(birth))
        fprintf(f, "%llu", (file_ticks(now) - file_ticks(birth)) / 10000000);
    PROCESS_MEMORY_COUNTERS_EX mem = {sizeof(mem)};
    if (GetProcessMemoryInfo(probe->handle, (PROCESS_MEMORY_COUNTERS *)&mem, sizeof(mem)))
        fprintf(f, ",%.2f,%.2f", mem.WorkingSetSize / 1048576.0, mem.PrivateUsage / 1048576.0);
    else
        fputs(",,", f);
    IO_COUNTERS io;
    ULONGLONG tick = GetTickCount64();
    if (!GetProcessIoCounters(probe->handle, &io)) {
        probe->lastTick = 0;
        fputs(",,", f);
        return;
    }
    if (probe->lastTick && tick > probe->lastTick && io.ReadTransferCount >= probe->lastIo.ReadTransferCount &&
        io.ReadOperationCount >= probe->lastIo.ReadOperationCount) {
        double seconds = (tick - probe->lastTick) / 1000.0;
        fprintf(f, ",%.3f,%.2f", (io.ReadTransferCount - probe->lastIo.ReadTransferCount) / 1048576.0 / seconds,
                (io.ReadOperationCount - probe->lastIo.ReadOperationCount) / seconds);
    } else {
        fputs(",,", f);
    }
    probe->lastTick = tick;
    probe->lastIo = io;
}

static double counter_value(PDH_HCOUNTER counter) {
    PDH_FMT_COUNTERVALUE value;
    if (!counter || PdhGetFormattedCounterValue(counter, PDH_FMT_DOUBLE, NULL, &value) != ERROR_SUCCESS ||
        (value.CStatus != PDH_CSTATUS_VALID_DATA && value.CStatus != PDH_CSTATUS_NEW_DATA))
        return -1;
    return value.doubleValue;
}

BOOL monitor_action(const Job *j) {
    SYSTEMTIME now;
    GetLocalTime(&now);
    Path name, path;
    StringCchPrintfW(name, CAP, L"%s-%04u%02u%02u-%02u%02u%02u-%03u-%lu.csv",
                     j->action == MONITOR ? L"cache-writes" : L"performance", now.wYear, now.wMonth, now.wDay,
                     now.wHour, now.wMinute, now.wSecond, now.wMilliseconds, GetCurrentProcessId());
    if (!pathjoin(path, j->csvFolder[0] ? j->csvFolder : appdir, name))
        return FALSE;
    FILE *f = _wfopen(path, L"wx");
    if (!f)
        return failure(path, ERROR_WRITE_FAULT);
    say(L"%s", path);
    if (j->action == MONITOR) {
        BOOL ok = record_cache(j, f);
        return !fclose(f) && ok;
    }

    fputs("Time,CPU_Pct,RAMFree_MB,RAMCommit_Pct,GPUbusiest_Pct,Client,GamePID,GameAge_s,"
          "GameWorkingSet_MiB,GamePrivateCommit_MiB,GameRead_MiBps,GameReadOps_per_s,"
          "InstallDrive,DriveReads_per_s,DriveAvgRead_ms\n", f);
    GameProbe probe = {0};
    PDH_HQUERY q = NULL;
    PDH_HCOUNTER cpu = NULL, gpu = NULL, reads = NULL, latency = NULL;
    Path volume;
    wchar_t drive[3] = L"";
    if (j->client.exe[0] && GetVolumePathNameW(j->client.exe, volume, CAP) &&
        wcslen(volume) == 3 && volume[1] == L':' && volume[2] == L'\\')
        StringCchCopyNW(drive, COUNT(drive), volume, 2);
    if (PdhOpenQueryW(NULL, 0, &q) == ERROR_SUCCESS) {
        PdhAddEnglishCounterW(q, L"\\Processor(_Total)\\% Processor Time", 0, &cpu);
        PdhAddEnglishCounterW(q, L"\\GPU Engine(*)\\Utilization Percentage", 0, &gpu);
        if (*drive) {
            wchar_t counter[96];
            StringCchPrintfW(counter, COUNT(counter), L"\\LogicalDisk(%s)\\Disk Reads/sec", drive);
            PdhAddEnglishCounterW(q, counter, 0, &reads);
            StringCchPrintfW(counter, COUNT(counter), L"\\LogicalDisk(%s)\\Avg. Disk sec/Read", drive);
            PdhAddEnglishCounterW(q, counter, 0, &latency);
        }
        PdhCollectQueryData(q);
    }
    say(L"%s", tr(L"performanceHint"));
    DWORD interval = (DWORD)max(1, j->interval ? j->interval : 3) * 1000;
    ULONGLONG end = GetTickCount64() + 60000ull * j->minutes;
    DWORD delay = 1000;
    BOOL ok = TRUE;
    DWORD wait;
    while ((wait = WaitForSingleObject(cancelMonitor, delay)) == WAIT_TIMEOUT) {
        GetLocalTime(&now);
        MEMORYSTATUSEX mem = {sizeof(mem)};
        PERFORMANCE_INFORMATION perf = {sizeof(perf)};
        if (!GlobalMemoryStatusEx(&mem) || !GetPerformanceInfo(&perf, sizeof(perf)) || !perf.CommitLimit) {
            ok = FALSE;
            break;
        }
        BOOL sampled = q && PdhCollectQueryData(q) == ERROR_SUCCESS;
        double usage = sampled ? counter_value(cpu) : -1;
        double peak = sampled ? peak_gpu(gpu) : -1;
        fprintf(f, "%04u-%02u-%02u %02u:%02u:%02u,", now.wYear, now.wMonth, now.wDay, now.wHour, now.wMinute,
                now.wSecond);
        if (usage >= 0)
            fprintf(f, "%.2f", usage);
        fprintf(f, ",%llu,%.2f,", mem.ullAvailPhys >> 20, 100.0 * perf.CommitTotal / perf.CommitLimit);
        if (peak >= 0)
            fprintf(f, "%.2f", peak);
        write_game_sample(f, &probe, &j->client);
        fprintf(f, ",%ls,", drive);
        double rate = sampled ? counter_value(reads) : -1;
        if (rate >= 0)
            fprintf(f, "%.2f", rate);
        fputc(',', f);
        double seconds = sampled ? counter_value(latency) : -1;
        if (rate > 0 && seconds >= 0)
            fprintf(f, "%.3f", seconds * 1000);
        fputc('\n', f);
        if (ferror(f) || fflush(f)) {
            ok = failure(path, ERROR_WRITE_FAULT);
            break;
        }
        say(L"%s   %.1f GiB", tr(L"ram"), mem.ullAvailPhys / 1073741824.0);
        ULONGLONG tick = GetTickCount64();
        if (tick >= end)
            break;
        delay = (DWORD)min((ULONGLONG)interval, end - tick);
    }
    if (wait == WAIT_FAILED)
        ok = failure(path, GetLastError());
    if (probe.handle)
        CloseHandle(probe.handle);
    if (q)
        PdhCloseQuery(q);
    return !fclose(f) && ok;
}
/* Run the updater embedded in this executable. Keep its file locked against writes
   until PowerShell exits, including while a user is selecting a download. */
/* The caller owns this freshly created staging tree. Never descend into links. */
static BOOL remove_update_stage(const wchar_t *path) {
    DWORD attrs = GetFileAttributesW(path);
    if (attrs == INVALID_FILE_ATTRIBUTES)
        return GetLastError() == ERROR_FILE_NOT_FOUND || GetLastError() == ERROR_PATH_NOT_FOUND;
    if (!(attrs & FILE_ATTRIBUTE_DIRECTORY))
        return DeleteFileW(path);
    if (!(attrs & FILE_ATTRIBUTE_REPARSE_POINT)) {
        Path pattern;
        WIN32_FIND_DATAW item;
        if (!pathjoin(pattern, path, L"*")) return FALSE;
        HANDLE search = FindFirstFileW(pattern, &item);
        if (search == INVALID_HANDLE_VALUE) {
            if (GetLastError() != ERROR_FILE_NOT_FOUND) return FALSE;
        } else {
            BOOL ok = TRUE;
            do {
                if (!wcscmp(item.cFileName, L".") || !wcscmp(item.cFileName, L"..")) continue;
                Path child;
                if (!pathjoin(child, path, item.cFileName) || !remove_update_stage(child)) ok = FALSE;
            } while (FindNextFileW(search, &item));
            if (GetLastError() != ERROR_NO_MORE_FILES) ok = FALSE;
            FindClose(search);
            if (!ok) return FALSE;
        }
    }
    return RemoveDirectoryW(path);
}
static BOOL mirror_update(MirrorRequest *job, DWORD *result) {
    Path stage = {0};
    BOOL ownsStage = FALSE;
    wchar_t temp[MAX_PATH], folder[MAX_PATH], fileName[MAX_PATH], shell[MAX_PATH], guidText[40], cmd[4096], offer[MAX_PATH];
    GUID id;
    HRSRC resource = FindResourceW(NULL, MAKEINTRESOURCEW(104), RT_RCDATA);
    DWORD length = resource ? SizeofResource(NULL, resource) : 0;
    const void *bytes = resource ? LockResource(LoadResource(NULL, resource)) : NULL;
    DWORD n = GetTempPathW(COUNT(temp), temp);
    if (!bytes || !length || !n || n >= COUNT(temp) || FAILED(CoCreateGuid(&id)) ||
        !StringFromGUID2(&id, guidText, COUNT(guidText)) ||
        FAILED(StringCchPrintfW(folder, COUNT(folder), L"%sAzurUpdate-%s", temp, guidText)) ||
        FAILED(StringCchPrintfW(fileName, COUNT(fileName), L"%s\\Update.ps1", folder)) ||
        FAILED(StringCchPrintfW(offer, COUNT(offer), L"%s\\offer.txt", folder)) ||
        !GetSystemDirectoryW(shell, COUNT(shell)) ||
        FAILED(StringCchCatW(shell, COUNT(shell), L"\\WindowsPowerShell\\v1.0\\powershell.exe")) ||
        FAILED(StringCchPrintfW(cmd, COUNT(cmd), L"\"%s\" -NoProfile -ExecutionPolicy RemoteSigned -NonInteractive -STA -File \"%s\" -Current %s -Package %s -Manual %d -InstallRoot \"%s\\.\"",
            shell, fileName, OPT_VER, DEFAULT_LANGUAGE == 0 ? L"en" : L"cn", job->manual, appdir)) ||
        (job->destination[0] && (FAILED(StringCchPrintfW(stage, CAP, L"%s\\.azur-update-%s",
            job->destination, guidText)) || FAILED(StringCchPrintfW(cmd + wcslen(cmd), COUNT(cmd) - wcslen(cmd),
            L" -TargetVersion %s -Destination \"%s\\.\" -Scratch \"%s\"", job->version, job->destination, stage)))) ||
        !CreateDirectoryW(folder, NULL))
        return FALSE;
    HANDLE f = CreateFileW(fileName, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
    BOOL ok = FALSE;
    DWORD written;
    if (f != INVALID_HANDLE_VALUE) {
        ok = WriteFile(f, bytes, length, &written, NULL) && written == length;
        CloseHandle(f);
    }
    if (ok) {
        f = CreateFileW(fileName, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
        STARTUPINFOW si = {sizeof(si)};
        PROCESS_INFORMATION pi = {0};
        /* Compare the locked file with the resource after reopening it for the child. */
        LARGE_INTEGER size;
        DWORD read = 0;
        void *copy = malloc(length);
        ok = f != INVALID_HANDLE_VALUE && copy && GetFileSizeEx(f, &size) && size.QuadPart == length &&
             ReadFile(f, copy, length, &read, NULL) && read == length && !memcmp(copy, bytes, length);
        free(copy);
        if (ok && *stage)
            ok = ownsStage = CreateDirectoryW(stage, NULL);
        if (ok)
            ok = CreateProcessW(shell, cmd, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi);
        if (ok) {
            /* 更新脚本卡死时终止它，而不是让更新流程永久等待。 */
            HANDLE waits[] = {pi.hProcess, job->cancelCheck};
            DWORD wait = WaitForMultipleObjects(2, waits, FALSE, job->destination[0] ? WAIT_UPDATE_MS : 30000);
            if (wait != WAIT_OBJECT_0) {
                TerminateProcess(pi.hProcess, wait == WAIT_OBJECT_0 + 1 ? ERROR_CANCELLED : ERROR_TIMEOUT);
                if (WaitForSingleObject(pi.hProcess, 5000) != WAIT_OBJECT_0 && ownsStage) {
                    failure(stage, ERROR_BUSY);
                    ownsStage = FALSE;  /* A still-running helper can own open files here. */
                }
            }
            ok = wait == WAIT_OBJECT_0 &&
                 GetExitCodeProcess(pi.hProcess, result) &&
                 (*result == 0 || (*result >= 3 && *result <= 14));
            if (wait != WAIT_OBJECT_0 && job->destination[0] && ownsStage) {
                // The stage is disposable. The durable undo log lives beside the installed EXE.
                wchar_t recover[4096];
                PROCESS_INFORMATION recovery = {0};
                if (SUCCEEDED(StringCchPrintfW(recover, COUNT(recover),
                        L"\"%s\" -NoProfile -ExecutionPolicy RemoteSigned -NonInteractive -File \"%s\" -RecoverOnly -InstallRoot \"%s\\.\"",
                        shell, fileName, appdir)) && CreateProcessW(shell, recover, NULL, NULL, FALSE, CREATE_NO_WINDOW, NULL, NULL, &si, &recovery)) {
                    DWORD recovered = 1;
                    if (WaitForSingleObject(recovery.hProcess, 60000) == WAIT_OBJECT_0)
                        GetExitCodeProcess(recovery.hProcess, &recovered);
                    if (recovered) { *result = 9; ok = TRUE; }
                    CloseHandle(recovery.hThread);
                    CloseHandle(recovery.hProcess);
                }
            }
            if (!ok && (wait == WAIT_TIMEOUT || wait == WAIT_OBJECT_0 + 1)) {
                *result = wait == WAIT_TIMEOUT ? 6 : ERROR_CANCELLED;
                ok = TRUE;
            }
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
        }
        if (f != INVALID_HANDLE_VALUE) CloseHandle(f);
    }
    if (ok && *result == 5) {
        wchar_t text[1800] = {0};
        HANDLE receipt = CreateFileW(offer, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
        DWORD used = 0;
        ok = receipt != INVALID_HANDLE_VALUE && ReadFile(receipt, text, sizeof(text) - sizeof(wchar_t), &used, NULL)
             && used && used % sizeof(wchar_t) == 0;
        if (receipt != INVALID_HANDLE_VALUE) CloseHandle(receipt);
        wchar_t *notes = wcschr(text, L'\n');
        if (ok && notes) {
            *notes++ = 0;
            ok = *text && wcsspn(text, L"0123456789v.alphbetrc-") == wcslen(text) &&
                 SUCCEEDED(StringCchCopyW(job->version, COUNT(job->version), text)) &&
                 SUCCEEDED(StringCchCopyW(job->notes, COUNT(job->notes), notes));
        } else ok = FALSE;
    }
    if (ownsStage && !remove_update_stage(stage))
        failure(stage, GetLastError());
    DeleteFileW(offer);
    DeleteFileW(fileName);
    RemoveDirectoryW(folder);
    return ok;
}

unsigned __stdcall update_worker(void *request) {
    MirrorRequest *job = request;
    DWORD result = 0;
    if (!mirror_update(job, &result)) {
        result = 2;
        if (job->manual)
            say(L"%s · MirrorChyan", tr(L"failed"));
    }
    InterlockedExchange(&job->completion, (LONG)result + 1);
    PostMessageW(mainwin, WM_VERSION, 0, 0);
    return 0;
}
