# Release-baseline experimental SWS drag-hover modifications. Run after Apply-SwsProgmanFix.ps1.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$sws = Join-Path $root 'libs/sws'
$originals = @{}
$normalized = @{}
foreach ($name in @('SimpleWindowSwitcher/sws_WindowSwitcher.c',
                     'SimpleWindowSwitcher/sws_WindowSwitcher.h',
                     'SimpleWindowSwitcher/sws_def.h')) {
    $file = Join-Path $sws $name
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "SWS file missing: $file" }
    $raw = [IO.File]::ReadAllText($file)
    $originals[$name] = $raw.Contains("`r`n")
    $normalized[$name] = $raw.Replace("`r`n", "`n")
}
function Replace-Single([string]$name, [string]$old, [string]$new) {
    # On Windows a checked-out .ps1 may use CRLF here-strings. The SWS source
    # has already been normalized to LF; normalize both anchors as well.
    $old = $old.Replace("`r`n", "`n")
    $new = $new.Replace("`r`n", "`n")
    $text = [string]$script:normalized[$name]
    if (-not $text.Contains($old) -or $text.IndexOf($old) -ne $text.LastIndexOf($old)) {
        $line = (Get-PSCallStack | Select-Object -First 1).ScriptLineNumber
        throw "Expected unique SWS source anchor missing or ambiguous in $name (patch invocation line: $line; anchor starts: $($old.Substring(0, [Math]::Min(64, $old.Length))))"
    }
    $script:normalized[$name] = $text.Replace($old, $new)
}
# SimpleWindowSwitcher/sws_def.h: patch 1
$old = @'
#define SWS_WINDOWSWITCHER_TIMER_CLOSEHWND_DELAY 300
'@
$new = @'
#define SWS_WINDOWSWITCHER_TIMER_CLOSEHWND_DELAY 300
#define SWS_WINDOWSWITCHER_TIMER_DRAGHOVER 18
#define SWS_WINDOWSWITCHER_TIMER_DRAGHOVER_DELAY 25
#define SWS_WINDOWSWITCHER_DRAG_WHEEL_MSG (WM_APP + 8)
#define SWS_WINDOWSWITCHER_MONITOR_MINIMIZED_MSG (WM_APP + 44)
'@
Replace-Single 'SimpleWindowSwitcher/sws_def.h' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.h: patch 2
$old = @'
    BOOL bIsMouseClicking;
'@
$new = @'
    BOOL bIsMouseClicking;
    BOOL bDragHoverMode;
    // Ignore cursor hover until it travels >=2 screen pixels after SWS opens.
    BOOL bDragCursorArmed;
    BOOL bDragOriginValid;
    POINT ptDragOrigin;
    BOOL bDragNavigationExplicit;
    // Keyboard/wheel selection is temporary: the next deliberate 2px cursor
    // movement restores pointer selection without restarting Alt+Tab.
    BOOL bDragNavigationOriginValid;
    POINT ptDragNavigationOrigin;
    HWND hDragPreviewWnd;
    INT iDragHoverIndex;
    HHOOK hDragWheelHook;
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.h' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 3
$old = @'
static void WINAPI _sws_WindowSwitcher_Calculate(
'@
$new = @'
// Keep the normal switcher overlay interactive while a dragged file is held.
// The user releases Alt before dropping the file into the target application.
static sws_WindowSwitcher* g_swsDragWheelOwner = NULL;

static LRESULT CALLBACK _sws_WindowSwitcher_DragWheelHook(int code, WPARAM wParam, LPARAM lParam)
{
    sws_WindowSwitcher* sws = g_swsDragWheelOwner;
    if (code == HC_ACTION && wParam == WM_MOUSEWHEEL && sws &&
        sws->bDragHoverMode && IsWindowVisible(sws->hWnd) &&
        sws->dwOriginalScrollWheelBehavior != SWS_SCROLLWHEELBEHAVIOR_DISABLED)
    {
        const MSLLHOOKSTRUCT* m = (const MSLLHOOKSTRUCT*)lParam;
        if (m && PostMessageW(sws->hWnd, SWS_WINDOWSWITCHER_DRAG_WHEEL_MSG,
                              (WPARAM)(SHORT)HIWORD(m->mouseData), 0))
            return 1; // prevent the underlying app from also scrolling
    }
    return CallNextHookEx(sws ? sws->hDragWheelHook : NULL, code, wParam, lParam);
}

static void _sws_WindowSwitcher_EndDragHover(sws_WindowSwitcher* sws)
{
    if (!sws) return;
    KillTimer(sws->hWnd, SWS_WINDOWSWITCHER_TIMER_DRAGHOVER);
    if (sws->hDragWheelHook)
    {
        g_swsDragWheelOwner = NULL;
        UnhookWindowsHookEx(sws->hDragWheelHook);
        sws->hDragWheelHook = NULL;
    }
    sws->bDragHoverMode = FALSE;
    sws->bDragCursorArmed = FALSE;
    sws->bDragOriginValid = FALSE;
    sws->bDragNavigationExplicit = FALSE;
    sws->bDragNavigationOriginValid = FALSE;
    sws->hDragPreviewWnd = NULL;
    sws->iDragHoverIndex = -1;
}

static void _sws_WindowSwitcher_StartDragHover(sws_WindowSwitcher* sws)
{
    if (!sws || !sws->bDragHoverMode) return;
    SetTimer(sws->hWnd, SWS_WINDOWSWITCHER_TIMER_DRAGHOVER,
             SWS_WINDOWSWITCHER_TIMER_DRAGHOVER_DELAY, NULL);
    if (!sws->hDragWheelHook && !g_swsDragWheelOwner)
    {
        HMODULE module = NULL;
        if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                               GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                               (LPCWSTR)_sws_WindowSwitcher_DragWheelHook, &module))
        {
            sws->hDragWheelHook = SetWindowsHookExW(WH_MOUSE_LL,
                _sws_WindowSwitcher_DragWheelHook, module, 0);
            if (sws->hDragWheelHook) g_swsDragWheelOwner = sws;
        }
    }
}

// A hovered thumbnail is the definitive selection at Alt release, even if
// its earlier no-activate Z-order preview was denied or still restoring.
// Check actual cursor position immediately; Win32 mouse messages can be
// intercepted by the drag source and the 25ms poll can lag behind release.
// Ignore both synthetic initial mouse-move messages and stationary-pointer
// hover previews. Arm permanently after 2 screen pixels of displacement.
static BOOL _sws_WindowSwitcher_ArmDragCursor(sws_WindowSwitcher* sws, POINT cursor)
{
    if (!sws->bDragHoverMode || sws->bDragCursorArmed)
        return TRUE;

    if (!sws->bDragOriginValid)
    {
        sws->ptDragOrigin = cursor;
        sws->bDragOriginValid = TRUE;
        return FALSE;
    }
    LONGLONG dx = (LONGLONG)cursor.x - sws->ptDragOrigin.x;
    LONGLONG dy = (LONGLONG)cursor.y - sws->ptDragOrigin.y;
    if (dx * dx + dy * dy < 4)
        return FALSE;
    sws->bDragCursorArmed = TRUE;
    return TRUE;
}

// A wheel, Tab or arrow press selects a thumbnail without letting a
// stationary pointer immediately overwrite that choice. Moving >=2 pixels
// AFTER that navigation event re-enables the normal drag-hover highlight.
static void _sws_WindowSwitcher_ResumeHoverOnMovement(sws_WindowSwitcher* sws, POINT cursor)
{
    if (!sws || !sws->bDragHoverMode || !sws->bDragNavigationExplicit)
        return;
    if (!sws->bDragNavigationOriginValid)
    {
        sws->ptDragNavigationOrigin = cursor;
        sws->bDragNavigationOriginValid = TRUE;
        return;
    }
    LONGLONG dx = (LONGLONG)cursor.x - sws->ptDragNavigationOrigin.x;
    LONGLONG dy = (LONGLONG)cursor.y - sws->ptDragNavigationOrigin.y;
    if (dx * dx + dy * dy >= 4)
    {
        sws->bDragNavigationExplicit = FALSE;
        sws->bDragNavigationOriginValid = FALSE;
        // Previous hover HWND is no longer authoritative after keyboard
        // navigation. The next poll recomputes the actual cursor selection.
        sws->hDragPreviewWnd = NULL;
        sws->iDragHoverIndex = -1;
    }
}

static INT _sws_WindowSwitcher_ResolveDragHoverIndex(sws_WindowSwitcher* sws)
{
    if (!sws) return -1;
    sws_WindowSwitcherLayoutWindow* list = sws->layout.pWindowList.pList;
    if (!list) return -1;
    POINT pt;
    if (!GetCursorPos(&pt) || !ScreenToClient(sws->hWnd, &pt))
        return -1;

    // Prefer the live image itself, then the surrounding thumbnail tile
    // (title and border), which is already what WM_MOUSEMOVE highlights.
    for (int pass = 0; pass < 2; ++pass)
    {
        for (unsigned int i = 0; i < sws->layout.pWindowList.cbSize; ++i)
        {
            RECT rc = pass == 0 ? list[i].rcThumbnail : list[i].rcWindow;
            if (PtInRect(&rc, pt) && IsWindow(list[i].hWnd))
                return (INT)i;
        }
    }
    return -1;
}

static void _sws_WindowSwitcher_CompleteDragHover(sws_WindowSwitcher* sws)
{
    if (!sws) return;
    sws_WindowSwitcherLayoutWindow* list = sws->layout.pWindowList.pList;
    if (!list || !sws->layout.pWindowList.cbSize)
    {
        ShowWindow(sws->hWnd, SW_HIDE);
        return;
    }

    // Mouse was never intentionally moved: preserve standard Alt+Tab
    // selection rather than silently selecting whatever tile spawned below
    // the stationary pointer. This also checks a last-moment 2px move.
    if (!sws->bDragCursorArmed)
    {
        POINT cursor;
        if (GetCursorPos(&cursor))
            _sws_WindowSwitcher_ArmDragCursor(sws, cursor);
        if (!sws->bDragCursorArmed)
        {
            _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(sws);
            return;
        }
    }

    INT index = _sws_WindowSwitcher_ResolveDragHoverIndex(sws);
    if (index < 0 && IsWindow(sws->hDragPreviewWnd))
    {
        // Preserve the most recent valid hover if Alt was released while
        // the pointer was passing through padding / empty grid space.
        for (unsigned int i = 0; i < sws->layout.pWindowList.cbSize; ++i)
        {
            if (list[i].hWnd == sws->hDragPreviewWnd)
            {
                index = (INT)i;
                break;
            }
        }
    }
    if (index >= 0)
    {
        // Do not queue an asynchronous SW_RESTORE here. When the chosen
        // window was maximized, that delayed request may run AFTER the
        // normal switch and change it back to its smaller restored size.
        // The established SWS switch routine handles activation on its own.
        sws->layout.iIndex = index;
    }

    // This path uses SwitchToThisWindow(..., TRUE) and then dismisses SWS.
    // It matches the selection path the user has confirmed always works.
    _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(sws);
}

// Use a common release decision for WM_KEYUP and timer fallback. The
// pointer may have moved since the last 25ms poll, so check again here.
static void _sws_WindowSwitcher_CommitDragSelection(sws_WindowSwitcher* sws)
{
    if (!sws) return;
    POINT cursor;
    if (sws->bDragNavigationExplicit && GetCursorPos(&cursor))
        _sws_WindowSwitcher_ResumeHoverOnMovement(sws, cursor);
    if (sws->bDragNavigationExplicit)
        _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(sws);
    else
        _sws_WindowSwitcher_CompleteDragHover(sws);
}

static void _sws_WindowSwitcher_PollDragHover(sws_WindowSwitcher* sws)
{
    if (!sws || !sws->bDragHoverMode || !IsWindowVisible(sws->hWnd)) return;

    // OLE drag sources can keep mouse/keyboard capture: use async key and
    // cursor state rather than relying on WM_MOUSEMOVE/WM_KEYUP.
    if (!(GetAsyncKeyState(VK_MENU) & 0x8000) && !sws->bWasControl)
    {
        _sws_WindowSwitcher_CommitDragSelection(sws);
        return;
    }
    // During an OLE drag WM_MOUSEMOVE may not reach SWS. Cursor polling
    // exclusively controls visual selection and never activates real windows.
    POINT cursor;
    if (!GetCursorPos(&cursor))
        return;
    _sws_WindowSwitcher_ResumeHoverOnMovement(sws, cursor);
    if (sws->bDragNavigationExplicit || !(GetAsyncKeyState(VK_LBUTTON) & 0x8000) ||
        !_sws_WindowSwitcher_ArmDragCursor(sws, cursor))
        return;

    sws_WindowSwitcherLayoutWindow* list = sws->layout.pWindowList.pList;
    if (!list) return;
    INT hit = _sws_WindowSwitcher_ResolveDragHoverIndex(sws);
    INT hover = -1;
    DWORD mask = 0;
    POINT local = cursor;
    if (hit >= 0 && ScreenToClient(sws->hWnd, &local))
    {
        HWND target = list[hit].hWnd;
        if (IsWindow(target) &&
            !(sws->layout.bIncludeWallpaper && target == sws->layout.hWndWallpaper) &&
            PtInRect(&list[hit].rcWindow, local))
        {
            hover = hit;
            mask = SWS_WINDOWFLAG_IS_ON_WINDOW;
            if (PtInRect(&list[hit].rcThumbnail, local))
                mask |= SWS_WINDOWFLAG_IS_ON_THUMBNAIL;
        }
    }

    if (sws->cwIndex != hover || sws->cwMask != mask ||
        (hover >= 0 && sws->layout.iIndex != hover))
    {
        sws->cwOldIndex = sws->cwIndex;
        sws->cwOldMask = sws->cwMask;
        sws->cwIndex = hover;
        sws->cwMask = mask;
        if (hover >= 0)
        {
            sws->layout.iIndex = hover;
            sws->iDragHoverIndex = hover;
            sws->hDragPreviewWnd = list[hover].hWnd;
        }
        else
            sws->iDragHoverIndex = -1;

        // Full redraw cleans up the previously selected tile's contour.
        if (sws->dwTheme == SWS_WINDOWSWITCHER_THEME_NONE)
            sws_WindowSwitcher_Paint(sws, SWS_WINDOWSWITCHER_PAINTFLAGS_REDRAWENTIRE);
        else
        {
            sws->dwPaintFlags |= SWS_WINDOWSWITCHER_PAINTFLAGS_REDRAWENTIRE;
            RedrawWindow(sws->hWnd, NULL, NULL, RDW_INVALIDATE | RDW_INTERNALPAINT);
        }
    }
}

static void WINAPI _sws_WindowSwitcher_Calculate(
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 4
$old = @'
static void WINAPI _sws_WindowSwitcher_Show(sws_WindowSwitcher* _this)
{
'@
$new = @'
static void WINAPI _sws_WindowSwitcher_Show(sws_WindowSwitcher* _this)
{
    // Freeze the snapshot once the drag overlay is up. Hover previews generate
    // foreground/shell events which otherwise rebuild and move the grid.
    if (_this->bDragHoverMode && IsWindowVisible(_this->hWnd))
        return;

    // Only an already-held mouse button enables drag-hover mode.
    if (!IsWindowVisible(_this->hWnd))
    {
        _this->bDragHoverMode = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
        _this->bDragCursorArmed = FALSE;
        _this->bDragOriginValid = FALSE;
        _this->bDragNavigationExplicit = FALSE;
        _this->bDragNavigationOriginValid = FALSE;
        _this->hDragPreviewWnd = NULL;
        _this->iDragHoverIndex = -1;
    }
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 6
$old = @'
    if (uMsg == WM_TIMER && wParam == SWS_WINDOWSWITCHER_TIMER_ASYNCKEYCHECK)
    {
        if (!_this->bWasControl && !(GetAsyncKeyState(VK_MENU) & 0x8000))
        {
            _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(_this);
            KillTimer(hWnd, SWS_WINDOWSWITCHER_TIMER_ASYNCKEYCHECK);
            return 0;
        }
    }
'@
$new = @'
    if (uMsg == WM_TIMER && wParam == SWS_WINDOWSWITCHER_TIMER_DRAGHOVER)
    {
        _sws_WindowSwitcher_PollDragHover(_this);
        return 0;
    }
    else if (uMsg == SWS_WINDOWSWITCHER_DRAG_WHEEL_MSG)
    {
        if (_this->bDragHoverMode && IsWindowVisible(hWnd))
            PostMessageW(hWnd, WM_MOUSEWHEEL, MAKEWPARAM(0, (WORD)(SHORT)wParam), 0);
        return 0;
    }
    else if (uMsg == WM_TIMER && wParam == SWS_WINDOWSWITCHER_TIMER_ASYNCKEYCHECK)
    {
        if (!_this->bWasControl && !(GetAsyncKeyState(VK_MENU) & 0x8000))
        {
            if (_this->bDragHoverMode)
                _sws_WindowSwitcher_CommitDragSelection(_this);
            else
                _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(_this);
            KillTimer(hWnd, SWS_WINDOWSWITCHER_TIMER_ASYNCKEYCHECK);
            return 0;
        }
    }
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 7
$old = @'
    else if (uMsg == WM_DESTROY)
    {
        PostQuitMessage(0);
'@
$new = @'
    else if (uMsg == WM_DESTROY)
    {
        _sws_WindowSwitcher_EndDragHover(_this);
        PostQuitMessage(0);
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 8
$old = @'
        if (wParam == FALSE)
        {
            //ResetEvent(_this->hFlashAnimationSignal);
'@
$new = @'
        if (wParam == FALSE)
        {
            _sws_WindowSwitcher_EndDragHover(_this);
            //ResetEvent(_this->hFlashAnimationSignal);
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 9
$old = @'
            //SetWindowPos(_this->hWnd, 0, _this->layout.iX, _this->layout.iY, _this->layout.iWidth, _this->layout.iHeight, SWP_NOZORDER);
            _this->dwOriginalScrollWheelBehavior = _this->dwScrollWheelBehavior;
'@
$new = @'
            //SetWindowPos(_this->hWnd, 0, _this->layout.iX, _this->layout.iY, _this->layout.iWidth, _this->layout.iHeight, SWP_NOZORDER);
            _this->dwOriginalScrollWheelBehavior = _this->dwScrollWheelBehavior;
            // Start the two-pixel dead zone when the overlay actually shows,
            // not earlier while the window list is being computed.
            if (_this->bDragHoverMode)
            {
                _this->bDragCursorArmed = FALSE;
                _this->bDragOriginValid = GetCursorPos(&_this->ptDragOrigin);
            }
            _sws_WindowSwitcher_StartDragHover(_this);
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 10
$old = @'
    else if ((uMsg == WM_KEYUP && wParam == VK_ESCAPE) || uMsg == WM_KILLFOCUS || (uMsg == WM_ACTIVATE && wParam == WA_INACTIVE))
    {
        _this->bWasControl = FALSE;
'@
$new = @'
    else if ((uMsg == WM_KEYUP && wParam == VK_ESCAPE) || uMsg == WM_KILLFOCUS || (uMsg == WM_ACTIVATE && wParam == WA_INACTIVE))
    {
        if (_this->bDragHoverMode && uMsg != WM_KEYUP) return 0;
        _this->bWasControl = FALSE;
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 11
$old = @'
        _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(_this);
        return 0;
    }
    else if (uMsg == WM_HOTKEY || uMsg == WM_KEYDOWN
'@
$new = @'
        if (_this->bDragHoverMode)
            _sws_WindowSwitcher_CommitDragSelection(_this);
        else
            _sws_WindowSwitcher_SwitchToSelectedItemAndDismiss(_this);
        return 0;
    }
    else if (uMsg == WM_HOTKEY || uMsg == WM_KEYDOWN
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 12
$old = @'
            else
            {
                int direction = SWS_WINDOWSWITCHERLAYOUT_COMPUTE_DIRECTION_INITIAL;
'@
$new = @'
            else
            {
                if (_this->bDragHoverMode &&
                    (uMsg == WM_MOUSEWHEEL ||
                     ((uMsg == WM_KEYDOWN || uMsg == WM_SYSKEYDOWN) &&
                      (wParam == VK_TAB || wParam == VK_LEFT ||
                       wParam == VK_RIGHT || wParam == VK_UP || wParam == VK_DOWN)) ||
                     (uMsg == WM_HOTKEY && (LOWORD(lParam) & MOD_ALT))))
                {
                    // A new wheel/keyboard selection wins until the mouse
                    // is deliberately moved at least 2px from this position.
                    _this->bDragNavigationExplicit = TRUE;
                    _this->bDragNavigationOriginValid = GetCursorPos(&_this->ptDragNavigationOrigin);
                }
                int direction = SWS_WINDOWSWITCHERLAYOUT_COMPUTE_DIRECTION_INITIAL;
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new
# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 13 (suppress automatic
# shell event-triggered re-enumeration during a drag preview).
$old = @'
            if (IsWindowVisible(_this->hWnd))
            {
                sws_window* pHWNDList = _this->pHWNDList.pList;
'@
$new = @'
            if (IsWindowVisible(_this->hWnd) && !_this->bDragHoverMode)
            {
                sws_window* pHWNDList = _this->pHWNDList.pList;
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 14
$old = @'
            if (IsWindowVisible(_this->hWnd) && (HWND)lParam != _this->hWnd && sws_WindowHelpers_IsAltTabWindow((HWND)lParam))
'@
$new = @'
            if (IsWindowVisible(_this->hWnd) && !_this->bDragHoverMode &&
                (HWND)lParam != _this->hWnd && sws_WindowHelpers_IsAltTabWindow((HWND)lParam))
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 15
$old = @'
                if (!pWindowList[_this->layout.iIndex].hThumbnail)
'@
$new = @'
                if (!pWindowList[_this->layout.iIndex].hThumbnail && !_this->bDragHoverMode)
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# SimpleWindowSwitcher/sws_WindowSwitcher.c: patch 16 — mouse hover must
# pass the same two-pixel threshold as the drag-hover timer.
$old = @'
    else if (uMsg == WM_MOUSEMOVE)
    {
        int x = GET_X_LPARAM(lParam);
'@
$new = @'
    else if (uMsg == WM_MOUSEMOVE)
    {
        // Drag-mode hit testing is timer-driven, not WM_MOUSEMOVE-driven.
        if (_this->bDragHoverMode)
            return 0;
        int x = GET_X_LPARAM(lParam);
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Simple Window Switcher Show Desktop selection patch 17
$old = @'
    HWND hWndLast;
'@
$new = @'
    HWND hWndLast;
    // Actual last foreground application (never the desktop or switcher).
    // Persist across Show Desktop so Alt+Tab never alternates MRU items.
    HWND hLastRealForeground;
    // Recent focus and actual minimizations, separately for each display.
    HMONITOR hDesktopFocusMonitors[16];
    HWND hLastFocusedByMonitor[16];
    HWND hLastMinimizedByMonitor[16];
    HWND hPreferredMinimizedByMonitor[16];
    DWORD dwLastMinimizeTickByMonitor[16];
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.h' $old $new

# Simple Window Switcher Show Desktop selection patch 18
$old = @'
static void WINAPI _sws_WindowSwitcher_Calculate(
'@
$new = @'
// Resolve only real Alt+Tab application windows; never cache Progman,
 // WorkerW, taskbar, tool windows or the switcher itself.
static HWND _sws_WindowSwitcher_GetRealForegroundCandidate(HWND hwnd)
{
    if (!IsWindow(hwnd))
        return NULL;
    HWND root = GetAncestor(hwnd, GA_ROOTOWNER);
    if (IsWindow(root) && sws_WindowHelpers_IsAltTabWindow(root))
        return root;
    if (sws_WindowHelpers_IsAltTabWindow(hwnd))
        return hwnd;
    return NULL;
}

// The upstream g_bIsDesktopRaised flag is not actively maintained in the
// pinned SWS source. Detect desktop foreground directly for Win+D instead.
static BOOL _sws_WindowSwitcher_IsDesktopForeground(HWND foreground, HWND previousApp)
{
    if (!IsWindow(foreground))
        return IsWindow(previousApp) && IsIconic(previousApp);

    if (foreground == GetShellWindow())
        return TRUE;
    WCHAR className[64] = { 0 };
    if (!GetClassNameW(foreground, className, ARRAYSIZE(className)))
        return FALSE;

    if (lstrcmpW(className, L"Progman") == 0 ||
        lstrcmpW(className, L"WorkerW") == 0)
        return TRUE;
    // On some Windows 11 builds the taskbar becomes foreground during Win+D.
    // Require a minimized previous app to avoid changing ordinary Alt+Tab.
    return lstrcmpW(className, L"Shell_TrayWnd") == 0 &&
           IsWindow(previousApp) && IsIconic(previousApp);
}

// Each screen retains its own most recent application and minimizes.
// A modified Win+D may minimize one monitor while another stays active.
#define SWS_DESKTOP_MONITOR_SLOTS 16

static int _sws_WindowSwitcher_MonitorSlot(sws_WindowSwitcher* sws, HMONITOR monitor, BOOL create)
{
    if (!sws || !monitor) return -1;
    for (int i = 0; i < SWS_DESKTOP_MONITOR_SLOTS; ++i)
        if (sws->hDesktopFocusMonitors[i] == monitor)
            return i;
    if (!create) return -1;
    for (int i = 0; i < SWS_DESKTOP_MONITOR_SLOTS; ++i)
    {
        if (!sws->hDesktopFocusMonitors[i] ||
            (!IsWindow(sws->hLastFocusedByMonitor[i]) &&
             !IsWindow(sws->hLastMinimizedByMonitor[i])))
        {
            sws->hDesktopFocusMonitors[i] = monitor;
            sws->hLastFocusedByMonitor[i] = NULL;
            sws->hLastMinimizedByMonitor[i] = NULL;
            sws->hPreferredMinimizedByMonitor[i] = NULL;
            sws->dwLastMinimizeTickByMonitor[i] = 0;
            return i;
        }
    }
    return -1;
}

static void _sws_WindowSwitcher_RememberRealFocus(sws_WindowSwitcher* sws, HWND hwnd)
{
    if (!sws || !IsWindow(hwnd)) return;
    sws->hLastRealForeground = hwnd;
    HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONULL);
    int slot = _sws_WindowSwitcher_MonitorSlot(sws, monitor, TRUE);
    if (slot < 0) return;
    sws->hLastFocusedByMonitor[slot] = hwnd;
    // A newly activated non-minimized app means this monitor is no longer
    // on the desktop. Clear stale local minimize batches only on this screen.
    if (!IsIconic(hwnd))
    {
        sws->hLastMinimizedByMonitor[slot] = NULL;
        sws->hPreferredMinimizedByMonitor[slot] = NULL;
    }
}

static void _sws_WindowSwitcher_RememberMinimized(sws_WindowSwitcher* sws, HWND hwnd)
{
    if (!sws || !IsWindow(hwnd)) return;
    HWND app = _sws_WindowSwitcher_GetRealForegroundCandidate(hwnd);
    if (!app) return;
    HMONITOR monitor = MonitorFromWindow(app, MONITOR_DEFAULTTONULL);
    int slot = _sws_WindowSwitcher_MonitorSlot(sws, monitor, TRUE);
    if (slot < 0) return;
    DWORD now = GetTickCount();
    // Group notifications from one Win+D batch. Favor the last actually
    // focused window on THIS monitor if that window was among the minimized.
    if ((DWORD)(now - sws->dwLastMinimizeTickByMonitor[slot]) > 900)
        sws->hPreferredMinimizedByMonitor[slot] = NULL;
    if (app == sws->hLastFocusedByMonitor[slot])
        sws->hPreferredMinimizedByMonitor[slot] = app;
    sws->hLastMinimizedByMonitor[slot] = app;
    sws->dwLastMinimizeTickByMonitor[slot] = now;
}

typedef struct _sws_MonitorVisibilityQuery
{
    HMONITOR monitor;
    BOOL hasVisibleApp;
} sws_MonitorVisibilityQuery;

static BOOL CALLBACK _sws_WindowSwitcher_FindVisibleAppOnMonitor(HWND hwnd, LPARAM data)
{
    sws_MonitorVisibilityQuery* query = (sws_MonitorVisibilityQuery*)data;
    if (!query || !IsWindowVisible(hwnd) || IsIconic(hwnd))
        return TRUE;
    if (MonitorFromWindow(hwnd, MONITOR_DEFAULTTONULL) != query->monitor)
        return TRUE;
    if (sws_WindowHelpers_IsAltTabWindow(hwnd))
    {
        query->hasVisibleApp = TRUE;
        return FALSE;
    }
    return TRUE;
}

static HWND _sws_WindowSwitcher_GetLocalDesktopReturn(sws_WindowSwitcher* sws, HMONITOR monitor)
{
    int slot = _sws_WindowSwitcher_MonitorSlot(sws, monitor, FALSE);
    if (slot < 0) return NULL;
    HWND recent = sws->hLastMinimizedByMonitor[slot];
    HWND preferred = sws->hPreferredMinimizedByMonitor[slot];
    HWND lastFocus = sws->hLastFocusedByMonitor[slot];

    // MonitorFromWindow sees a minimized HWND's former screen rectangle.
    if (!IsWindow(recent) || !IsIconic(recent) ||
        MonitorFromWindow(recent, MONITOR_DEFAULTTONULL) != monitor)
        recent = NULL;
    if (!IsWindow(preferred) || !IsIconic(preferred) ||
        MonitorFromWindow(preferred, MONITOR_DEFAULTTONULL) != monitor)
        preferred = NULL;
    if (!IsWindow(lastFocus) || !IsIconic(lastFocus) ||
        MonitorFromWindow(lastFocus, MONITOR_DEFAULTTONULL) != monitor)
        lastFocus = NULL;
    if (!recent && !lastFocus)
        return NULL;

    // Desktop is "shown" on this monitor only if no normal application
    // remains unminimized there. Windows on other monitors do not matter.
    sws_MonitorVisibilityQuery query = { monitor, FALSE };
    EnumWindows(_sws_WindowSwitcher_FindVisibleAppOnMonitor, (LPARAM)&query);
    if (query.hasVisibleApp)
        return NULL;
    return preferred ? preferred : (recent ? recent : lastFocus);
}

// The layout is constructed in reverse pHWNDList order. Promoting the
// saved return app to the start puts it in the first thumbnail slot too.
static void _sws_WindowSwitcher_PromoteDesktopReturn(sws_WindowSwitcher* sws, HWND target)
{
    if (!sws || !IsWindow(target)) return;
    sws_window* list = sws->pHWNDList.pList;
    if (!list) return;
    HWND root = GetAncestor(target, GA_ROOTOWNER);
    for (unsigned int i = 0; i < sws->pHWNDList.cbSize; ++i)
    {
        if (list[i].hWnd != target && list[i].hWnd != root)
            continue;
        if (i)
        {
            // pNextWindow grouping is built later during layout creation.
            sws_window saved = list[i];
            memmove(list + 1, list, i * sizeof(sws_window));
            list[0] = saved;
        }
        break;
    }
}

static void WINAPI _sws_WindowSwitcher_Calculate(
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Simple Window Switcher Show Desktop selection patch 19
$old = @'
            HWND hLastActivePopup = sws_WindowHelpers_GetLastActivePopup(pWindowList[_this->layout.iIndex].hWnd);
            SwitchToThisWindow(IsWindowVisible(hLastActivePopup) ? hLastActivePopup : pWindowList[_this->layout.iIndex].hWnd, TRUE);
'@
$new = @'
            HWND hLastActivePopup = sws_WindowHelpers_GetLastActivePopup(pWindowList[_this->layout.iIndex].hWnd);
            // Save the committed app synchronously. A Win+D immediately after
            // this switch must still return to THIS app, not the previous one.
            _sws_WindowSwitcher_RememberRealFocus(_this, pWindowList[_this->layout.iIndex].hWnd);
            SwitchToThisWindow(IsWindowVisible(hLastActivePopup) ? hLastActivePopup : pWindowList[_this->layout.iIndex].hWnd, TRUE);
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Simple Window Switcher Show Desktop selection patch 20
$old = @'
static void WINAPI _sws_WindowSwitcher_Calculate(sws_WindowSwitcher* _this, HWND* pOldHWNDs, DWORD cntOldHWNDs, DWORD dwOldIndex)
{
    HWND hWndInitial =
'@
$new = @'
static void WINAPI _sws_WindowSwitcher_Calculate(sws_WindowSwitcher* _this, HWND* pOldHWNDs, DWORD cntOldHWNDs, DWORD dwOldIndex)
{
    // Local Win+D may leave an app on another screen in the foreground.
    // Prefer a minimized app from the invoking cursor's screen when THAT
    // monitor is clear. Retain the original global-desktop fallback.
    BOOL desktopAtOpen = FALSE;
    HWND desktopReturnTarget = NULL;
    if (!IsWindowVisible(_this->hWnd) &&
        _this->mode == SWS_WINDOWSWITCHER_LAYOUTMODE_FULL)
    {
        HWND foreground = GetForegroundWindow();
        desktopReturnTarget = _sws_WindowSwitcher_GetLocalDesktopReturn(
            _this, _this->hMonitor);
        if (desktopReturnTarget)
            desktopAtOpen = TRUE;
        else
        {
            desktopAtOpen = _sws_WindowSwitcher_IsDesktopForeground(
                foreground, _this->hLastRealForeground);
            if (desktopAtOpen && IsWindow(_this->hLastRealForeground))
                desktopReturnTarget = _this->hLastRealForeground;
        }
        if (!desktopAtOpen)
        {
            HWND actualApp = _sws_WindowSwitcher_GetRealForegroundCandidate(foreground);
            if (actualApp)
                _sws_WindowSwitcher_RememberRealFocus(_this, actualApp);
        }
    }
    if (desktopReturnTarget)
        _sws_WindowSwitcher_PromoteDesktopReturn(_this, desktopReturnTarget);

    HWND hWndInitial =
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Simple Window Switcher Show Desktop selection patch 21
$old = @'
        if (_this->layout.iIndex < 0)
        {
            _this->layout.iIndex = 0;
        }

        _this->cwIndex = -1;
'@
$new = @'
        if (_this->layout.iIndex < 0)
        {
            _this->layout.iIndex = 0;
        }

        // Only on first opening from Show Desktop: select the saved app by
        // HWND, not by its volatile position in the MRU thumbnail list.
        // A window in a per-application group may be represented by its
        // root owner or last active popup, so accept either match.
        if (desktopReturnTarget && pWindowList)
        {
            HWND root = GetAncestor(desktopReturnTarget, GA_ROOTOWNER);
            for (unsigned int i = 0; i < _this->layout.pWindowList.cbSize; ++i)
            {
                HWND item = pWindowList[i].hWnd;
                if (item == _this->layout.hWndWallpaper)
                    continue;
                if (item == desktopReturnTarget ||
                    item == root ||
                    sws_WindowHelpers_GetLastActivePopup(item) == desktopReturnTarget)
                {
                    _this->layout.iIndex = (int)i;
                    break;
                }
            }
        }

        _this->cwIndex = -1;
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Simple Window Switcher Show Desktop selection patch 22
$old = @'
    else if (_this && uMsg == _this->msgShellHook && lParam)
    {
        if (wParam == HSHELL_WINDOWCREATED ||
'@
$new = @'
    else if (_this && uMsg == _this->msgShellHook && lParam)
    {
        // Track foreground applications before Win+D hides them. Desktop,
        // switcher, and stale shell messages must not replace this HWND.
        if ((wParam == HSHELL_WINDOWACTIVATED ||
             wParam == HSHELL_RUDEAPPACTIVATED) &&
            !IsWindowVisible(_this->hWnd))
        {
            HWND foreground = GetForegroundWindow();
            HWND eventWindow = (HWND)lParam;
            HWND actualApp = _sws_WindowSwitcher_GetRealForegroundCandidate(foreground);
            if (actualApp &&
                (foreground == eventWindow ||
                 GetAncestor(foreground, GA_ROOTOWNER) ==
                 GetAncestor(eventWindow, GA_ROOTOWNER)))
                _sws_WindowSwitcher_RememberRealFocus(_this, actualApp);
        }

        if (wParam == HSHELL_WINDOWCREATED ||
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Monitor-specific Show Desktop patch 1
$old = @'
    else if ((event == EVENT_SYSTEM_FOREGROUND) && hwnd && (idObject == OBJID_WINDOW) && _sws_IsTopLevelWindow(hwnd))
    {
        PostMessageW(FindWindowW(_T(SWS_WINDOWSWITCHER_CLASSNAME), NULL), RegisterWindowMessageW(L"SHELLHOOK"), HSHELL_RUDEAPPACTIVATED, hwnd);
    }
}
'@
$new = @'
    else if ((event == EVENT_SYSTEM_FOREGROUND) && hwnd && (idObject == OBJID_WINDOW) && _sws_IsTopLevelWindow(hwnd))
    {
        PostMessageW(FindWindowW(_T(SWS_WINDOWSWITCHER_CLASSNAME), NULL), RegisterWindowMessageW(L"SHELLHOOK"), HSHELL_RUDEAPPACTIVATED, hwnd);
    }
    else if (event == EVENT_SYSTEM_MINIMIZESTART && hwnd &&
             idObject == OBJID_WINDOW && idChild == CHILDID_SELF)
    {
        PostMessageW(FindWindowW(_T(SWS_WINDOWSWITCHER_CLASSNAME), NULL),
                     SWS_WINDOWSWITCHER_MONITOR_MINIMIZED_MSG, (WPARAM)hwnd, 0);
    }
}
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

# Monitor-specific Show Desktop patch 2
$old = @'
    else if (_this && uMsg == _this->msgShellHook && lParam)
'@
$new = @'
    else if (_this && uMsg == SWS_WINDOWSWITCHER_MONITOR_MINIMIZED_MSG)
    {
        _sws_WindowSwitcher_RememberMinimized(_this, (HWND)wParam);
        return 0;
    }
    else if (_this && uMsg == _this->msgShellHook && lParam)
'@
Replace-Single 'SimpleWindowSwitcher/sws_WindowSwitcher.c' $old $new

foreach ($name in $normalized.Keys) {
    $content = [string]$normalized[$name]
    if ($originals[$name]) { $content = $content.Replace("`n", "`r`n") }
    [IO.File]::WriteAllText((Join-Path $sws $name), $content, [Text.UTF8Encoding]::new($false))
}
if (-not $normalized['SimpleWindowSwitcher/sws_WindowSwitcher.c'].Contains('_sws_WindowSwitcher_PollDragHover')) {
    throw 'Expected drag-hover marker missing'
}
Write-Host 'Experimental SWS drag-hover modifications applied.'
