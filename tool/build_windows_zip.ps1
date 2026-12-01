# Build the portable Windows x64 zip and leave it at the repo root as
# unvisited-rolling-windows-x64.zip. Called by the rolling.yml workflow;
# runnable locally with just the Flutter SDK and Visual Studio's C++
# workload (flutter doctor says what is missing).
#
# The zip is the unpackaged release bundle — unvisited.exe,
# flutter_windows.dll, the plugin DLLs and the data/ folder — under a
# top-level unvisited/ folder inside the archive, plus the three VC++
# redist DLLs the in-tree binaries import (app-local deployment: the
# runner and the plugins link the CRT dynamically — plugin sources
# live in pub-cache symlinks and cannot be relinked — and stock
# Windows machines ship no VC++ runtime). Unzip -> run -> delete the
# folder is the whole install story. No installer, no signing, no
# admin rights (MSIX stays out of scope by decision).
param(
    [string]$BuildName = "1.0.0-rolling",
    [string]$BuildNumber = "1"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

Set-Location (Join-Path $PSScriptRoot "..")

flutter pub get
flutter build windows --release `
    --build-name $BuildName --build-number $BuildNumber

$release = "build/windows/x64/runner/Release"
if (-not (Test-Path (Join-Path $release "unvisited.exe"))) {
    throw "unvisited.exe not found in $release - the build did not produce the expected bundle"
}

# Stage the Release folder under a top-level unvisited/ so the archive
# survives "extract here". The scratch dir lives outside the repo tree
# and is removed on exit, so only the zip lands next to the sources.
$stage = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $stage -Force | Out-Null
try {
    Copy-Item -Recurse -Path $release -Destination (Join-Path $stage "unvisited")

# App-local VC++ runtime deployment: unvisited.exe and the plugin DLLs
# import msvcp140/vcruntime140/vcruntime140_1, and a stock Windows
# machine ships none of them. Copied from the build machine's VS Redist
# (same or newer than the toolchain that linked the binaries); a
# missing CRT folder or DLL is fatal — a quietly incomplete zip would
# break stock machines.
$crtDir = Get-ChildItem -Path `
    "C:\Program Files\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT", `
    "C:\Program Files (x86)\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT" `
    -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $crtDir) {
    throw "VC++ Redist CRT folder not found (no Microsoft.VC143.CRT under the VS installs)"
}
foreach ($dll in "msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll") {
    $src = Join-Path $crtDir.FullName $dll
    if (-not (Test-Path $src)) {
        throw "missing redist DLL: $src"
    }
    Copy-Item $src -Destination (Join-Path $stage "unvisited")
}

    $zip = "unvisited-rolling-windows-x64.zip"
    if (Test-Path $zip) { Remove-Item $zip }
    Compress-Archive -Path (Join-Path $stage "unvisited") -DestinationPath $zip
} finally {
    Remove-Item -Recurse -Force $stage
}

# Print the archive contents: the CI log then shows every entry — the
# three vendored redist DLLs must appear, and a stock Windows machine
# must be able to run the zip without any install step.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $zip).Path)
try {
    $archive.Entries | ForEach-Object { "{0,12:N0}  {1}" -f $_.Length, $_.FullName }
} finally {
    $archive.Dispose()
}

"zip written to $((Resolve-Path $zip).Path) ({0:N0} bytes)" -f (Get-Item $zip).Length
