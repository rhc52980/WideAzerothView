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
  .\WideAzeroth.ps1 restore           # put the window back how it was
  .\WideAzeroth.ps1 status
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('span', 'restore', 'status', 'list')]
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

    'span' {
        $p = Get-WowWindow
        $h = $p.MainWindowHandle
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
