# User manual — Project-added Simple Window Switcher features

**Project version:** v1.0.2  
**Upstream base:** ExplorerPatcher `26100.9711.71.1`

This manual describes **only features or behavioral fixes added by our ExplorerPatcher project**. For ExplorerPatcher installation, taskbar, Start menu, or other stock settings, consult the upstream documentation.

## 1. Select a target window while dragging a file

1. Start dragging a file from the desktop or File Explorer and keep the **left mouse button held**.
2. While still dragging, press and hold **Alt**, then press **Tab** to open Simple Window Switcher.
3. Move the pointer to the thumbnail of the application you want to use.
4. Confirm the chosen thumbnail is highlighted.
5. **Release Alt first**, while continuing to hold the file with the mouse.
6. The selected application is brought forward. Move to its desired drop area, which may be on another monitor, and **then release the mouse button**.

Important: dragging across SWS thumbnails **only changes the selection**. It does not immediately show, maximize, minimize, or restore other application windows. Those windows activate only when Alt is released.

## 2. Initial 2-pixel mouse movement threshold

Opening the switcher with a dragged file does not immediately select a thumbnail just because it appears beneath a stationary pointer. Move the pointer by at least **2 screen pixels** from where the switcher appeared to enable mouse-hover selection. Once enabled, it remains enabled for that switcher session.

## 3. Frozen thumbnail order

While dragging a file, thumbnails keep their positions in the switcher. Changing the selection does not reorganize the grid or create cascading selections.

## 4. Resume mouse hover after wheel or keyboard navigation

You may scroll the mouse wheel, press **Tab**, or use the **arrow keys** to change which thumbnail is selected. The keyboard/wheel selection remains active while the pointer is stationary. Moving the pointer at least **2 pixels after that navigation input** resumes mouse-hover selection without closing and reopening Alt+Tab.

## 5. Reliable selection on Alt release

Releasing Alt commits the highlighted or currently hovered thumbnail through SWS's normal window activation routine. If a window was minimized, its normal application/SWS switching behavior is used to bring it forward. The project avoids issuing an extra asynchronous restore that could accidentally change a maximized window back to normal size.

## 6. Red crossed-circle cursor

While holding a file over the switcher you may see a **red no-drop cursor**. SWS is not an application file-drop target, so this symbol is expected in some circumstances. It does **not** indicate that thumbnail selection is disabled. Continue hovering to select a thumbnail, release Alt to activate its application, and only then drop the file.

## 7. Return to the last focused application after Win+D

When you press **Win+D** to show the desktop, the project remembers recently focused applications and minimization activity **separately on each monitor**. This supports modified Win+D shortcuts that minimize only windows on the monitor beneath the cursor.

When you then open **Alt+Tab** while the cursor is on that cleared monitor, the project prioritizes the last-focused window actually minimized there (or the last minimized window if necessary), places it in the **first thumbnail position**, and selects it. Applications left open on another monitor do not displace this local return target.

If the cursor is on another monitor with active windows, normal Alt+Tab behavior applies. You can still select a different thumbnail with Tab, arrows, wheel, or mouse hover during a file drag.

This relies on applications generating ordinary Windows minimization events; a desktop modification that hides windows without minimizing them may require different detection.

## 8. Behavior outside file dragging

Ordinary Alt+Tab behavior continues to use standard SWS navigation. This project's drag-hover behavior is enabled only when the left mouse button is already held as the switcher opens. It does not attempt to forward files through the switcher or fake an application's drag/drop handling.

## Limitations

- The switcher cannot guarantee an application accepts a dragged file. The destination program decides whether and where dropping is allowed.
- Windows shell focus and restoration behavior can vary with application type and OS updates.
- This project is an unsigned experimental fork. Keep the last working installer for rollback.
