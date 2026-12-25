# Project changelog — SWS drag-to-select and Alt+Tab fixes

This changelog covers **only modifications made by this project**, not the general ExplorerPatcher release history. Versions before v1.0.0 are retrospective development milestones rather than previously tagged releases.

## v1.0.3 — 2026-12-25

- Integrated ExplorerPatcher 26100.9711.71.3 and its release notes from upstream commit `7f9e2b6`. This includes the 71.2 shell fixes and the 71.3 registry handle fixes.
- Updated the taskbar DLLs to v1.0.5.0. The new SWS revision `e18b076` already includes the Windows SDK compatibility guard.
- Kept the v1.0.2 Progman and drag-hover patches unchanged. First-thumbnail selection after a monitor-specific Win+D can still vary.
- Verify packaged installers against the build output and upload the project ZIP directly.

## v1.0.2 — 2026-12-09

- Corrected Show Desktop return selection for custom Win+D that minimizes windows only on the monitor under the cursor.
- Track real foreground focus and actual minimization events separately for each monitor, so windows remaining active on other displays cannot override the local return target.
- When a monitor has no visible application windows, prefer its last-focused window among the windows just minimized; otherwise use the last recorded minimized window.
- Promote that return target to the **first thumbnail position**, rather than just highlighting it farther down an unchanged thumbnail list.
- Preserve ordinary Alt+Tab, the 2-pixel hover threshold, highlight-only file dragging, mouse-wheel/keyboard recovery, and maximized-window behavior from v1.0.1.
- Continue automatically generating the versioned build ZIP, changelog, and project-only user manual.

## v1.0.1 — 2026-12-08

- Fixed the alternating A/B selection after repeatedly using Alt+Tab followed by Win+D.
- Cache the last real foreground application independently of the switcher's MRU thumbnail ordering, including immediately committed Alt+Tab selections.
- Detect the desktop/Progman/WorkerW foreground directly rather than relying on SWS's unmaintained `g_bIsDesktopRaised` flag; use the cached application only for Alt+Tab opened from Show Desktop.
- Preserve normal Alt+Tab navigation, Win+D window restoration, highlighted drag-to-select behavior, wheel and arrow-key recovery, and v1.0.0's maximize-state fix.
- Retain automatic versioned ZIP creation with binaries, project changelog, user manual, and build instructions.

## v1.0.0 — 2026-12-02

- Fixed an intermittent window-size regression when releasing Alt over a maximized or previously minimized application.
- Removed redundant asynchronous `SW_RESTORE` requests from the drag-hover completion path. SWS now activates the selected window once through its existing switching routine.
- Added automatic versioned release ZIP creation to the GitHub Actions Release build, including binaries, project source patches, version-specific changelog, and focused user manual.
- Continued to base this experiment on ExplorerPatcher `26100.9711.71.1` with taskbar DLL `v1.0.4.0`.

## v0.9.0 — 2026-11-04

- Integrated 17 changes from official ExplorerPatcher upstream `26100.9711.71.1`, keeping the project-specific SWS modifications.
- Matched upstream's revised taskbar ABI with taskbar DLLs `v1.0.4.0`.

## v0.8.0 — 2026-11-04

- Made wheel, Tab, and arrow-key navigation temporarily override cursor hover rather than disabling it permanently.
- Allowed hover selection to resume after moving the cursor at least 2 pixels following keyboard or wheel input.

## v0.7.0 — 2026-10-23

- Switched drag behavior to **highlight only**: moving over thumbnails no longer activates, restores, or raises any real application until Alt is released.
- Used timer-based cursor polling so highlighting works without reliable `WM_MOUSEMOVE` messages during file dragging.

## v0.6.0 — 2026-10 (development milestone)

- Added a 2-pixel initial movement threshold to prevent accidental selection when Alt+Tab first appears under a stationary dragged cursor.

## v0.5.0 — 2026-10 (development milestone)

- Changed Alt-release behavior to use the same SWS activation mechanism as keyboard selection.
- Checked cursor position again on release to select the intended thumbnail.

## v0.4.0 — 2026-10 (development milestone)

- Improved handling of windows minimized by Win+D, then simplified drag behavior so file drops happen **after** releasing Alt.

## v0.3.0 — 2026-10 (development milestone)

- Kept the thumbnail grid fixed during a drag session and enabled repeated hover over A → B → A without disturbing the list.

## v0.2.0 — 2026-10 (development milestone)

- Introduced experimental drag-aware Simple Window Switcher behavior and Alt-release selection handling.

## v0.1.0 — 2026-10 (development milestone)

- Added a pinned-source Progman validation workaround to improve SWS responsiveness on supported Windows 11 builds.
