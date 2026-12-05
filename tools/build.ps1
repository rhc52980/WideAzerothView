<#
.SYNOPSIS
  Builds dist\WideAzeroth-<version>.zip (and its SHA-256 file) from the files in this repo.
  The version comes from WideAzerothView\WideAzerothView.toc. Run from anywhere.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$toc = Get-Content (Join-Path $root 'WideAzerothView\WideAzerothView.toc') -Encoding UTF8
$version = (($toc | Where-Object { $_ -match 'Version:' }) -replace '.*Version:\s*', '').Trim()
if (-not $version) { throw 'No "## Version:" line in WideAzerothView.toc.' }

$files = @('Install.cmd', 'Install.ps1', 'LICENSE', 'README.md', 'CHANGELOG.md', 'Restore.cmd', 'Span.cmd',
           'Watch.cmd', 'Play.cmd', 'Autostart.cmd', 'NoAutostart.cmd', 'WideAzeroth.ps1', 'linux\span-wow.sh')
$addon = Get-ChildItem (Join-Path $root 'WideAzerothView') -File

New-Item -ItemType Directory -Force (Join-Path $root 'dist') | Out-Null
$zip = Join-Path $root "dist\WideAzeroth-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$a = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
function Add-Bytes($name, [byte[]]$bytes) {
    $e = $a.CreateEntry($name, [System.IO.Compression.CompressionLevel]::Optimal)
    $s = $e.Open(); $s.Write($bytes, 0, $bytes.Length); $s.Close()
}
try {
    foreach ($f in $files) { Add-Bytes ('WideAzeroth/' + $f.Replace('\', '/')) ([IO.File]::ReadAllBytes((Join-Path $root $f))) }
    foreach ($f in $addon) {
        if ($f.Name -eq 'Layout.lua') {
            # Never ship your own monitor layout; the span script writes one for each user.
            $blank = "-- Written by WideAzeroth.ps1. Run Span.cmd to create your own.`r`nWAVLayout = nil`r`n"
            Add-Bytes 'WideAzeroth/WideAzerothView/Layout.lua' ([Text.Encoding]::UTF8.GetBytes($blank))
        } else {
            Add-Bytes ('WideAzeroth/WideAzerothView/' + $f.Name) ([IO.File]::ReadAllBytes($f.FullName))
        }
    }
} finally { $a.Dispose() }

$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $zip -Leaf)" | Set-Content ($zip + '.sha256') -Encoding ascii
"Built $zip"
"SHA-256: $hash"

# Addon-only zip for CurseForge-style hosts: just the WideAzerothView folder at the top level.
$addonZip = Join-Path $root "dist\WideAzerothView-$version.zip"
if (Test-Path $addonZip) { Remove-Item $addonZip -Force }
$b = [System.IO.Compression.ZipFile]::Open($addonZip, 'Create')
try {
    foreach ($f in $addon) {
        $e = $b.CreateEntry('WideAzerothView/' + $f.Name, [System.IO.Compression.CompressionLevel]::Optimal)
        $bytes = if ($f.Name -eq 'Layout.lua') { [Text.Encoding]::UTF8.GetBytes("-- Written by WideAzeroth.ps1. Run Span.cmd to create your own.`r`nWAVLayout = nil`r`n") } else { [IO.File]::ReadAllBytes($f.FullName) }
        $st = $e.Open(); $st.Write($bytes, 0, $bytes.Length); $st.Close()
    }
} finally { $b.Dispose() }
"Built $addonZip"
