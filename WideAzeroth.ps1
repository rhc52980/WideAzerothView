<#
.SYNOPSIS
  WideAzeroth - stretch the WoW Forever window across multiple monitors.

.DESCRIPTION
  Uses ordinary Windows window calls only (user32.dll): removes the title bar and
  borders, then moves/resizes the window to cover the chosen monitors. It does not
  read game memory, inject code, send input, or use the network.
  WoW must be in plain "Windowed" mode (not "Windowed (Fullscreen)").

.EXAMPLE
  .\WideAzeroth.ps1 list              # show monitors and numbers
  .\WideAzeroth.ps1 span              # cover all monitors
  .\WideAzeroth.ps1 span -Monitors 1,2
  .\WideAzeroth.ps1 watch             # leave running: spans the game every time it starts
  .\WideAzeroth.ps1 play              # fix settings, start the game if it can, span it, done
  .\WideAzeroth.ps1 autostart         # run the watcher hidden every time you log in to Windows
  .\WideAzeroth.ps1 noautostart       # undo autostart
  .\WideAzeroth.ps1 diagnose          # print everything useful for troubleshooting
  .\WideAzeroth.ps1 fixconfig         # (game closed) set WoW to plain Windowed mode
  .\WideAzeroth.ps1 restore           # put the window back how it was
  .\WideAzeroth.ps1 status
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('span', 'restore', 'status', 'list', 'watch', 'play', 'autostart', 'noautostart', 'fixconfig', 'diagnose')]
    [string]$Mode = 'status',

    # Monitor numbers from 'list'. Default: all monitors.
    [int[]]$Monitors,

    # Which monitor the GAME should fill (number from 'list'). Default: the primary monitor.
    # The other monitors become the area for menus and panels.
    [int]$GameMonitor,

    # Process name and install-path filter, so classic/retail clients are left alone.
    [string]$ProcessName = 'Wow',
    [string]$PathLike = '*_forever_*'
)

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Windows.Forms
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class WA {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern int  GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int  SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] public static extern int  GetSystemMetrics(int i);
    [StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
    [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(PT p, uint flags);
    [DllImport("shcore.dll")] public static extern int GetDpiForMonitor(IntPtr h, int type, out uint x, out uint y);
    // A short fingerprint of the monitor arrangement; changes when a screen is plugged, unplugged or resized.
    public static string Signature() {
        return GetSystemMetrics(80) + ":" + GetSystemMetrics(76) + "," + GetSystemMetrics(77) + "," + GetSystemMetrics(78) + "x" + GetSystemMetrics(79);
    }
    public static uint Dpi(int x, int y) {
        try { PT p; p.X = x; p.Y = y; uint dx, dy; if (GetDpiForMonitor(MonitorFromPoint(p, 2), 0, out dx, out dy) == 0) return dx; } catch { }
        return 0;
    }
}
'@

# Use real pixels, not DPI-scaled units, so the rectangle matches the screens.
[void][WA]::SetProcessDPIAware()

$GWL_STYLE        = -16
$WS_CAPTION       = 0x00C00000
$WS_THICKFRAME    = 0x00040000
$SWP_NOZORDER     = 0x0004
$SWP_FRAMECHANGED = 0x0020
$SW_RESTORE       = 9

$stateDir  = Join-Path $env:LOCALAPPDATA 'WideAzeroth'
$stateFile = Join-Path $stateDir 'state.json'

function Get-WowWindow {
    $p = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
         Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.Path -like $PathLike } |
         Select-Object -First 1
    if (-not $p) {
        throw "No WoW Forever window found. Start the game first (process '$ProcessName', path like '$PathLike')."
    }
    $p
}

function Find-Forever {
    $roots = @()
    try {
        $reg = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft' -ErrorAction Stop
        if ($reg.InstallPath) { $roots += (Split-Path $reg.InstallPath -Parent) }
    } catch { }
    $roots += "${env:ProgramFiles(x86)}\World of Warcraft", "$env:ProgramFiles\World of Warcraft"
    foreach ($d in [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
        $r = $d.RootDirectory.FullName
        $roots += "${r}World of Warcraft", "${r}Games\World of Warcraft", "${r}Program Files (x86)\World of Warcraft"
    }
    $roots | Where-Object { $_ } | ForEach-Object { Join-Path $_ '_forever_' } |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}

# WoW must be in plain Windowed mode. Returns $null when fine, otherwise a message.
function Test-DisplayMode {
    param([string]$Forever)
    $cfg = Join-Path $Forever 'WTF\Config.wtf'
    if (-not (Test-Path $cfg)) { return $null }
    $t = Get-Content $cfg -Raw
    if ($t -match 'SET gxWindow "0"') { return 'WoW is in Fullscreen mode. Set System > Graphics > Display Mode to "Windowed".' }
    if ($t -match 'SET gxMaximize "1"') { return 'WoW is in "Windowed (Fullscreen)". Set System > Graphics > Display Mode to plain "Windowed".' }
    $null
}

# Writes the two display settings. Only works while the game is closed (it rewrites the file on exit).
function Set-WindowedMode {
    param([string]$Forever)
    $cfg = Join-Path $Forever 'WTF\Config.wtf'
    if (-not (Test-Path $cfg)) { return $false }
    if (Get-Process -Name $ProcessName -ErrorAction SilentlyContinue) { Write-Warning 'Close WoW first; it overwrites its settings when it exits.'; return $false }
    $lines = @(Get-Content $cfg)
    foreach ($kv in @(@('gxWindow', '1'), @('gxMaximize', '0'))) {
        $pat = '^SET ' + $kv[0] + ' '
        if ($lines -match $pat) { $lines = $lines | ForEach-Object { if ($_ -match $pat) { 'SET {0} "{1}"' -f $kv[0], $kv[1] } else { $_ } } }
        else { $lines += 'SET {0} "{1}"' -f $kv[0], $kv[1] }
    }
    Set-Content $cfg $lines -Encoding ascii
    $true
}

# The monitor options you passed, so background spans use the same ones.
function Get-OptionString {
    $o = ''
    if ($Monitors)    { $o += ' -Monitors ' + ($Monitors -join ',') }
    if ($GameMonitor) { $o += ' -GameMonitor ' + $GameMonitor }
    $o
}

# Windows scaling differs between monitors (100% vs 150%...): the stretched window can end up off.
function Get-DpiWarning {
    $d = @(Get-Screens | ForEach-Object { $b = $_.Screen.Bounds; [WA]::Dpi($b.X + 10, $b.Y + 10) } | Where-Object { $_ -gt 0 } | Select-Object -Unique)
    if ($d.Count -gt 1) {
        return ('Your monitors use different Windows display scaling ({0}%). Set them all to the same value (Settings > System > Display) or the stretched window may be the wrong size.' -f (($d | ForEach-Object { [int]($_ / 0.96) }) -join '% / '))
    }
    $null
}

# Run 'span' in a fresh PowerShell so monitor changes since this one started are seen.
function Invoke-SpanFresh {
    $cmd = "& '$PSCommandPath' span" + (Get-OptionString)
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $cmd
    $out
}

function Get-StartupLink { Join-Path ([Environment]::GetFolderPath('Startup')) 'WideAzeroth Watch.lnk' }

function Get-Screens {
    $i = 0
    [System.Windows.Forms.Screen]::AllScreens |
        Sort-Object { $_.Bounds.X }, { $_.Bounds.Y } |
        ForEach-Object { $i++; [pscustomobject]@{ Number = $i; Screen = $_ } }
}

function Show-Screens {
    Get-Screens | ForEach-Object {
        $b = $_.Screen.Bounds
        '{0}: {1}  {2}x{3} at ({4},{5}){6}' -f $_.Number, $_.Screen.DeviceName, $b.Width, $b.Height, $b.X, $b.Y,
            $(if ($_.Screen.Primary) { '  [primary]' } else { '' })
    }
}

function Write-WavLayout {
    param([string]$Path, [int]$W, [int]$H, [int]$Gx, [int]$Gy, [int]$Gw, [int]$Gh)
    $dir = Split-Path $Path
    if (-not (Test-Path $dir)) { Write-Warning "WideAzerothView addon folder not found at $dir - skipped writing the layout."; return }
    $lua = "-- Written by WideAzeroth.ps1 on $(Get-Date -Format s). Delete or edit freely.`r`n" +
           "WAVLayout = { W = $W, H = $H, gx = $Gx, gy = $Gy, gw = $Gw, gh = $Gh }`r`n"
    Set-Content -Path $Path -Value $lua -Encoding utf8
}

function Invoke-Span {
    $p = Get-WowWindow
    $h = $p.MainWindowHandle
    $warn = Test-DisplayMode (Split-Path $p.Path)
    if ($warn) { Write-Warning $warn }
    $dpiWarn = Get-DpiWarning
    if ($dpiWarn) { Write-Warning $dpiWarn }
    $all = @(Get-Screens)
    $chosen = if ($Monitors) { @($all | Where-Object { $Monitors -contains $_.Number }) } else { $all }
    if ($chosen.Count -eq 0) { throw "No matching monitors. Run: .\WideAzeroth.ps1 list" }

    $left   = ($chosen | ForEach-Object { $_.Screen.Bounds.Left   } | Measure-Object -Minimum).Minimum
    $top    = ($chosen | ForEach-Object { $_.Screen.Bounds.Top    } | Measure-Object -Minimum).Minimum
    $right  = ($chosen | ForEach-Object { $_.Screen.Bounds.Right  } | Measure-Object -Maximum).Maximum
    $bottom = ($chosen | ForEach-Object { $_.Screen.Bounds.Bottom } | Measure-Object -Maximum).Maximum

    # Save the original state once, so repeated 'span' runs never overwrite it.
    if (-not (Test-Path $stateFile)) {
        $r = New-Object WA+RECT
        [void][WA]::GetWindowRect($h, [ref]$r)
        New-Item -ItemType Directory -Force $stateDir | Out-Null
        $style0 = [WA]::GetWindowLong($h, $GWL_STYLE)
        $sl = $r.Left; $st = $r.Top; $sw = $r.Right - $r.Left; $sh = $r.Bottom - $r.Top
        # If the window is already stretched (borderless, or bigger than the main monitor),
        # that is not a good "original". Save a normal window on the main monitor instead.
        $pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        if (($style0 -band $WS_CAPTION) -eq 0 -or $sw -gt $pb.Width -or $sh -gt $pb.Height) {
            $sw = [int]($pb.Width * 0.8); $sh = [int]($pb.Height * 0.8)
            $sl = $pb.Left + [int](($pb.Width - $sw) / 2); $st = $pb.Top + [int](($pb.Height - $sh) / 2)
            $style0 = $style0 -bor $WS_CAPTION -bor $WS_THICKFRAME
        }
        [pscustomobject]@{ Style = $style0; Left = $sl; Top = $st; Width = $sw; Height = $sh } |
            ConvertTo-Json | Set-Content $stateFile -Encoding utf8
    }

    if ([WA]::IsIconic($h) -or [WA]::IsZoomed($h)) { [void][WA]::ShowWindow($h, $SW_RESTORE) }
    $style = [WA]::GetWindowLong($h, $GWL_STYLE)
    $style = $style -band (-bnot ($WS_CAPTION -bor $WS_THICKFRAME))
    [void][WA]::SetWindowLong($h, $GWL_STYLE, $style)
    [void][WA]::SetWindowPos($h, [IntPtr]::Zero, $left, $top, ($right - $left), ($bottom - $top),
                             ($SWP_NOZORDER -bor $SWP_FRAMECHANGED))
    "Spanned WoW across monitor(s) {0}: {1}x{2} at ({3},{4})" -f (($chosen.Number) -join ','), ($right - $left), ($bottom - $top), $left, $top

    # Tell the addon where the game monitor is inside the window (pixels from the window's
    # top-left corner), so any mix of monitor sizes and positions works.
    $game = if ($GameMonitor) { $chosen | Where-Object { $_.Number -eq $GameMonitor } | Select-Object -First 1 }
            else { $chosen | Where-Object { $_.Screen.Primary } | Select-Object -First 1 }
    if (-not $game) { $game = $chosen | Select-Object -First 1 }
    $gb = $game.Screen.Bounds
    Write-WavLayout -Path (Join-Path (Split-Path $p.Path) 'Interface\AddOns\WideAzerothView\Layout.lua') `
        -W ($right - $left) -H ($bottom - $top) `
        -Gx ($gb.Left - $left) -Gy ($gb.Top - $top) -Gw $gb.Width -Gh $gb.Height
    "Game monitor: {0} ({1}x{2}). Type /reload in WoW to apply." -f $game.Number, $gb.Width, $gb.Height
}

switch ($Mode) {
    'list' { Show-Screens }

    'status' {
        Show-Screens
        try {
            $p = Get-WowWindow
            $r = New-Object WA+RECT
            [void][WA]::GetWindowRect($p.MainWindowHandle, [ref]$r)
            "WoW window: {0}x{1} at ({2},{3})" -f ($r.Right - $r.Left), ($r.Bottom - $r.Top), $r.Left, $r.Top
        } catch { $_.Exception.Message }
        if (Test-Path $stateFile) { 'Saved restore state: yes' } else { 'Saved restore state: no' }
    }

    'span' { Invoke-Span }

    'watch' {
        "Watching for WoW Forever. Leave this window open; press Ctrl+C to stop."
        $done = $null; $sig = $null
        while ($true) {
            $p = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
                 Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.Path -like $PathLike } |
                 Select-Object -First 1
            $now = [WA]::Signature()
            if (-not $p) { $done = $null }
            elseif ($done -ne $p.Id) {
                Start-Sleep -Seconds 4   # let the game finish creating its window
                try { Invoke-SpanFresh; $done = $p.Id; $sig = [WA]::Signature() } catch { $_.Exception.Message }
            }
            elseif ($sig -and $now -ne $sig) {
                # A monitor was plugged in, unplugged or changed resolution: stretch again.
                Start-Sleep -Seconds 4       # let Windows finish rearranging
                try { Invoke-SpanFresh; $sig = [WA]::Signature(); "Monitors changed - spanned again." } catch { $_.Exception.Message }
            }
            Start-Sleep -Seconds 2
        }
    }

    'diagnose' {
        "WideAzeroth diagnostics - $(Get-Date -Format s)"
        "Monitors:"
        Get-Screens | ForEach-Object {
            $b = $_.Screen.Bounds
            '  {0}: {1}x{2} at ({3},{4}){5}  scaling {6}%' -f $_.Number, $b.Width, $b.Height, $b.X, $b.Y,
                $(if ($_.Screen.Primary) { ' [primary]' } else { '' }), [int]([WA]::Dpi($b.X + 10, $b.Y + 10) / 0.96)
        }
        $w = Get-DpiWarning; if ($w) { "  WARNING: $w" }
        try {
            $p = Get-WowWindow
            $r = New-Object WA+RECT
            [void][WA]::GetWindowRect($p.MainWindowHandle, [ref]$r)
            $st = [WA]::GetWindowLong($p.MainWindowHandle, $GWL_STYLE)
            'WoW window: {0}x{1} at ({2},{3}), borders: {4}' -f ($r.Right - $r.Left), ($r.Bottom - $r.Top), $r.Left, $r.Top, $(if ($st -band $WS_CAPTION) { 'yes' } else { 'no' })
            $fv = Split-Path $p.Path
        } catch { 'WoW window: not running'; $fv = Find-Forever }
        if ($fv) {
            "WoW folder: $fv"
            $m = Test-DisplayMode $fv; if ($m) { "Display mode: PROBLEM - $m" } else { 'Display mode: ok (Windowed)' }
            $lp = Join-Path $fv 'Interface\AddOns\WideAzerothView\Layout.lua'
            if (Test-Path $lp) { 'Layout.lua: ' + ((Get-Content $lp | Where-Object { $_ } | Select-Object -Last 1)) } else { 'Layout.lua: missing (addon not installed, or never spanned)' }
            $toc = Join-Path $fv 'Interface\AddOns\WideAzerothView\WideAzerothView.toc'
            if (Test-Path $toc) { 'Addon: ' + ((Get-Content $toc | Where-Object { $_ -like '## Version*' }) -join '') } else { 'Addon: NOT INSTALLED' }
        } else { 'WoW Forever folder: not found' }
        $watchers = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*WideAzeroth.ps1*watch*' -and $_.ProcessId -ne $PID })
        'Watcher running: ' + $(if ($watchers.Count) { 'yes' } else { 'no' })
        'Starts with Windows: ' + $(if (Test-Path (Get-StartupLink)) { 'yes' } else { 'no' })
        'Saved restore state: ' + $(if (Test-Path $stateFile) { 'yes' } else { 'no' })
    }

    'fixconfig' {
        $fv = Find-Forever
        if (-not $fv) { throw "Couldn't find a WoW Forever install." }
        if (Set-WindowedMode $fv) { "WoW set to Windowed mode." }
    }

    'play' {
        $fv = Find-Forever
        if ($fv) {
            $w = Test-DisplayMode $fv
            if ($w -and -not (Get-Process -Name $ProcessName -ErrorAction SilentlyContinue)) {
                if (Set-WindowedMode $fv) { "Switched WoW to Windowed mode." }
            }
        }
        $running = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Where-Object { $_.Path -like $PathLike }
        if (-not $running) {
            $exe = if ($fv) { Join-Path $fv 'Wow.exe' }
            if ($exe -and (Test-Path $exe)) { "Starting WoW Forever..."; Start-Process $exe -WorkingDirectory $fv }
            else { "Start WoW Forever yourself (Battle.net); this window spans it as soon as it appears." }
        }
        $until = (Get-Date).AddMinutes(5)
        while ((Get-Date) -lt $until) {
            $p = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
                 Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.Path -like $PathLike } | Select-Object -First 1
            if ($p) { Start-Sleep -Seconds 4; try { Invoke-Span; break } catch { $_.Exception.Message } }
            Start-Sleep -Seconds 2
        }
    }

    'autostart' {
        New-Item -ItemType Directory -Force $stateDir | Out-Null
        $copy = Join-Path $stateDir 'WideAzeroth.ps1'
        if ($PSCommandPath -ne $copy) { Copy-Item $PSCommandPath $copy -Force }
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut((Get-StartupLink))
        $lnk.TargetPath = (Get-Command powershell.exe).Source
        $lnk.Arguments = '-WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -Command "& ''' + $copy + ''' watch' + (Get-OptionString) + '"'
        $lnk.WindowStyle = 7
        $lnk.Description = 'Stretches WoW Forever across your monitors whenever it starts (WideAzeroth)'
        $lnk.Save()
        # Start it now too, so this session is covered.
        Start-Process powershell.exe -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -Command "& ''' + $copy + ''' watch' + (Get-OptionString) + '"')
        "Done. The watcher starts hidden every time you log in to Windows, and is running now. Undo: NoAutostart.cmd"
    }

    'noautostart' {
        $l = Get-StartupLink
        if (Test-Path $l) { Remove-Item $l -Force }
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
            Where-Object { $_.CommandLine -like '*WideAzeroth.ps1*watch*' -and $_.ProcessId -ne $PID } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
        "Autostart removed and the watcher stopped."
    }

    'restore' {
        if (-not (Test-Path $stateFile)) { throw "Nothing to restore (no saved state at $stateFile)." }
        $p = Get-WowWindow
        $h = $p.MainWindowHandle
        $s = Get-Content $stateFile -Raw | ConvertFrom-Json
        # Older versions could save a stretched size; clamp to the main monitor and keep the frame.
        $pb = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        if ($s.Width -gt $pb.Width -or $s.Height -gt $pb.Height) {
            $s.Width = [int]($pb.Width * 0.8); $s.Height = [int]($pb.Height * 0.8)
            $s.Left = $pb.Left + [int](($pb.Width - $s.Width) / 2); $s.Top = $pb.Top + [int](($pb.Height - $s.Height) / 2)
        }
        if (([int]$s.Style -band $WS_CAPTION) -eq 0) { $s.Style = [int]$s.Style -bor $WS_CAPTION -bor $WS_THICKFRAME }
        [void][WA]::SetWindowLong($h, $GWL_STYLE, [int]$s.Style)
        [void][WA]::SetWindowPos($h, [IntPtr]::Zero, [int]$s.Left, [int]$s.Top, [int]$s.Width, [int]$s.Height,
                                 ($SWP_NOZORDER -bor $SWP_FRAMECHANGED))
        Remove-Item $stateFile -Force
        $lp = Join-Path (Split-Path $p.Path) 'Interface\AddOns\WideAzerothView\Layout.lua'
        if (Test-Path $lp) { Set-Content $lp "-- Cleared by WideAzeroth.ps1 restore.`r`nWAVLayout = nil`r`n" -Encoding utf8 }
        "Restored WoW window to {0}x{1} at ({2},{3})" -f $s.Width, $s.Height, $s.Left, $s.Top
    }
}
