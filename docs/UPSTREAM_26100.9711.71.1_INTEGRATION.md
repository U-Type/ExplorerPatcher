# ExplorerPatcher upstream 26100.9711.71.1 integration with drag-hover SWS

This experimental **two-parent merge** integrates:
- upstream `valinet/ExplorerPatcher` `master` at `cc555ca80678c93f185e555fa4603e16610e3280` (version 26100.9711.71.1; official release October 29, 2026);
- previously working drag-hover branch `experiment/sws-drag-hover-resume-after-navigation` at `ffde2807cb583d2f55998058f4d1dff3ef629adb`.

Neither fork `master` nor the previous working experimental branch was modified.

## Review and compatibility decisions

- All 17 upstream commits since prior base `0a88a6e0` are retained, including Windows 10 taskbar crash/compatibility fixes, newer Windows shell symbol patterns and dependency updates.
- The upstream **SWS git submodule remains unchanged** at `083fa3b1449729e4ebae8d913558082400b359a8`. The 15 build-time SWS drag-hover code replacements and the Progman latency patch are carried forward with exactly the same feature logic. They were preflight-matched against the pinned source before pushing, and GitHub Actions also validates them.
- **Critical taskbar ABI change:** upstream commit `b7377e5` requires a taskbar DLL reporting `GetVersion() == 3` and exposes new `EP_Taskbar_Initialize` functionality. The older known-good binary `ep_taskbar v1.0.1.0` should NOT be used with this source: upstream now rejects the older interface. This branch pins the corresponding new `ep_taskbar_releases v1.0.4.0` (published October 29, 2026) in the CI workflow.
- In contrast to merging the old workflow blindly, the workflow is derived from current upstream and only adds the two SWS patching steps, the new compatible taskbar DLL pin, and a slash-safe branch artifact name.
- The upstream `version.h` and updated git submodule dependency versions are retained. Only SWS patch files/docs and workflow are additional.
- Build packaging alone cannot verify that ExplorerPatcher will boot or that Windows 10-style taskbar remains operational. Upstream's new binary-interface probing can intentionally **fall back to stock taskbar** when the binary API is incompatible, so test before calling the integration stable.

## Suggested acceptance tests (Windows 11 25H2)

1. Install the unsigned GitHub Actions artifact `x64/ep_setup.exe` after keeping a copy of the previously working installer and ensuring shell recovery access.
2. Confirm Windows 10-style taskbar appears (OldTaskbar=2), that Explorer/taskbar does not crash or loop, and that Alt+Tab opens quickly.
3. Drag a file from desktop, open Alt+Tab, move at least 2px; hover across thumbnails: **highlight only**, no real window raises before Alt release, frozen ordering.
4. Test wheel/Tab/arrow navigation followed by fresh 2px mouse movement; hover should resume. Release Alt to activate the currently selected app; validate Win+D-minimized targets on either monitor.
5. Test ordinary Alt+Tab, context menus, Windows 10 taskbar controls, Start menu and Explorer restart.

If a runtime regression occurs, reinstall the previous successful `experiment/sws-drag-hover-resume-after-navigation` build. Do **not** move this test branch into fork `master` until the taskbar and drag tests pass.

Upstream official ExplorerPatcher release: https://github.com/valinet/ExplorerPatcher/releases/tag/26100.9711.71.1
