# WideAzeroth for WoW Forever

**Multi-monitor layout for World of Warcraft Forever** (the `_forever_` client, Interface 16001).
The game stays on one monitor and your menus (map, bags, character, journals, minimap, quest
tracker, chat and more) open on your other monitors, where you place them once and they stay.

- Works with any monitor sizes. The game can be on the left, right, top or bottom.
- A small Windows PowerShell script plus an in-game addon (`WideAzerothView`). Plain text you can read.
- Starts by itself: the game is stretched across your monitors every time it launches.
- Remembers window positions per monitor setup. Keeps the map open and in place.
- Settings window (`/wav`), saved layouts, window lock, diagnostics, one-click "Fix my layout".

![WoW Forever on the left monitor, with the map, bags, journal and trackers on the others](art/screenshot.png)

> **Unofficial.** Not made by or affiliated with Blizzard Entertainment. It uses only ordinary Windows
> window functions and the game's normal addon features. It does not read game memory, inject code,
> send input or use the network. **Status: early version (1.0.1).** Tested on one setup (two 2560x1440
> monitors, game on the left). Other arrangements are written but untested, so please
> [open an issue](https://github.com/rhc52980/WideAzerothView/issues) and say what happens on yours.

## Requirements

- Windows 10 or 11 (Linux/Wine: see below) and **WoW Forever** installed.
- Two or more monitors.
- WoW set to **System > Graphics > Display Mode = Windowed** (not "Windowed (Fullscreen)").
  `Play.cmd` can set this for you while the game is closed.

## Install (about two minutes)

**Easiest for just the in-game addon:** get it from [CurseForge](https://www.curseforge.com/wow/addons/wideazerothview)
with the CurseForge app. That installs only the addon. To stretch the game across your monitors you
still need the helper script, so use the full zip below if you want that part.

**Full install (addon + stretch helper):**

1. Download the latest zip from the [Releases](https://github.com/rhc52980/WideAzerothView/releases) page and unzip it anywhere.
   Before unzipping, right-click the zip, choose **Properties**, tick **Unblock** at the bottom and
   press OK. (Windows marks downloaded files, and without this it may show a "Windows protected your
   PC" warning when you run the `.cmd` files. If it appears anyway, choose *More info > Run anyway*:
   everything in the zip is plain text you can read first.) To check the download, compare its
   SHA-256 (`Get-FileHash .\WideAzeroth-1.0.zip`) with the `.sha256` file on the release page.
2. Double-click **`Install.cmd`**. It finds your WoW Forever install, copies the addon into
   `...\World of Warcraft\_forever_\Interface\AddOns\WideAzerothView`, and checks your display mode.
3. When it asks *"Stretch the game across your monitors automatically every time it starts?"*,
   answer **Y**. (This puts a small hidden helper in your Windows startup. Undo any time with
   `NoAutostart.cmd`.)
4. Start WoW. A few seconds after it opens, the window stretches across your monitors and the UI
   reloads once by itself. Menus you open now appear on the other monitor.

If the installer can't find the game, run this in PowerShell instead:

```powershell
.\Install.ps1 -WowPath "D:\Games\World of Warcraft"
```

### Don't want it running in the background?

Skip the automatic start and use one of these each time you play:

| File | What it does |
|---|---|
| `Play.cmd` | Switches WoW to Windowed mode, starts the game and stretches it |
| `Span.cmd` | Stretches an already running game window once, then type `/reload` in WoW |
| `Watch.cmd` | Same as the automatic helper, but visible; leave it open while you play |
| `Restore.cmd` | Puts the window back the way it was |
| `Autostart.cmd` / `NoAutostart.cmd` | Turn the automatic helper on or off |

## Using it

- **Shift-drag** a menu from its top edge to move it. The position is remembered.
- **Corner grip** (bottom-right of a menu) resizes it.
- Menus you haven't placed yet open on the other monitor automatically.
- Type **`/wav`** for the settings window: game side and size, pin the map, chat placement, lock windows,
  saved layouts (for example "questing" and "raid"), **Fix my layout**, and a diagnostics button.
- Positions are kept per monitor setup. Change monitors or resolution and a fresh set starts;
  go back and your old one returns. You can also keep positions per character.
- If the window isn't stretched, a red banner in the game tells you what to run.

### Choosing which monitor the game uses

```powershell
.\WideAzeroth.ps1 list                    # monitors and their numbers
.\WideAzeroth.ps1 span -GameMonitor 2     # game on monitor 2
.\WideAzeroth.ps1 span -Monitors 1,3      # only use monitors 1 and 3
.\WideAzeroth.ps1 autostart -GameMonitor 2   # make the automatic helper use monitor 2
```

### Commands

| Command | What it does |
|---|---|
| `/wav` | Open the settings window |
| `/wav info` | Show the layout and where it came from |
| `/wav diagnose` | Copy-and-paste summary for troubleshooting |
| `/wav fix` | Reset positions and settings, then reload |
| `/wav side left\|right\|top\|bottom` | Manual mode: which side the game is on |
| `/wav split <percent>` | Manual mode: how much of the window the game fills |
| `/wav auto` | Use the layout from the span script again |
| `/wav banner on\|off` | The "window isn't stretched" banner |
| `/wav autoreload on\|off` | Reload the UI by itself once the window gets stretched |
| `/wav off` then `/reload` | Turn the layout off |
| `/wavp hud` | Arrange minimap and trackers on the other monitor |
| `/wavp chat [main]` | Put chat on the other monitor (or keep it on the main one) |
| `/wavp route list\|on\|off\|<Frame> main\|offhand\|auto` | Where new windows open |
| `/wavp pos <Frame> <x> <y>` | Place a window by number |
| `/wavp scale <Frame> <0.4-1.6>` | Resize a window |
| `/wavp pin <Frame> on\|off` | Keep a window open and in place (the map is pinned by default) |
| `/wavp lock on\|off` | Turn Shift-drag off so nothing gets moved by accident |
| `/wavp preset save\|load\|delete <name>` | Saved window layouts |
| `/wavp bring` | Bring windows that are off-screen back |
| `/wavp where` | List open panels and whether WideAzeroth manages them |
| `/wavp line` | Show a guide line at the edge of the game area |
| `/wavp recover` | Clear every saved position and size |

`/fstack` in WoW shows a window's frame name for the commands above.

## Troubleshooting

First try **`/wav diagnose`** in the game and `.\WideAzeroth.ps1 diagnose` in PowerShell. They print
everything needed to find the cause. The settings window also has a **Fix my layout** button.

- **Red banner "window isn't stretched":** run `Play.cmd` or `Span.cmd`, or turn on `Autostart.cmd`.
- **The game stays on one monitor at launch:** the helper isn't running. Run `Autostart.cmd` once, or
  use `Play.cmd`. Check with `.\WideAzeroth.ps1 diagnose` ("Watcher running").
- **Game doesn't shrink to one monitor:** run `/wav info`. If it says "manual", run `/wav auto`;
  if there is no layout, run `Span.cmd` again, then `/reload`.
- **Menus are in odd places or huge:** `/wavp recover`, then `/reload`.
- **A window is off-screen:** `/wavp bring`.
- **Window won't stretch at all:** WoW must be in plain "Windowed" mode. Close the game and run `Play.cmd`,
  which fixes the setting. If PowerShell blocks scripts, the `.cmd` files already bypass that.
- **Changed monitors or resolution:** with the helper running, the window is stretched again and the
  UI reloads by itself. Keep Windows display scaling the same on every monitor.
- **Remove everything:** run `NoAutostart.cmd` and `Restore.cmd`, then delete the `WideAzerothView`
  folder from AddOns.

## What it changes on your computer

- Copies the addon into your game's `Interface\AddOns` folder.
- `Span`/`Play`/the helper change the WoW window's borders and size (`Restore.cmd` reverses it).
- `Play.cmd` and `.\WideAzeroth.ps1 fixconfig` edit two lines of the game's `WTF\Config.wtf`
  (`gxWindow`, `gxMaximize`), only while the game is closed.
- Automatic start adds a shortcut named `WideAzeroth Watch` in your Windows Startup folder and keeps a
  copy of the script in `%LOCALAPPDATA%\WideAzeroth`. `NoAutostart.cmd` removes both the shortcut and
  the running helper.

## Linux / Wine

The addon is plain Lua, so it works the same under Wine/Proton/Lutris. Copy the
`WideAzerothView` folder into the game's `Interface/AddOns` folder inside your Wine prefix
(for example `.../drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`).
The `.cmd` files and the PowerShell script are Windows-only; use the shell script instead.

1. Set WoW to plain **Windowed** mode (not "Windowed (Fullscreen)").
2. Install `wmctrl` and `xrandr` (and ideally `xprop`) with your package manager.
3. Start the game, then in a terminal from the `linux` folder:

```bash
./span-wow.sh --list                # monitors and their numbers
./span-wow.sh                       # span all monitors, game on the primary monitor
./span-wow.sh --game 2              # game on monitor 2
./span-wow.sh --watch               # leave running: spans the game automatically whenever it starts
./span-wow.sh --restore             # undo
```

   It finds the game window by title ("World of Warcraft"; change it with `--title`), removes the
   borders, covers your monitors, and writes `Layout.lua` into the addon. If it can't find your
   AddOns folder, pass `--addons "<path to Interface/AddOns>"`.
4. In WoW, type `/reload` (needed once so the exact layout is loaded).

Even without the script, the addon recognizes a very wide window (two monitors side by side)
and puts the game on the left half. It does nothing to a normal-sized window. On Wayland-only
sessions the script may not work; use your compositor's window rules instead, and `/wav side` and
`/wav split` in-game. The Linux path is untested on real setups, so please report what happens.

## Optional addons it plays well with

These are separate projects with their own licenses and are **not** included. Get them from
their official pages (CurseForge/Wago); WideAzeroth only moves their windows if they're present:

- **Questie** + **QuestieDB** (use the *Forever* build of QuestieDB): quest tracker and map pins.
- **DungeonJournal** (ForeverDungeonJournal): dungeon and boss journal.

## How it works, in one paragraph

`WideAzeroth.ps1` removes the WoW window's borders, sizes it to cover your monitors, and
writes your game monitor's exact pixel rectangle to `WideAzerothView\Layout.lua`. The addon
reads that file, squeezes the 3D world and the HUD into that rectangle, and moves menus
into the free area. Source: `WideAzeroth.ps1` and the files in `WideAzerothView`.

## License

MIT (see `LICENSE`). This covers WideAzeroth only. Questie, QuestieDB and DungeonJournal
are separate projects with their own licenses. World of Warcraft is a trademark of Blizzard Entertainment.

## Feedback

Open an [issue](https://github.com/rhc52980/WideAzerothView/issues) and include the output of `/wav diagnose`, your monitor sizes and
arrangement, and any Lua error text.
