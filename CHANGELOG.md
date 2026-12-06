# Changelog

## 1.0.1
- Maintenance release: README links the CurseForge page; automatic CurseForge uploads.

## 1.0
- `/wav diagnose` (and a button in settings) shows a copy-and-paste summary; `WideAzeroth.ps1 diagnose` does the same for the Windows side.
- "Fix my layout" button: resets positions and settings, then reloads.
- Monitor changes while playing (plugging or unplugging a screen, resolution change): the watcher stretches the window again and the UI reloads once to pick up the new layout.
- Warns when your monitors use different Windows display scaling.
- Automatic start: `Autostart.cmd` runs a hidden watcher that stretches the game every time it starts; `Watch.cmd` is the visible version.
- `Play.cmd`: sets Windowed mode, starts the game and stretches it.
- The installer finds the game on any drive, checks the display mode and offers automatic start.
- In-game red banner when the window isn't stretched; the UI reloads itself once when it becomes stretched.
- Window positions are kept per monitor setup (and optionally per character).
- Lock windows, saved layouts, new settings-window options.

## 0.9
- Settings window, smoother dragging, windows kept inside the monitors, `/wavp bring`, chat and windows restored at login.

## 0.8
- Map pinned in place, restore-bug fixes.
