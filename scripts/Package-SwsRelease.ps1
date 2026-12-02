# Create a versioned ZIP with Release binaries and the docs/code added by this project.
# Can be executed locally after a Release build or from GitHub Actions.
[CmdletBinding()]
param(
    [ValidateSet('Release', 'Debug')]
    [string]$Configuration = 'Release'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$releaseDir = Join-Path $root ("build/" + $Configuration)
$setup = Join-Path $releaseDir 'x64/ep_setup.exe'
if (!(Test-Path -LiteralPath $setup -PathType Leaf)) {
    throw "Missing built x64 installer: $setup. Run the Release build first."
}

$versionPath = Join-Path $root 'SWS_PROJECT_VERSION.txt'
$version = ([System.IO.File]::ReadAllText($versionPath)).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
    throw "SWS_PROJECT_VERSION.txt must contain an x.y.z version. Got '$version'."
}

$sha = $env:GITHUB_SHA
if ([string]::IsNullOrWhiteSpace($sha)) {
    $sha = (& git -C $root rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Unable to determine source commit.' }
}
$shortSha = $sha.Substring(0, [Math]::Min(7, $sha.Length))
$run = if ($env:GITHUB_RUN_NUMBER) { $env:GITHUB_RUN_NUMBER } else { 'local' }
$attempt = if ($env:GITHUB_RUN_ATTEMPT) { $env:GITHUB_RUN_ATTEMPT } else { '1' }
$identity = "v$version-run$run-a$attempt-$shortSha"
$name = "ExplorerPatcher-SWS-$identity"
$outputDir = Join-Path $root 'build/Packages'
[System.IO.Directory]::CreateDirectory($outputDir) | Out-Null
$zipPath = Join-Path $outputDir "$name.zip"
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("ep-sws-stage-" + [Guid]::NewGuid().ToString('N'))
[System.IO.Directory]::CreateDirectory($stage) | Out-Null

try {
    Copy-Item -LiteralPath $releaseDir -Destination (Join-Path $stage 'Binaries') -Recurse -Force
    $docs = @{
        'docs/SWS_PROJECT_USER_MANUAL.md' = 'USER_MANUAL.md'
        'docs/SWS_PROJECT_BUILD.md' = 'BUILD_INSTRUCTIONS.md'
    }
    foreach ($relative in $docs.Keys) {
        Copy-Item -LiteralPath (Join-Path $root $relative) -Destination (Join-Path $stage $docs[$relative]) -Force
    }

    $when = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss') + ' UTC'
    $header = @(
        '# SWS project changelog and build record',
        '',
        "## Build $identity — $when",
        '',
        "- Project release: v$version",
        "- Source commit: $sha",
        "- GitHub Actions run: $run (attempt $attempt)",
        "- The project changes for this release are recorded in the v$version section below.",
        '',
        '---',
        ''
    ) -join "`n"
    $history = [System.IO.File]::ReadAllText((Join-Path $root 'docs/SWS_PROJECT_CHANGELOG.md'))
    [System.IO.File]::WriteAllText(
        (Join-Path $stage 'CHANGELOG.md'), $header + $history,
        [System.Text.UTF8Encoding]::new($false)
    )

    $meta = @(
        "Package: $name",
        "ProjectVersion: v$version",
        "BuildNumber: $run",
        "BuildAttempt: $attempt",
        "Commit: $sha",
        "BuildUTC: $when",
        "BaseExplorerPatcher: 26100.9711.71.1",
        "TaskbarBinaryRelease: v1.0.4.0",
        "Source: https://github.com/U-Type/ExplorerPatcher/commit/$sha",
        "Workflow: https://github.com/U-Type/ExplorerPatcher/actions/workflows/build.yml"
    ) -join "`n"
    [System.IO.File]::WriteAllText(
        (Join-Path $stage 'BUILD_INFO.txt'), $meta + "`n",
        [System.Text.UTF8Encoding]::new($false)
    )

    $sourceDir = Join-Path $stage 'PROJECT_SOURCE'
    foreach ($source in @(
        'scripts/Apply-SwsDragHover.ps1',
        'scripts/Apply-SwsProgmanFix.ps1',
        'scripts/Package-SwsRelease.ps1',
        'patches/sws_progman_validation.patch',
        '.github/workflows/build.yml',
        'SWS_PROJECT_VERSION.txt'
    )) {
        $destination = Join-Path $sourceDir $source
        [System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($destination)) | Out-Null
        Copy-Item -LiteralPath (Join-Path $root $source) -Destination $destination -Force
    }

    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zipPath -CompressionLevel Optimal -Force

    Add-Type -AssemblyName System.IO.Compression
    $archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $entries = @($archive.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
        foreach ($required in @(
            'Binaries/x64/ep_setup.exe',
            'CHANGELOG.md',
            'USER_MANUAL.md',
            'BUILD_INSTRUCTIONS.md',
            'BUILD_INFO.txt',
            'PROJECT_SOURCE/scripts/Apply-SwsDragHover.ps1'
        )) {
            if ($required -notin $entries) {
                throw "Invalid versioned ZIP: required entry missing: $required"
            }
        }
        if ($archive.Entries.Count -lt 12) { throw 'Versioned ZIP contains too few files.' }
    }
    finally {
        $archive.Dispose()
    }

    $bytes = (Get-Item -LiteralPath $zipPath).Length
    Write-Host "Created SWS project ZIP: $zipPath ($bytes bytes)"
}
finally {
    if (Test-Path -LiteralPath $stage) {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
