<#
.SYNOPSIS
  Installs the WideAzerothView addon into your WoW Forever AddOns folder.
.EXAMPLE
  .\Install.ps1
  .\Install.ps1 -WowPath "D:\Games\World of Warcraft"
#>
[CmdletBinding()]
param([string]$WowPath)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $here 'WideAzerothView'
if (-not (Test-Path $source)) { throw "Can't find the WideAzerothView folder next to this script." }

$candidates = @()
if ($WowPath) { $candidates += $WowPath }
$candidates += @(
    "${env:ProgramFiles(x86)}\World of Warcraft",
    "$env:ProgramFiles\World of Warcraft", 'C:\World of Warcraft', 'D:\World of Warcraft',
    'D:\Games\World of Warcraft', 'E:\World of Warcraft'
)
$forever = $candidates | Where-Object { $_ } | ForEach-Object { Join-Path $_ '_forever_' } |
           Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $forever) {
    throw "Couldn't find a WoW Forever install (a '_forever_' folder). Run again with -WowPath ""<your World of Warcraft folder>""."
}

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
""
"Next steps:"
"  1. In WoW set System > Graphics > Display Mode to 'Windowed', then log in."
"  2. Double-click Span.cmd (or run .\WideAzeroth.ps1 span)."
"  3. In WoW type /reload."
"Undo the window change any time with Restore.cmd."

