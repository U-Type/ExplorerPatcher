# Resume drag-hover after wheel, Tab or arrow navigation

**Base:** `experiment/sws-drag-hover-highlight-only` (commit `50d249415e47a30b9272a71d978e69b5cf2dbbba`), ExplorerPatcher upstream master 26100.8457.70.4 with the previously working SWS Progman latency fix and pinned `ep_taskbar` v1.0.1.0 taskbar binaries.

## Problem

Earlier code set `bDragNavigationExplicit = TRUE` on a wheel/Tab selection, but never cleared that flag until the switcher closed. The 25-ms mouse-position poll stopped tracking the hovered thumbnail after that, forcing the user to close and reopen Alt+Tab. Arrow keys were not all covered by the override either.

## New behavior

- Wheel, Tab, and all four arrow keys immediately update the selected thumbnail using SWS's **existing** selection algorithm.
- At each such input, save the *current cursor screen position* and temporarily suspend mouse-hover selection.
- A subsequent deliberate cursor displacement of **at least 2 pixels** from that position clears the suspension and resumes normal drag-hover thumbnail highlighting. Remaining stationary leaves keyboard/wheel selection intact; further keyboard/wheel events reset the movement origin.
- At Alt release, check cursor movement again in a shared function used by both the key-up and timer-based release handlers. This ensures fast mouse motion just before releasing Alt can still select the hovered tile.
- Retain the 2-pixel initial mouse-arming threshold, frozen thumbnail order, and **highlight-only** drag behavior: no window is activated or restored until Alt is released.
- The original drag-and-drop data remains untouched and the actual file drop happens after the switcher closes.

## Test

While dragging a file, Alt+Tab and hover A; scroll the wheel to select B without moving the mouse, release Alt and confirm B opens. Repeat, but after selecting B with wheel move the cursor at least 2 pixels over A and release Alt; A should open. Repeat with each arrow key and Tab, different monitors, and minimized windows. Check the A -> B -> A visual hover and initial 2-pixel dead zone. Standard non-drag Alt+Tab should be unchanged.

Successful GitHub Actions compilation does not prove Windows pointer behavior; runtime testing is required. Prior working `experiment/sws-drag-hover-highlight-only` branch and fork `master` remain untouched.
