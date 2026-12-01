# Build the portable Windows x64 zip and leave it at the repo root as
# unvisited-rolling-windows-x64.zip. Called by the rolling.yml workflow;
# runnable locally with just the Flutter SDK and Visual Studio's C++
# workload (flutter doctor says what is missing).
#
# The zip is the unpackaged release bundle verbatim — unvisited.exe,
# flutter_windows.dll, the plugin DLLs and the data/ folder — under a
# top-level unvisited/ folder inside the archive, so unzip -> run ->
# delete the folder is the whole install story. No installer, no
# signing, no admin rights (MSIX stays out of scope by decision). The
# MSVC runtime is statically linked in every in-tree binary
# (windows/CMakeLists.txt), so the zip carries no runtime DLLs and
# runs on a stock Windows machine.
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

    $zip = "unvisited-rolling-windows-x64.zip"
    if (Test-Path $zip) { Remove-Item $zip }
    Compress-Archive -Path (Join-Path $stage "unvisited") -DestinationPath $zip
} finally {
    Remove-Item -Recurse -Force $stage
}

# Print the archive contents: the CI log then shows every entry — the
# MSVC runtime DLLs must NOT appear (the CRT is statically linked, see
# windows/CMakeLists.txt); a stock Windows machine must run the zip
# without any install step.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $zip).Path)
try {
    $archive.Entries | ForEach-Object { "{0,12:N0}  {1}" -f $_.Length, $_.FullName }
} finally {
    $archive.Dispose()
}

"zip written to $((Resolve-Path $zip).Path) ({0:N0} bytes)" -f (Get-Item $zip).Length
