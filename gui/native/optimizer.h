#pragma once
#include "version.h"
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <strsafe.h>
#include <commctrl.h>
#include <stdio.h>
#include <wchar.h>
#include <stdint.h>
#include <stdbool.h>
#include <process.h>
#include <tlhelp32.h>

#ifndef MAINLAND
#define MAINLAND 0
#endif
#define CAP 1024
#define COUNT(a) (sizeof(a) / sizeof((a)[0]))
#define WM_LOG (WM_APP + 1)
#define WM_DONE (WM_APP + 2)
#define WM_VERSION (WM_APP + 3)
#define WM_CN_NOTICE (WM_APP + 4)
/* 外部程序一律有限等待：超时后结束进程并报错，绝不无限阻塞界面。 */
#define WAIT_SYSTEM_MS 120000
#define WAIT_ELEVATED_MS 300000
#define WAIT_LAUNCH_MS 600000
#define WAIT_UPDATE_MS 900000
/* 跳过优化后仍确认启动：最多观察 60 秒，游戏或启动器出现即成功。 */
#define LAUNCH_CONFIRM_MS 60000
typedef wchar_t Path[CAP];
typedef struct {
    wchar_t key[4];
    Path root, exe, launcher;
} Client;
typedef struct {
    Client items[48];
    int count;
} Clients;
typedef struct {
    ULONGLONG bytes, files;
} Stats;
typedef enum {
    SCAN,
    PREVIEW,
    CLEAN,
    PLAY,
    TUNE,
    OPTIMIZE,
    FOXO,
    MOVE,
    STATUS,
    INSTALL,
    HEAL,
    UNINSTALL,
    RESTORE_ALL,
    RESTORE_POWER,
    RESTORE_CACHE,
    SETUP,
    REMOVE_SETUP,
    DIAGNOSTICS,
    MONITOR,
    POWER_ONLY,
    REPORT,
    RESTORE_PREVIEW,
    RAM_CACHE
} Action;
typedef struct {
    Action action;
    int ramOp, ramMB;
    BOOL ramAuto;
    BOOL all, keep, wsl, compatibilityMode;
    int wait, minutes, interval;
    DWORD priority;
    BOOL waitExit, forceOnce;
    Path csvFolder;
    Client client;
    Path dest;
} Job;
extern Path appdir, self;
extern HWND mainwin;
extern HANDLE cancelMonitor;
extern int language;
const wchar_t *tr(const wchar_t *id);
void say(const wchar_t *format, ...);
BOOL failure(const wchar_t *where, DWORD error);
BOOL wait_process(HANDLE process, DWORD milliseconds, const wchar_t *name);
BOOL pathjoin(Path out, const wchar_t *dir, const wchar_t *name);
BOOL file(const wchar_t *path);
BOOL fill_rounded(HDC dc, RECT bounds, COLORREF color, int diameter);
void release_rounded(void);
BOOL directory(const wchar_t *path);
BOOL discover(Clients *list, BOOL all);
BOOL client_at(Client *c, const wchar_t *key, const wchar_t *folder);
void retain_selected_client(Clients *list, const Client *previous, BOOL all);
DWORD process_id(const wchar_t *exe);
BOOL game_busy(void);
BOOL snapshot_cache(BOOL all, Stats *stats);
BOOL cache_action(const Job *job);
typedef struct CacheChange CacheChange;
BOOL cache_apply(const Job *job, CacheChange **changes);
BOOL cache_finish(CacheChange *changes, BOOL success);
BOOL find_foxo_exe(Path exe);
BOOL remember_foxo_exe(const wchar_t *exe);
BOOL start_foxo_exe(const wchar_t *exe);
BOOL system_action(const Job *job);
BOOL monitor_action(const Job *job);
BOOL setup_defender(BOOL remove, BOOL all);
BOOL dvr(void);
BOOL run_system(const wchar_t *name, const wchar_t *args, DWORD *code);
BOOL execute_job(const Job *job);
BOOL schedule_action(const Job *job);
BOOL reset_tasks(void);
typedef struct {
    BOOL manual;
    volatile LONG completion;
    HANDLE cancelCheck;
    wchar_t version[64], notes[1700];
    Path destination;
} MirrorRequest;
unsigned __stdcall update_worker(void *request);
int worker_entry(int argc, wchar_t **argv);

BOOL record_cache(const Job *j, FILE *out);

size_t cache_folders(BOOL all, Path *paths, size_t cap);
void describe_power(void);

void journal_start(void);
void journal_append(const wchar_t *line);
void journal_job(const Job *j);
void journal_end(void);
void open_logs(void);
void export_log(BOOL errorReport);
BOOL show_error(const wchar_t *message, const wchar_t *pathLabel, const wchar_t *path,
                const wchar_t *folderPath, BOOL allowReport);

BOOL run_ram_cache(const Job *job);
