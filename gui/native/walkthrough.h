// Included by window.c after the dashboard helpers. The frame tracks the real
// control rectangles, including compact mode, translations and DPI changes.
typedef struct { int control; const wchar_t *heading, *body; } GuideStep;
static const GuideStep advancedSteps[] = {
    {B_CLIENT, L"guideGame", L"guideGameText"},
    {B_CLIENT, L"guideFPS", L"guideFPSText"},
    {B_CLIENT, L"guideFSR", L"guideFSRText"},
    {B_CLIENT, L"client", L"guideClientText"},
    {B_PREVIEW, L"cPreview", L"guidePreviewText"},
    {B_CACHE, L"cacheManager", L"guideCacheText"},
    {B_RAM, L"ramDisk", L"guideRamText"},
    {B_SETUP, L"cSetup", L"guideSystemText"},
    {B_PLAY, L"guideLaunch", MAINLAND ? L"guideCNText" : L"guidePlayText"},
    {B_TRANSLATE, L"screenTranslate", L"guideFoxoText"},
    {B_DIAG, L"cRecord", L"guideRecordText"},
    {B_RESTORE, L"cRestore", L"guideRestoreText"}
};
static const GuideStep quickSteps[] = {
    {B_CLIENT, L"guideGame", L"guideQuickText"},
    {B_PLAY, L"guideLaunch", MAINLAND ? L"guideQuickCN" : L"guideQuickINT"},
    {B_PREF, L"guideSafety", L"guideSafeText"}
};
static const GuideStep choice = {B_CLIENT, L"guideChoose", L"guideChoiceText"};
static const GuideStep *guideSteps;
static int guideCount;
static const wchar_t guideKey[] = L"FirstRunGuideV1";
static HWND guide, guideBack, guideNext;
static RECT guideCard, guideFocus, guideBody;
static int guideIndex;
static BOOL guideStartup;
static const GuideStep warning = {B_CLIENT,L"guideConfirm",L"guideWarning"};
static BOOL guideWarning, guideMotion;
static UINT guidePhase;
static RECT guideBadge;
static BOOL guide_choice(void) { return !guideSteps && !guideWarning; }
static HWND guide_default(void) { return guide_choice() ? guideBack : guideNext; }
// A return to the chooser always discards both acknowledgements. Only the
// monotonic deadline releases each lock, even for synthetic commands.
static int guideChecks;
static ULONGLONG guideDeadline;
static void guide_reset_checks(void) {
    if (guide) KillTimer(guide,2);
    guideDeadline=0;
    guideChecks=0;
}
static void guide_left_caption(void) {
    wchar_t caption[96];
    const wchar_t *key = guideSteps ? L"guideBack" : !guideWarning ? L"guideQuick" :
        guideChecks==2 ? L"guideReally" : guideChecks==1 ? L"guideSure" : L"guideProceed";
    ULONGLONG now=GetTickCount64();
    if (guideDeadline && now < guideDeadline) {
        StringCchPrintfW(caption,COUNT(caption),L"%s  %us",tr(key),(UINT)((guideDeadline-now+999)/1000));
        EnableWindow(guideBack,FALSE);
    } else {
        if (guideDeadline) KillTimer(guide,2);
        guideDeadline=0;
        StringCchCopyW(caption,COUNT(caption),tr(key));
        EnableWindow(guideBack,TRUE);
    }
    wchar_t current[96];
    GetWindowTextW(guideBack,current,COUNT(current));
    if (wcscmp(current,caption)) {
        SetWindowTextW(guideBack,caption);
        InvalidateRect(guideBack,NULL,FALSE);
    }
}
static COLORREF guide_mix(COLORREF a,COLORREF b,int t) {
    return RGB((GetRValue(a)*(255-t)+GetRValue(b)*t)/255,
               (GetGValue(a)*(255-t)+GetGValue(b)*t)/255,
               (GetBValue(a)*(255-t)+GetBValue(b)*t)/255);
}
static void guide_badge(HDC dc) {
    int t = guideMotion ? guidePhase % 2400 : 1000;
    int alpha = t<400 ? t*255/400 : t<1550 ? 255 : max(0,(2200-t)*255/650);
    RECT r=guideBadge;
    SetDCBrushColor(dc,card);
    FillRect(dc,&r,GetStockObject(DC_BRUSH));
    OffsetRect(&r,0,px(5)-px(10)*t/2400);
    label(dc,r,tr(L"guideRecommended"),captionFont,guide_mix(card,dark?RGB(157,192,255):RGB(43,68,189),alpha),DT_CENTER);
}
static void guide_button(DRAWITEMSTRUCT *item) {
    RECT r=item->rcItem;
    int w=r.right,h=r.bottom;
    if(w<=0 || h<=0) return;
    HDC dc=CreateCompatibleDC(item->hDC);
    HBITMAP bitmap=CreateCompatibleBitmap(item->hDC,w,h);
    if(!dc || !bitmap) { if(dc)DeleteDC(dc); if(bitmap)DeleteObject(bitmap); return; }
    HGDIOBJ old=SelectObject(dc,bitmap);
    BOOL primary=item->hwndItem==guide_default();
    BOOL quick=primary && guide_choice();
    BOOL down=(item->itemState & ODS_SELECTED)!=0;
    fill(dc,r,card,0);
    if(quick) {
        static const COLORREF colors[]={RGB(252,68,123),RGB(255,143,43),RGB(255,211,38),
          RGB(15,198,130),RGB(0,176,246),RGB(122,87,253),RGB(238,64,215),RGB(252,68,123)};
        HRGN clip=CreateRoundRectRgn(0,0,w+1,h+1,px(16),px(16));
        SelectClipRgn(dc,clip);
        for(int i=0;i<w;i++) {
            int pos=((i*1785/w)+guidePhase*1785/3600)%1785;
            SetDCBrushColor(dc,guide_mix(colors[pos/255],colors[pos/255+1],pos%255));
            RECT strip={i,0,i+1,h};
            FillRect(dc,&strip,GetStockObject(DC_BRUSH));
        }
        SelectClipRgn(dc,NULL);
        DeleteObject(clip);
        InflateRect(&r,-px(3),-px(3));
    }
    COLORREF base=primary ? RGB(54,78,202) : (dark ? RGB(63,63,69) : RGB(234,235,239));
    fill(dc,r,down ? guide_mix(base,fg,40) : base,quick ? 10 : 14);
    wchar_t text[96];
    GetWindowTextW(item->hwndItem,text,COUNT(text));
    COLORREF ink=primary ? RGB(255,255,255) : fg;
    if (guideWarning && guideChecks && item->hwndItem==guideBack)
        ink=dark ? RGB(255,151,151) : RGB(177,24,36);
    label(dc,r,text,bold,ink,DT_CENTER);
    if ((item->itemState & (ODS_FOCUS|ODS_NOFOCUSRECT))==ODS_FOCUS) {
        InflateRect(&r,-px(4),-px(4)); DrawFocusRect(dc,&r);
    }
    BitBlt(item->hDC,0,0,w,h,dc,0,0,SRCCOPY);
    SelectObject(dc,old); DeleteObject(bitmap); DeleteDC(dc);
}
static BOOL guide_complete(void) {
    DWORD n = 0, bytes = sizeof(n);
    return RegGetValueW(HKEY_CURRENT_USER, launchSettingsKey, guideKey, RRF_RT_REG_DWORD,
                        NULL, &n, &bytes) == ERROR_SUCCESS && n == 1;
}
static void guide_layout(void) {
    if (!guide || !guideNext || IsIconic(mainwin)) return;
    RECT client;
    GetClientRect(mainwin, &client);
    int w = client.right, h = client.bottom;
    if (!w || !h) return;
    const GuideStep *step = guideSteps ? &guideSteps[guideIndex] : guideWarning ? &warning : &choice;
    GetWindowRect(btn[step->control - B_THEME], &guideFocus);
    MapWindowPoints(HWND_DESKTOP, mainwin, (POINT *)&guideFocus, 2);
    int cw = min(px(586), w - px(28)), ch = px(guide_choice() ? 239 : 211);
    int cx = max(px(14), min((guideFocus.left + guideFocus.right - cw)/2, w - cw - px(14)));
    int cy = guideFocus.bottom + px(15);
    if (cy + ch > h - px(8)) cy = guideFocus.top - px(15) - ch;
    cy = max(px(4), min(h-ch-px(4),cy));
    SetRect(&guideCard,cx,cy,cx+cw,cy+ch);
    SetRect(&guideBody,cx+px(22),cy+px(72),cx+cw-px(22),cy+px(152));
    SetWindowPos(guide, HWND_TOP, 0, 0, w, h, SWP_NOACTIVATE);
    // Only the outline and the instruction sheet are painted. All underlying
    // controls are disabled separately; the window region is not the lock.
    RECT fr = guideFocus;
    InflateRect(&fr, px(5), px(5));
    HRGN frame = CreateRectRgnIndirect(&fr), hole = CreateRectRgnIndirect(&guideFocus);
    HRGN sheet = CreateRoundRectRgn(cx,cy,cx+cw+1,cy+ch+1,px(18),px(18));
    CombineRgn(frame,frame,hole,RGN_DIFF);
    CombineRgn(frame,frame,sheet,RGN_OR);
    DeleteObject(hole);
    DeleteObject(sheet);
    if (!SetWindowRgn(guide,frame,TRUE)) DeleteObject(frame);
    HWND controls[] = {guideBack, guideNext};
    for (int i=0;i<2;i++) {
        SendMessageW(controls[i],WM_SETFONT,(WPARAM)bold,TRUE);
        MoveWindow(controls[i], cx+cw-px(i ? 154 : 298),cy+ch-px(50),px(134),px(34),TRUE);
    }
    guide_left_caption();
    SetWindowTextW(guideNext,tr(guideSteps ? (guideIndex+1==guideCount ? L"guideFinish" : L"guideNext")
                                          : guideWarning ? L"guideReturn" : L"guideExpert"));
    SetRect(&guideBadge,cx+cw-px(298),cy+ch-px(82),cx+cw-px(164),cy+ch-px(51));
    BOOL animate=TRUE;
    SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION,0,&animate,0);
    guideMotion=guide_choice() && animate;
    KillTimer(guide,1);
    if (guideMotion && !SetTimer(guide,1,42,NULL)) guideMotion=FALSE;
    SetWindowTextW(guide,tr(step->body));
    RedrawWindow(mainwin,NULL,NULL,RDW_INVALIDATE|RDW_ALLCHILDREN);
}
static void guide_draw(HDC dc) {
    const GuideStep *step = guideSteps ? &guideSteps[guideIndex] : guideWarning ? &warning : &choice;
    RECT r;
    GetClientRect(guide,&r);
    SetDCBrushColor(dc,accent);
    FillRect(dc,&r,GetStockObject(DC_BRUSH));
    r = guideCard;
    InflateRect(&r,-px(2),-px(2));
    fill(dc,r,card,16);
    if (guide_choice()) guide_badge(dc);
    wchar_t progress[128];
    if (!guideSteps) StringCchCopyW(progress,COUNT(progress),tr(L"guideTitle"));
    else StringCchPrintfW(progress,COUNT(progress),L"%s    %d / %d",
        tr(guideSteps == quickSteps ? L"guideQuick" : L"guideExpert"),guideIndex+1,guideCount);
    r = guideBody;
    r.top=guideCard.top+px(10); r.bottom=r.top+px(22);
    label(dc,r,progress,bold,accent,0);
    r.top=r.bottom; r.bottom+=px(35);
    label(dc,r,tr(step->heading),num,fg,0);
    r=guideBody;
    SelectObject(dc,font);
    SetBkMode(dc,TRANSPARENT);
    SetTextColor(dc,fg);
    DrawTextW(dc,tr(step->body),-1,&r,DT_WORDBREAK|DT_NOPREFIX);
}
static void start_dashboard(void) {
    PostMessageW(mainwin,WM_COMMAND,B_SCAN,0);
    // Local LTSC uses manual update checks only.
}
static void guide_advance(void) {
    if (++guideIndex < guideCount) { guide_layout(); return; }
    --guideIndex;
    DWORD done = 1;
    LSTATUS e = RegSetKeyValueW(HKEY_CURRENT_USER,launchSettingsKey,guideKey,REG_DWORD,&done,sizeof(done));
    if (e != ERROR_SUCCESS || !guide_complete()) {
        MessageBoxW(mainwin,tr(L"saveLaunchSettingFailed"),tr(L"guideTitle"),MB_OK|MB_ICONERROR);
        return;
    }
    DestroyWindow(guide);
    guide = guideBack = guideNext = NULL;
    for (int i=0;i<COUNT(btn);i++) EnableWindow(btn[i], i!=B_PRIV-B_THEME);
    EnableWindow(logview, TRUE);
    refresh_buttons();
    guideLocked = FALSE;
    SetFocus(btn[B_CLIENT-B_THEME]);
    if (guideStartup) start_dashboard();
}
static LRESULT CALLBACK guide_proc(HWND wnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_CLOSE: return 0;
    case DM_GETDEFID: return MAKELONG(guide_choice() ? 501 : 502,DC_HASDEFID);
    case WM_TIMER:
        if (wp==2 && guideWarning && guideDeadline) { guide_left_caption(); return 0; }
        if (wp==1 && guideMotion && guide_choice() && !IsIconic(mainwin)) {
            guidePhase=(UINT)(GetTickCount64()%7200);
            InvalidateRect(guideBack,NULL,FALSE);
            InvalidateRect(guide,&guideBadge,FALSE);
        }
        return 0;
    case WM_DRAWITEM:
        if ((wp==501 || wp==502) && lp) { guide_button((DRAWITEMSTRUCT*)lp); return TRUE; }
        return FALSE;
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT p;
        HDC dc=BeginPaint(wnd,&p);
        if (guideNext) guide_draw(dc);
        EndPaint(wnd,&p);
        return 0;
    }
    case WM_COMMAND:
        if (wnd != guide || !guideLocked || HIWORD(wp) != BN_CLICKED) return 0;
        if (!guideBack || !guideNext) return 0;
        BOOL back = LOWORD(wp)==501 && (HWND)lp==guideBack;
        BOOL next = LOWORD(wp)==502 && (HWND)lp==guideNext;
        if (!next && !back) return 0;
        if (!guideSteps) {
            if (next) {
                guide_reset_checks();
                guideWarning = !guideWarning;
            } else if (guideWarning && guideDeadline) {
                // Discard clicks queued while disabled, including Enter/Space repeats.
                return 0;
            } else if (guideWarning && guideChecks < 2) {
                if (!SetTimer(guide,2,100,NULL)) return 0;
                ++guideChecks;
                guideDeadline=GetTickCount64()+3000;
                SetFocus(guideNext);
                guide_left_caption();
                return 0;
            } else {
                guide_reset_checks();
                guideSteps = guideWarning ? advancedSteps : quickSteps;
                guideCount = guideWarning ? COUNT(advancedSteps) : COUNT(quickSteps);
                guideWarning=FALSE;
            }
        } else if (back) {
            if (guideIndex) --guideIndex;
            else { guideSteps = NULL; guideCount = 0; }
        } else {
            guide_advance();
            return 0;
        }
        guide_layout();
        SetFocus(guide_default());
        return 0;
    }
    return DefWindowProcW(wnd,msg,wp,lp);
}
static BOOL guide_open(BOOL startup) {
    if (guide || busy || updating) return FALSE;
    WNDCLASSW c = {0};
    c.hInstance = GetModuleHandleW(NULL);
    c.lpfnWndProc = guide_proc;
    c.lpszClassName = L"ExpGiftia.Optimizer.FirstRun";
    c.hCursor = LoadCursorW(NULL,IDC_ARROW);
    if (!RegisterClassW(&c) && GetLastError()!=ERROR_CLASS_ALREADY_EXISTS) return FALSE;
    guideIndex = guideCount = 0;
    guideSteps = NULL;
    guide_reset_checks();
    guideWarning=FALSE;
    guideStartup = startup;
    guide = CreateWindowExW(WS_EX_CONTROLPARENT,c.lpszClassName,L"",WS_CHILD|WS_CLIPCHILDREN,
                            0,0,0,0,mainwin,NULL,c.hInstance,NULL);
    if (!guide) return FALSE;
    guideBack=CreateWindowW(L"BUTTON",tr(L"guideBack"),WS_CHILD|WS_VISIBLE|WS_TABSTOP|BS_OWNERDRAW,0,0,0,0,
                            guide,(HMENU)(INT_PTR)501,c.hInstance,NULL);
    guideNext=CreateWindowW(L"BUTTON",L"",WS_CHILD|WS_VISIBLE|WS_TABSTOP|BS_OWNERDRAW,0,0,0,0,
                            guide,(HMENU)(INT_PTR)502,c.hInstance,NULL);
    if (!guideBack || !guideNext) {
        DestroyWindow(guide);
        guide=guideBack=guideNext=NULL;
        return FALSE;
    }
    guideLocked = TRUE;
    for (int i=0;i<COUNT(btn);i++) EnableWindow(btn[i],FALSE);
    EnableWindow(logview,FALSE);
    guide_layout();
    ShowWindow(guide,SW_SHOW);
    SetFocus(guide_default());
    return TRUE;
}
