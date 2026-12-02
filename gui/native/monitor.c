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
BOOL monitor_action(const Job *j) {
    SYSTEMTIME now;
    GetLocalTime(&now);
    Path name, path;
    StringCchPrintfW(name, CAP, L"%s-%04u%02u%02u-%02u%02u%02u-%03u.csv",
                     j->action == MONITOR ? L"cache-writes" : L"performance", now.wYear, now.wMonth, now.wDay,
                     now.wHour, now.wMinute, now.wSecond, now.wMilliseconds);
    if (!pathjoin(path, j->csvFolder[0] ? j->csvFolder : appdir, name))
        return FALSE;
    FILE *f = _wfopen(path, L"wx");
    if (!f)
        return failure(path, ERROR_WRITE_FAULT);
    say(L"%s", path);
    PDH_HQUERY q = NULL;
    PDH_HCOUNTER cpu = NULL, gpu = NULL;
    BOOL ok = TRUE;
    if (j->action == MONITOR) {
        ok = record_cache(j, f);
        return !fclose(f) && ok;
    } else {
        fprintf(f, "Time,CPU_Pct,RAMFree_MB,RAMCommit_Pct,GPUbusiest_Pct\n");
        if (!PdhOpenQueryW(NULL, 0, &q)) {
            PdhAddEnglishCounterW(q, L"\\Processor(_Total)\\% Processor Time", 0, &cpu);
            PdhAddEnglishCounterW(q, L"\\GPU Engine(*)\\Utilization Percentage", 0, &gpu);
            PdhCollectQueryData(q);
        }
    }
    ULONGLONG end = GetTickCount64() + 60000ull * j->minutes;
    do {
        if (!ok)
            break;
        if (j->action == DIAGNOSTICS && WaitForSingleObject(cancelMonitor, 1000) == WAIT_OBJECT_0)
            break;
        GetLocalTime(&now);
        fprintf(f, "%04u-%02u-%02u %02u:%02u:%02u,", now.wYear, now.wMonth, now.wDay, now.wHour, now.wMinute,
                now.wSecond);
        {
            PDH_FMT_COUNTERVALUE val = {0};
            double usage = -1, peak = -1;
            if (q && !PdhCollectQueryData(q)) {
                if (cpu && !PdhGetFormattedCounterValue(cpu, PDH_FMT_DOUBLE, NULL, &val) && val.CStatus <= 1)
                    usage = val.doubleValue;
                peak = peak_gpu(gpu);
            }
            MEMORYSTATUSEX mem = {sizeof(mem)};
            PERFORMANCE_INFORMATION perf = {sizeof(perf)};
            if (!GlobalMemoryStatusEx(&mem) || !GetPerformanceInfo(&perf, sizeof(perf)) || !perf.CommitLimit) {
                ok = FALSE;
                break;
            }
            if (usage >= 0)
                fprintf(f, "%.2f", usage);
            fprintf(f, ",%llu,%.2f,", mem.ullAvailPhys >> 20, 100.0 * perf.CommitTotal / perf.CommitLimit);
            if (peak >= 0)
                fprintf(f, "%.2f", peak);
            fprintf(f, "\n");
            say(L"%s   %.1f GiB", tr(L"ram"), mem.ullAvailPhys / 1073741824.0);
        }
        if (fflush(f)) {
            ok = FALSE;
            break;
        }
    } while (GetTickCount64() < end &&
             WaitForSingleObject(cancelMonitor, (max(1, j->interval ? j->interval : 3) - 1) * 1000) ==
                 WAIT_TIMEOUT);
    if (q)
        PdhCloseQuery(q);
    return !fclose(f) && ok;
}
unsigned __stdcall update_worker(void *manual) {
    HINTERNET ses = WinHttpOpen(L"AzurPromilia-Optimizer/" OPT_VER, WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, NULL,
                                NULL, 0),
              conn = NULL, req = NULL;
    char buf[24000] = {0};
    DWORD used = 0, count;
    int major = -1, minor = -1, patch = -1;
    if (ses) {
        WinHttpSetTimeouts(ses, 4000, 4000, 4000, 5000);
        conn = WinHttpConnect(ses, L"api.github.com", INTERNET_DEFAULT_HTTPS_PORT, 0);
    }
    if (conn)
        req = WinHttpOpenRequest(conn, L"GET",
                                 MAINLAND ? L"/repos/ExpGiftia/azur-promilia-optimizer-cn/releases/latest"
                                          : L"/repos/ExpGiftia/azur-promilia-optimizer/releases/latest",
                                 NULL, NULL, NULL, WINHTTP_FLAG_SECURE);
    if (req && WinHttpSendRequest(req, NULL, 0, NULL, 0, 0, 0) && WinHttpReceiveResponse(req, NULL)) {
        while (used < sizeof(buf) - 1 &&
               WinHttpReadData(req, buf + used, (DWORD)sizeof(buf) - 1 - used, &count) && count)
            used += count;
        char *p = strstr(buf, "\"tag_name\"");
        if (p && (p = strchr(p, ':')) && (p = strchr(p, '"')))
            sscanf_s(p + 1, "v%d.%d.%d", &major, &minor, &patch);
    }
    if (req)
        WinHttpCloseHandle(req);
    if (conn)
        WinHttpCloseHandle(conn);
    if (ses)
        WinHttpCloseHandle(ses);
    if (major >= 0 && minor >= 0 && patch >= 0) {
        BOOL newer = major > OPT_MAJOR ||
                     (major == OPT_MAJOR && (minor > OPT_MINOR || (minor == OPT_MINOR && patch >= OPT_PATCH)));
        if (manual || newer)
            say(L"%s   ·   v%d.%d.%d", tr(L"stable"), major, minor, patch);
        PostMessageW(mainwin, WM_VERSION, newer, 0);
    } else {
        if (manual)
            say(L"%s · GitHub", tr(L"failed"));
        PostMessageW(mainwin, WM_VERSION, 0, 0);
    }
    return 0;
}
