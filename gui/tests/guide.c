// Hidden dashboard, private test HKCU and fixture directory. No desktop automation.
#include "../native/window.c"
#define CHECK_GUIDE(x) do { if (!(x)) { fprintf(stderr,"FAIL guide line %d: %s (error %lu)\n", __LINE__, #x, GetLastError()); return __LINE__; } } while(0)
int wmain(void) {
    HINSTANCE h=GetModuleHandleW(NULL);
    GetModuleFileNameW(h,self,CAP);
    StringCchCopyW(appdir,CAP,self);
    PathRemoveFileSpecW(appdir);
    wchar_t sub[128]; DWORD disp; HKEY sandbox;
    StringCchPrintfW(sub,128,L"Software\\AP-GuideFixture-%lu",GetCurrentProcessId());
    CHECK_GUIDE(RegCreateKeyExW(HKEY_CURRENT_USER,sub,0,NULL,REG_OPTION_NON_VOLATILE,KEY_ALL_ACCESS,NULL,&sandbox,&disp)==ERROR_SUCCESS && disp==REG_CREATED_NEW_KEY);
    CHECK_GUIDE(RegOverridePredefKey(HKEY_CURRENT_USER,sandbox)==ERROR_SUCCESS);
    CoInitializeEx(NULL,COINIT_APARTMENTTHREADED);
    resource_text(h,101); resource_text(h,102);
    CHECK_GUIDE(ntexts<COUNT(texts));
    CHECK_GUIDE(selected < 0 && cn_only() && keep_selected_launcher());
    CHECK_GUIDE(primary_label() == tr(L"cnOptimizeOnly"));
    load_ui_fonts(h);
    LoadLibraryExW(L"Msftedit.dll",NULL,LOAD_LIBRARY_SEARCH_SYSTEM32);
    WNDCLASSW wc={0}; wc.hInstance=h;wc.lpfnWndProc=proc;wc.lpszClassName=L"AP.Guide.Test";
    CHECK_GUIDE(RegisterClassW(&wc));
    HWND win=CreateWindowW(wc.lpszClassName,L"",WS_OVERLAPPEDWINDOW|WS_CLIPCHILDREN,0,0,970,765,NULL,NULL,h,NULL);
    CHECK_GUIDE(win && guide && guideLocked && !guide_complete() && !busy && !updating);
    for(int i=0;i<COUNT(btn);i++){
        CHECK_GUIDE(!IsWindowEnabled(btn[i]));
        SendMessageW(win,WM_COMMAND,B_THEME+i,(LPARAM)btn[i]);
    }
    SendMessageW(win,WM_COMMAND,IDOK,0);
    SendMessageW(guide,WM_COMMAND,502,0);
    SendMessageW(guide,WM_CLOSE,0,0);
    command(B_SCAN); begin_action(SCAN);update(FALSE);
    CHECK_GUIDE(guideIndex==0 && guideLocked && !busy && !updating && !guide_complete());
    CHECK_GUIDE(guide_default()==guideBack);
    SendMessageW(guideNext,BM_CLICK,0,0);
    CHECK_GUIDE(guideWarning && !guideSteps && guide_default()==guideNext && guideLocked);
    SendMessageW(guideBack,BM_CLICK,0,0);
    CHECK_GUIDE(guideDeadline && !IsWindowEnabled(guideBack) && IsWindowEnabled(guideNext));
    SendMessageW(guideNext,BM_CLICK,0,0);
    CHECK_GUIDE(!guideWarning && !guideSteps && guide_default()==guideBack && !guideDeadline && !guideChecks && IsWindowEnabled(guideBack));
    SendMessageW(guideBack,BM_CLICK,0,0);
    CHECK_GUIDE(guideSteps == quickSteps && guideIndex==0 && !guide_complete());
    SendMessageW(guideBack,BM_CLICK,0,0);
    CHECK_GUIDE(guideIndex==0 && !guideSteps);
    int checks=0;
    for(int lang=0;lang<4;lang++){
        if (MAINLAND ? (lang!=0 && lang!=3) : lang==3) continue;
        language=lang;
        for(int scale=96;scale<=192;scale+=48) {
            dpi=scale; fonts();captions();
            for(int compact=0;compact<2;compact++) {
                SetWindowPos(win,NULL,0,0,px(compact?785:970),px(compact?605:765),SWP_NOZORDER|SWP_NOMOVE);
                layout();guide_layout();
                HDC dc=GetDC(guide);
                for (int route=0;route<=3;route++) {
                guideWarning=route==3;
                guideSteps=route==0 || guideWarning ? NULL : route==1 ? quickSteps : advancedSteps;
                guideCount=!guideSteps ? 0 : route==1 ? COUNT(quickSteps) : COUNT(advancedSteps);
                for(int i=0;i<max(1,guideCount);i++){
                    const GuideStep *step=guideSteps?&guideSteps[i]:guideWarning?&warning:&choice;
                    guideIndex=i;guide_layout();
                    RECT client,r,collision;
                    GetClientRect(win,&client);
                    CHECK_GUIDE(!IntersectRect(&collision,&guideCard,&guideFocus));
                    CHECK_GUIDE(guideCard.bottom<=client.bottom && guideCard.left>=0 && guideCard.right<=client.right);
                    CHECK_GUIDE(guideFocus.right<=client.right && guideFocus.bottom<=client.bottom);
                    CHECK_GUIDE(wcscmp(tr(step->heading),step->heading) && wcscmp(tr(step->body),step->body));
                    guide_draw(dc);
                    if(!guideSteps){
                        for(int k=0;k<2;k++) {
                            HWND hbtn=k?guideNext:guideBack;
                            wchar_t text[96];GetWindowTextW(hbtn,text,COUNT(text));
                            RECT rect;GetClientRect(hbtn,&rect);
                            CHECK_GUIDE(text_width_in_font(text,bold)<rect.right-px(10));
                            DRAWITEMSTRUCT item={0};item.hwndItem=hbtn;item.hDC=dc;item.rcItem=rect;
                            guide_button(&item);
                        }
                        CHECK_GUIDE(LOWORD(SendMessageW(guide,DM_GETDEFID,0,0))==(guideWarning?502:501));
                    }
                    r=guideBody;
                    SelectObject(dc,font);
                    DrawTextW(dc,tr(step->body),-1,&r,DT_CALCRECT|DT_WORDBREAK|DT_NOPREFIX);
                    if (r.bottom>guideBody.bottom) fprintf(stderr,"lang %d step %d dpi %d text %ld allowed %ld\n",lang,i,dpi,r.bottom-r.top,guideBody.bottom-guideBody.top);
                    CHECK_GUIDE(r.bottom<=guideBody.bottom);
                    ++checks;
                }
                }
                ReleaseDC(guide,dc);
            }
        }
    }
    guideWarning=FALSE; guideIndex=guideCount=0; guideSteps=NULL;guide_layout();
    for(int route=0;route<2;route++){
        guideStartup=FALSE; // No online updates or real client discovery in this test.
        if(route){
            SendMessageW(guideNext,BM_CLICK,0,0);
            CHECK_GUIDE(guideWarning && !guideSteps && guideLocked);
            for(int stage=1;stage<=2;stage++) {
                ULONGLONG start=GetTickCount64();
                SendMessageW(guideBack,BM_CLICK,0,0);
                ULONGLONG deadline=guideDeadline;
                CHECK_GUIDE(guideChecks==stage && deadline>=start+3000 && !IsWindowEnabled(guideBack));
                CHECK_GUIDE(guide_default()==guideNext && IsWindowEnabled(guideNext));
                for(int i=0;i<20;i++) SendMessageW(guide,WM_COMMAND,501,(LPARAM)guideBack);
                guide_layout();
                SendMessageW(guide,WM_TIMER,2,0);
                CHECK_GUIDE(guideDeadline==deadline && guideChecks==stage && !guideSteps && guideLocked);
                Sleep(3050);
                SendMessageW(guide,WM_TIMER,2,0);
                wchar_t actual[96];
                GetWindowTextW(guideBack,actual,COUNT(actual));
                CHECK_GUIDE(!wcscmp(actual,tr(stage==1?L"guideSure":L"guideReally")));
                CHECK_GUIDE(!guideDeadline && !guideSteps && IsWindowEnabled(guideBack) && guideLocked);
            }
            puts("PASS two 3000 ms confirmation gates, repeated commands, resize and reset");
        }
        SendMessageW(guideBack,BM_CLICK,0,0);
        CHECK_GUIDE(guideCount==(route ? 12 : 3));
        int count=guideCount;
        for(int i=0;i<count;i++){
            CHECK_GUIDE(guideIndex==i && guideLocked && !guide_complete());
            SendMessageW(win,WM_COMMAND,B_SCAN,0);
            CHECK_GUIDE(!busy && !updating);
            SendMessageW(guideNext,BM_CLICK,0,0);
        }
        CHECK_GUIDE(!IsWindowEnabled(btn[B_PRIV-B_THEME]));
        CHECK_GUIDE(!guide && !guideLocked && guide_complete() && IsWindowEnabled(btn[B_PREF-B_THEME]));
        CHECK_GUIDE(guide_open(FALSE) && guideLocked && !guideSteps);
        RegDeleteKeyValueW(HKEY_CURRENT_USER,launchSettingsKey,guideKey);
    }
    DestroyWindow(win); release_faces();unload_ui_fonts();
    RegOverridePredefKey(HKEY_CURRENT_USER,NULL);RegCloseKey(sandbox);RegDeleteTreeW(HKEY_CURRENT_USER,sub);
    CoUninitialize();
    printf("PASS tutorial %d layouts, command lock, back, finish, HKCU, replay\n",checks);
    return 0;
}
