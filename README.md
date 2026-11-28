# WideAzeroth

Use extra monitors with **WoW Forever**. The game stays on one monitor, and your menus
(map, bags, character, journals, minimap, quest tracker, chat, ...) open on the others.
Works with any monitor sizes, and the game can be on the left, right, top or bottom.

It's a small Windows PowerShell script plus an addon. No downloads, no background app, no
game-memory access. Everything is plain text you can read.

> **Status: early test version (0.8).** It has been run on one setup (two 2560x1440 monitors,
> game on the left). Other arrangements are written but untested, so please report what
> happens on yours.

## Quick start

1. **Install the addon.** Double-click `Install.cmd`. It finds your Forever install and copies
   `WideAzerothView` into `...\_forever_\Interface\AddOns`. If it can't find the game, run
   `.\Install.ps1 -WowPath "D:\Games\World of Warcraft"` in PowerShell, or copy the
   `WideAzerothView` folder there yourself.
2. In WoW: **System > Graphics > Display Mode = Windowed** (not "Windowed (Fullscreen)"). Log in.
3. **Span the window.** Double-click `Span.cmd`. The window now covers all your monitors.
4. In WoW, type **`/reload`**.

The game now fills your main monitor. Menus you open appear on the other monitor and
remember where you put them. Repeat steps 3 and 4 after every game restart.

To choose which monitor the game uses, or to use only some monitors, run in PowerShell:

```powershell
.\WideAzeroth.ps1 list                    # monitors and their numbers
.\WideAzeroth.ps1 span -GameMonitor 2     # game on monitor 2
.\WideAzeroth.ps1 span -Monitors 1,3      # only use monitors 1 and 3
```

`Restore.cmd` (or `.\WideAzeroth.ps1 restore`) puts the window back the way it was.

## Linux / Wine

The addon is plain Lua, so it works the same under Wine/Proton/Lutris. Copy the
`WideAzerothView` folder into the game's `Interface/AddOns` folder inside your Wine prefix
(for example `.../drive_c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`).
`Install.cmd`, `Span.cmd` and the PowerShell script are Windows-only; use the shell script instead.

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
sessions the script may not work; use your compositor's window rules instead and `/wav side` and
`/wav split` in-game. This path is untested on real Linux setups, so please report what happens.

## Using it

- **Shift-drag** a menu from its top edge to move it. The position is remembered.
- **Corner grip** (bottom-right of a menu) resizes it.
- Windows you haven't placed yet open on the other monitor automatically.

| Command | What it does |
|---|---|
| `/wav` | Open the settings window (monitor side, size, map pin, chat, reset) |
| `/wav info` | Show the layout and where it came from |
| `/wav side left\|right\|top\|bottom` | Manual mode: which side the game is on |
| `/wav split <percent>` | Manual mode: how much of the window the game fills |
| `/wav auto` | Use the layout from the span script again |
| `/wavp hud` | Arrange minimap and trackers on the other monitor |
| `/wavp chat [main]` | Put chat on the other monitor (or keep it on the main one) |
| `/wavp route list\|on\|off\|<Frame> main\|offhand\|auto` | Where new windows open |
| `/wavp pos <Frame> <x> <y>` | Place a window by number |
| `/wavp scale <Frame> <0.4-1.6>` | Resize a window |
| `/wavp line` | Show a guide line at the edge of the game area |
| `/wavp bring` | Bring windows that are off-screen back |
| `/wavp where` | List open panels and whether WideAzeroth manages them |
| `/wavp pin <Frame> on\|off` | Keep a window open and in place (the map is pinned by default) |
| `/wavp recover` | Clear every saved position and size |
| `/wav off` then `/reload` | Turn the layout off |

`/fstack` in WoW shows a window's frame name for the commands above.

## Troubleshooting

- **Game doesn't shrink to one monitor:** run `/wav info`. If it says "manual", run
  `/wav auto`; if there's no layout, run `Span.cmd` again, then `/reload`.
- **Menus are in odd places or huge:** `/wavp recover`, then `/reload`.
- **A menu keeps snapping back:** tell us which one (see Feedback).
- **Window didn't span:** WoW must be in plain "Windowed" mode and running when you
  start `Span.cmd`. If PowerShell blocks scripts, `Span.cmd` already bypasses that.
- **Remove everything:** run `Restore.cmd`, then delete the `WideAzerothView` folder from AddOns.

## Optional addons it plays well with

These are separate projects with their own licenses and are **not** included. Get them from
their official pages (CurseForge/Wago); WideAzeroth only moves their windows if they're present:

- **Questie** + **QuestieDB** (use the *Forever* build of QuestieDB): quest tracker and map pins.
- **DungeonJournal** (ForeverDungeonJournal): dungeon and boss journal.

## How it works, in one paragraph

`WideAzeroth.ps1` removes the WoW window's borders, sizes it to cover your monitors, and
writes your game monitor's exact pixel rectangle to `WideAzerothView\Layout.lua`. The addon
reads that file, squeezes the 3D world and the HUD into that rectangle, and moves menus
into the free area. Source: `WideAzeroth.ps1` (about 150 lines) and the files in `WideAzerothView`.

## License

MIT (see `LICENSE`). This covers WideAzeroth only. Questie, QuestieDB and DungeonJournal
are separate projects with their own licenses.

## Feedback

When something goes wrong, run `/wav info` and include its output, your monitor sizes and
arrangement, and any Lua error text.

