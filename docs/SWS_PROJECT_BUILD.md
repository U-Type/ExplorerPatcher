# Build instructions — our SWS ExplorerPatcher fork

**Upstream baseline:** `26100.9711.71.3`  
**SWS project version:** `v1.0.3`

## Recommended reproducible Windows build

Use the GitHub Actions `.github/workflows/build.yml` workflow on the branch containing this project. Its Release configuration builds ExplorerPatcher, downloads matching `ep_taskbar v1.0.5.0` DLLs, applies our two SWS source patches, packages Windows binaries, and automatically uploads a versioned project ZIP alongside the raw build artifact.

In GitHub: open **Actions → Build → Run workflow**, choose the project branch, enter the same branch or commit in the Commit field and select `Release` configuration. A normal push to the branch triggers the workflow automatically.

## Local source preparation

Windows prerequisites include Visual Studio C++/MSBuild, Windows SDK, NuGet, Git with submodules, PowerShell 7, and tools used by the upstream dependency scripts. The CI workflow is the authoritative build recipe because it also manages binary dependencies and patch ordering.

```powershell
git clone --recurse-submodules --branch integration/upstream-26100.9711.71.3-sws-v1.0.3 https://github.com/U-Type/ExplorerPatcher.git
cd ExplorerPatcher
git submodule update --init --recursive
# The pinned SWS source already includes the Windows SDK compatibility guard.
pwsh -NoProfile -File scripts/Apply-SwsProgmanFix.ps1
pwsh -NoProfile -File scripts/Apply-SwsDragHover.ps1
nuget restore ExplorerPatcher.sln
nuget restore ep_starttiledata/ep_starttiledata.slnx
.\BuildDependenciesRelease.bat
# Place compatible ep_taskbar v1.0.5.0 DLLs in build/Release/{x64,ARM64}.
msbuild /m /p:Configuration=Release build.proj
pwsh -NoProfile -File scripts/Package-SwsRelease.ps1 -Configuration Release
```

The packaging script requires the compiled `build/Release/x64/ep_setup.exe` from the build and creates `build/Packages/ExplorerPatcher-SWS-v<project-version>-run<build>-a<attempt>-<sha>.zip`.

## Contents of each generated ZIP

- `Binaries/` — compiled Release output (including `x64/ep_setup.exe`, and `ARM64/ep_setup.exe`)
- `CHANGELOG.md` — historical project changelog, prefixed with this exact build's version and commit
- `USER_MANUAL.md` — guide only to project-added SWS behavior
- `BUILD_INSTRUCTIONS.md` — these reproducible build instructions
- `BUILD_INFO.txt` — upstream, project version, GitHub Actions run, commit, and build metadata
- `PROJECT_SOURCE/` — our patch, packaging scripts, workflow and version file (not a substitute for upstream ExplorerPatcher source)

The source repository on the same Git commit contains the complete upstream code. The ZIP packaging output is an **experimental unsigned build**, not an official ExplorerPatcher release.
