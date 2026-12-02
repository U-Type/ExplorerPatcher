# Project changelog — SWS drag-to-select and Alt+Tab fixes

This changelog covers **only modifications made by this project**, not the general ExplorerPatcher release history. Versions before v1.0.0 are retrospective development milestones rather than previously tagged releases.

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
