<#
.SYNOPSIS
  Installs the WideAzerothView addon into your WoW Forever AddOns folder.
.EXAMPLE
  .\Install.ps1
  .\Install.ps1 -WowPath "D:\Games\World of Warcraft"
#>
[CmdletBinding()]
param([string]$WowPath, [switch]$Autostart, [switch]$NoPrompt)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $here 'WideAzerothView'
if (-not (Test-Path $source)) { throw "Can't find the WideAzerothView folder next to this script." }

$candidates = @()
if ($WowPath) { $candidates += $WowPath }
try {
    $reg = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft' -ErrorAction Stop
    if ($reg.InstallPath) { $candidates += (Split-Path $reg.InstallPath -Parent) }
} catch { }
$candidates += "${env:ProgramFiles(x86)}\World of Warcraft", "$env:ProgramFiles\World of Warcraft"
foreach ($d in [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
    $r = $d.RootDirectory.FullName
    $candidates += "${r}World of Warcraft", "${r}Games\World of Warcraft", "${r}Program Files (x86)\World of Warcraft"
}
$forever = $candidates | Where-Object { $_ } | ForEach-Object { Join-Path $_ '_forever_' } |
           Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $forever) {
    throw "Couldn't find a WoW Forever install (a '_forever_' folder). Run again with -WowPath ""<your World of Warcraft folder>""."
}
"Found WoW Forever at: $forever"

$addons = Join-Path $forever 'Interface\AddOns'
if (-not (Test-Path $addons)) { New-Item -ItemType Directory -Force $addons | Out-Null }
$dest = Join-Path $addons 'WideAzerothView'

# Keep an existing Layout.lua: the span script writes your monitor layout into it.
$keep = $null
$layout = Join-Path $dest 'Layout.lua'
if (Test-Path $layout) { $keep = Get-Content $layout -Raw }

New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item (Join-Path $source '*') $dest -Recurse -Force
if ($keep) { Set-Content $layout $keep -Encoding utf8 -NoNewline }

"Installed WideAzerothView to: $dest"

# WoW has to be in plain Windowed mode for the window to be stretched.
$cfg = Join-Path $forever 'WTF\Config.wtf'
if (Test-Path $cfg) {
    $t = Get-Content $cfg -Raw
    if ($t -match 'SET gxWindow "0"' -or $t -match 'SET gxMaximize "1"') {
        Write-Warning 'WoW is not in plain Windowed mode. Easiest fix: close the game and run Play.cmd (it switches it for you), or set System > Graphics > Display Mode to "Windowed".'
    }
}

$ps = Join-Path $here 'WideAzeroth.ps1'
if (-not $Autostart -and -not $NoPrompt) {
    ""
    $ans = Read-Host "Stretch the game across your monitors automatically every time it starts? (runs hidden, undo any time) [Y/n]"
    if ($ans -eq '' -or $ans -match '^[yY]') { $Autostart = $true }
}
if ($Autostart -and (Test-Path $ps)) {
    & $ps autostart
}

""
"Next steps:"
if ($Autostart) {
    "  1. Start WoW as usual (plain Windowed mode). It is stretched for you; the UI reloads by itself."
} else {
    "  1. In WoW set System > Graphics > Display Mode to 'Windowed', then log in."
    "  2. Double-click Span.cmd (or Play.cmd to start and span in one go)."
    "  3. In WoW type /reload (or leave Watch.cmd open and skip steps 2-3 next time)."
}
"Then type /wav in WoW for the settings window. Undo the window change any time with Restore.cmd."
