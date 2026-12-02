#include "optimizer.h"
#include <taskschd.h>
#include <wbemidl.h>
#include <sddl.h>
#define RELEASE(x)                                                                                             \
    do {                                                                                                       \
        if (x)                                                                                                 \
            (x)->lpVtbl->Release(x);                                                                           \
    } while (0)
static const wchar_t *tasknames[] = {L"AzurPromilia-CacheJunctionHeal", L"AzurPromilia-CN-CacheJunctionHeal",
                                     L"AzurPromilia-EN-CacheJunctionHeal"};
static BOOL task(const Job *j, const wchar_t *name, BSTR *removed, BSTR restoreXml) {
    ITaskService *service = NULL;
    ITaskFolder *folder = NULL;
    IRegisteredTask *item = NULL;
    VARIANT empty;
    VariantInit(&empty);
    BSTR slash = SysAllocString(L"\\"), id = SysAllocString(name);
    HRESULT hr = CoCreateInstance(&CLSID_TaskScheduler, NULL, CLSCTX_INPROC_SERVER, &IID_ITaskService,
                                  (void **)&service);
    if (SUCCEEDED(hr))
        hr = ITaskService_Connect(service, empty, empty, empty, empty);
    if (SUCCEEDED(hr))
        hr = ITaskService_GetFolder(service, slash, &folder);
    if (SUCCEEDED(hr) && restoreXml) {
        hr = ITaskFolder_RegisterTask(folder, id, restoreXml, TASK_CREATE, empty, empty,
                                      TASK_LOGON_INTERACTIVE_TOKEN, empty, &item);
    } else if (SUCCEEDED(hr) && j->action == INSTALL) {
        ITaskDefinition *def = NULL;
        ITriggerCollection *tc = NULL;
        ITrigger *t = NULL;
        ILogonTrigger *lt = NULL;
        IActionCollection *ac = NULL;
        IAction *a = NULL;
        IExecAction *exec = NULL;
        ITaskSettings *settings = NULL;
        wchar_t account[512];
        DWORD n = COUNT(account);
        GetUserNameW(account, &n);
        HANDLE token = NULL;
        BYTE data[512];
        DWORD size = 0;
        LPWSTR sid = NULL;
        if (OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
            if (GetTokenInformation(token, TokenUser, data, sizeof(data), &size))
                ConvertSidToStringSidW(((TOKEN_USER *)data)->User.Sid, &sid);
            CloseHandle(token);
        }
        BSTR user = SysAllocString(sid ? sid : account), delay = SysAllocString(L"PT20S"),
             exe = SysAllocString(self);
        wchar_t arg[1400];
        StringCchPrintfW(arg, COUNT(arg), L"--heal %s \"%s\"", j->all ? L"all" : L"local", j->dest);
        BSTR args = SysAllocString(arg);
        hr = ITaskService_NewTask(service, 0, &def);
        if (SUCCEEDED(hr))
            hr = ITaskDefinition_get_Triggers(def, &tc);
        if (SUCCEEDED(hr))
            hr = ITriggerCollection_Create(tc, TASK_TRIGGER_LOGON, &t);
        if (SUCCEEDED(hr))
            hr = ITrigger_QueryInterface(t, &IID_ILogonTrigger, (void **)&lt);
        if (SUCCEEDED(hr))
            hr = ILogonTrigger_put_UserId(lt, user);
        if (SUCCEEDED(hr))
            hr = ILogonTrigger_put_Delay(lt, delay);
        if (SUCCEEDED(hr))
            hr = ITaskDefinition_get_Actions(def, &ac);
        if (SUCCEEDED(hr))
            hr = IActionCollection_Create(ac, TASK_ACTION_EXEC, &a);
        if (SUCCEEDED(hr))
            hr = IAction_QueryInterface(a, &IID_IExecAction, (void **)&exec);
        if (SUCCEEDED(hr))
            hr = IExecAction_put_Path(exec, exe);
        if (SUCCEEDED(hr))
            hr = IExecAction_put_Arguments(exec, args);
        if (SUCCEEDED(hr))
            hr = ITaskDefinition_get_Settings(def, &settings);
        if (SUCCEEDED(hr))
            hr = ITaskSettings_put_DisallowStartIfOnBatteries(settings, VARIANT_FALSE);
        if (SUCCEEDED(hr))
            hr = ITaskSettings_put_StopIfGoingOnBatteries(settings, VARIANT_FALSE);
        VARIANT principal;
        VariantInit(&principal);
        V_VT(&principal) = VT_BSTR;
        V_BSTR(&principal) = user;
        if (SUCCEEDED(hr))
            hr = ITaskFolder_RegisterTaskDefinition(folder, id, def, TASK_CREATE_OR_UPDATE, principal, empty,
                                                    TASK_LOGON_INTERACTIVE_TOKEN, empty, &item);
        RELEASE(settings);
        RELEASE(exec);
        RELEASE(a);
        RELEASE(ac);
        RELEASE(lt);
        RELEASE(t);
        RELEASE(tc);
        RELEASE(def);
        SysFreeString(args);
        SysFreeString(exe);
        SysFreeString(user);
        SysFreeString(delay);
        LocalFree(sid);
    } else if (SUCCEEDED(hr)) {
        hr = ITaskFolder_GetTask(folder, id, &item);
        if (hr == HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND)) {
            say(L"%s   —", name);
            hr = S_OK;
        } else if (SUCCEEDED(hr) && j->action == STATUS) {
            TASK_STATE state;
            LONG result;
            hr = IRegisteredTask_get_State(item, &state);
            if (SUCCEEDED(hr))
                hr = IRegisteredTask_get_LastTaskResult(item, &result);
            if (SUCCEEDED(hr))
                say(L"%s   ·   state %d   ·   0x%08X", name, state, result);
        } else if (SUCCEEDED(hr)) {
            TASK_STATE state;
            hr = IRegisteredTask_get_State(item, &state);
            if (SUCCEEDED(hr) && state == TASK_STATE_RUNNING)
                hr = HRESULT_FROM_WIN32(ERROR_BUSY);
            BSTR snapshot = NULL;
            if (SUCCEEDED(hr) && removed)
                hr = IRegisteredTask_get_Xml(item, &snapshot);
            if (SUCCEEDED(hr))
                hr = ITaskFolder_DeleteTask(folder, id, 0);
            if (SUCCEEDED(hr) && removed)
                *removed = snapshot;
            else
                SysFreeString(snapshot);
        }
    }
    RELEASE(item);
    RELEASE(folder);
    RELEASE(service);
    SysFreeString(slash);
    SysFreeString(id);
    return SUCCEEDED(hr) || failure(name, hr);
}
BOOL schedule_action(const Job *j) { return task(j, tasknames[MAINLAND ? 1 : 2], NULL, NULL); }
static BOOL remove_tasks_then(const Job *after) {
    Job j = {0};
    j.action = UNINSTALL;
    BSTR xml[COUNT(tasknames)] = {0};
    BOOL ok = TRUE;
    for (int i = 0; i < COUNT(tasknames) && ok; i++)
        ok = task(&j, tasknames[i], &xml[i], NULL);
    if (ok && after)
        ok = system_action(after);
    DWORD e = GetLastError();
    for (int i = COUNT(tasknames) - 1; i >= 0; i--) {
        if (xml[i] && !ok && !task(&j, tasknames[i], NULL, xml[i]))
            say(L"%s", tr(L"recoverFail"));
        SysFreeString(xml[i]);
    }
    SetLastError(e);
    return ok;
}
BOOL reset_tasks(void) { return remove_tasks_then(NULL); }
static void add_path(Path *dirs, LONG *n, const wchar_t *path) {
    if (*n >= 155 || !directory(path) || PathIsRootW(path) || PathIsUNCW(path))
        return;
    for (LONG i = 0; i < *n; i++)
        if (!_wcsicmp(path, dirs[i]))
            return;
    StringCchCopyW(dirs[(*n)++], CAP, path);
}
BOOL setup_defender(BOOL remove, BOOL all) {
    Clients *v = calloc(1, sizeof(*v));
    Path *dirs = calloc(160, sizeof(Path));
    if (!v || !dirs) {
        free(v);
        free(dirs);
        return FALSE;
    }
    discover(v, all);
    LONG n = 0;
    for (int i = 0; i < v->count; i++) {
        Path p;
        StringCchCopyW(p, CAP, v->items[i].exe);
        PathRemoveFileSpecW(p);
        add_path(dirs, &n, p);
        if (v->items[i].launcher[0]) {
            StringCchCopyW(p, CAP, v->items[i].launcher);
            PathRemoveFileSpecW(p);
            add_path(dirs, &n, p);
        }
    }
    Path temp;
    GetTempPathW(CAP, temp);
    const wchar_t *cache[] = {L"manjuu\\AzurPromilia\\ShaderProgramCodeCache",
                              L"manju\\AzurPromilia\\ShaderProgramCodeCache",
                              L"YostarJP\\AzurPromiliaJP\\ShaderProgramCodeCache"};
    for (int i = 0; i < (MAINLAND && !all ? 2 : 3); i++) {
        Path p;
        pathjoin(p, temp, cache[i]);
        add_path(dirs, &n, p);
    }
    free(v);
    if (!n) {
        free(dirs);
        return failure(L"Defender", ERROR_PATH_NOT_FOUND);
    }
    IWbemLocator *loc = NULL;
    IWbemServices *svc = NULL;
    IWbemClassObject *cls = NULL, *sig = NULL, *in = NULL, *out = NULL;
    BSTR ns = SysAllocString(L"ROOT\\Microsoft\\Windows\\Defender"),
         className = SysAllocString(L"MSFT_MpPreference"), method = SysAllocString(remove ? L"Remove" : L"Add");
    HRESULT hr =
        CoCreateInstance(&CLSID_WbemLocator, NULL, CLSCTX_INPROC_SERVER, &IID_IWbemLocator, (void **)&loc);
    if (SUCCEEDED(hr))
        hr = IWbemLocator_ConnectServer(loc, ns, NULL, NULL, NULL, 0, NULL, NULL, &svc);
    if (SUCCEEDED(hr))
        hr = CoSetProxyBlanket((IUnknown *)svc, RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, NULL,
                               RPC_C_AUTHN_LEVEL_PKT_PRIVACY, RPC_C_IMP_LEVEL_IMPERSONATE, NULL, EOAC_NONE);
    if (SUCCEEDED(hr))
        hr = IWbemServices_GetObject(svc, className, 0, NULL, &cls, NULL);
    if (SUCCEEDED(hr))
        hr = IWbemClassObject_GetMethod(cls, method, 0, &sig, NULL);
    if (SUCCEEDED(hr))
        hr = IWbemClassObject_SpawnInstance(sig, 0, &in);
    VARIANT paths;
    VariantInit(&paths);
    V_VT(&paths) = VT_ARRAY | VT_BSTR;
    V_ARRAY(&paths) = SafeArrayCreateVector(VT_BSTR, 0, n);
    if (!V_ARRAY(&paths))
        hr = E_OUTOFMEMORY;
    for (LONG i = 0; i < n && SUCCEEDED(hr); i++) {
        BSTR p = SysAllocString(dirs[i]);
        hr = SafeArrayPutElement(V_ARRAY(&paths), &i, p);
        SysFreeString(p);
    }
    free(dirs);
    if (SUCCEEDED(hr))
        hr = IWbemClassObject_Put(in, L"ExclusionPath", 0, &paths, 0);
    if (SUCCEEDED(hr))
        hr = IWbemServices_ExecMethod(svc, className, method, 0, NULL, in, &out, NULL);
    VARIANT result;
    VariantInit(&result);
    if (SUCCEEDED(hr))
        hr = IWbemClassObject_Get(out, L"ReturnValue", 0, &result, NULL, NULL);
    if (SUCCEEDED(hr) && V_I4(&result))
        hr = HRESULT_FROM_WIN32(V_I4(&result));
    VariantClear(&result);
    VariantClear(&paths);
    RELEASE(out);
    RELEASE(in);
    RELEASE(sig);
    RELEASE(cls);
    RELEASE(svc);
    RELEASE(loc);
    SysFreeString(ns);
    SysFreeString(className);
    SysFreeString(method);
    return SUCCEEDED(hr) || failure(L"Windows Defender", hr);
}
BOOL execute_job(const Job *j) {
    switch (j->action) {
    case CLEAN:
    case PREVIEW:
    case MOVE:
    case HEAL:
    case RESTORE_CACHE:
        return cache_action(j);
    case REPORT:
    case RESTORE_PREVIEW: {
        Job readOnly = *j;
        readOnly.action = STATUS;
        describe_power();
        if (j->action == REPORT) {
            Clients *v = calloc(1, sizeof(*v));
            if (!v)
                return FALSE;
            discover(v, j->all);
            for (int i = 0; i < v->count; i++) {
                Client *c = &v->items[i];
                say(L"%s   %s   PID %lu", c->key, c->exe, process_id(c->exe));
                if (c->launcher[0])
                    say(L"↳  %s   PID %lu", c->launcher, process_id(c->launcher));
            }
            free(v);
        } else
            readOnly.all = TRUE;
        return schedule_action(&readOnly) && cache_action(&readOnly);
    }
    case STATUS:
        return schedule_action(j) && cache_action(j);
    case INSTALL:
    case CLEAN_PLAY:
    case RESTORE_ALL: {
        CacheChange *changes = NULL;
        Job cache = *j;
        if (j->action == CLEAN_PLAY && j->previewLaunch)
            cache.action = PREVIEW;
        BOOL ok = cache_apply(&cache, &changes);
        if (ok) {
            if (j->action == INSTALL)
                ok = schedule_action(j);
            else if (j->action == RESTORE_ALL)
                ok = remove_tasks_then(j);
            else
                ok = system_action(j);
        }
        return cache_finish(changes, ok);
    }
    case UNINSTALL:
        return schedule_action(j);
    case DIAGNOSTICS:
    case MONITOR:
        return monitor_action(j);
    default:
        return system_action(j);
    }
}
