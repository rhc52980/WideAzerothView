#!/usr/bin/env bash
# span-wow.sh - stretch the WoW Forever window across several monitors on Linux (X11 / XWayland).
# Linux counterpart of WideAzeroth.ps1. Needs: wmctrl, xrandr, and (optionally) xprop.
#
#   ./span-wow.sh --list                  show monitors and their numbers
#   ./span-wow.sh                         span all monitors now (game on the primary monitor)
#   ./span-wow.sh --game 2                game on monitor 2
#   ./span-wow.sh --monitors 1,3          use only monitors 1 and 3
#   ./span-wow.sh --watch                 wait for the game to start, then span it (leave running)
#   ./span-wow.sh --restore               put the window back how it was
#   ./span-wow.sh --addons "<path>"       path to the game's Interface/AddOns folder (auto-detected if omitted)
#   ./span-wow.sh --title "World of Warcraft"   window title to look for
#
# Set the game to plain Windowed mode first. Uses only standard X11 window calls: no game memory
# access, no injection, no network. Not tested on every desktop; Wayland-only sessions may not work.
set -u

TITLE="World of Warcraft"
GAME_MON=""
MONITORS=""
ADDONS=""
WATCH=0
MODE="span"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/wideazeroth"
STATE_FILE="$STATE_DIR/state"

die() { echo "span-wow: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --list) MODE="list" ;;
    --restore) MODE="restore" ;;
    --watch) WATCH=1 ;;
    --game) GAME_MON="${2:-}"; shift ;;
    --monitors) MONITORS="${2:-}"; shift ;;
    --addons) ADDONS="${2:-}"; shift ;;
    --title) TITLE="${2:-}"; shift ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

command -v wmctrl >/dev/null || die "wmctrl is required (install it with your package manager)."
command -v xrandr >/dev/null || die "xrandr is required (package: x11-xserver-utils / xorg-xrandr)."
if [ -z "${DISPLAY:-}" ]; then
  die "no X11 display found. On Wayland, run this from an XWayland session or use your compositor's window rules."
fi

# ---- monitors: "number name W H X Y primary(0/1)", sorted left-to-right then top-to-bottom ----
get_monitors() {
  xrandr --query | awk '
    / connected/ {
      prim = ($3 == "primary") ? 1 : 0
      geom = ""
      for (i = 3; i <= NF; i++) if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) { geom = $i; break }
      if (geom != "") {
        split(geom, a, /[x+]/)
        print a[3], a[4], $1, a[1], a[2], prim
      }
    }' | sort -n -k1,1 -k2,2 | awk '{ print NR, $3, $4, $5, $1, $2, $6 }'
}

MON_TABLE="$(get_monitors)"
[ -n "$MON_TABLE" ] || die "couldn't read any monitors from xrandr."

if [ "$MODE" = "list" ]; then
  echo "$MON_TABLE" | awk '{ printf "%s: %s  %sx%s at (%s,%s)%s\n", $1, $2, $3, $4, $5, $6, ($7==1 ? "  [primary]" : "") }'
  exit 0
fi

find_window() {  # prints: id x y w h   (first window whose title contains $TITLE)
  wmctrl -lG | awk -v t="$(echo "$TITLE" | tr '[:upper:]' '[:lower:]')" '
    { line = tolower($0); if (index(line, t) > 0) { print $1, $3, $4, $5, $6; exit } }'
}

find_addons_dir() {
  if [ -n "$ADDONS" ]; then echo "$ADDONS"; return; fi
  find "$HOME" -maxdepth 8 -type d -path "*_forever_/Interface/AddOns" 2>/dev/null | head -1
}

write_layout() {  # W H gx gy gw gh
  local dir; dir="$(find_addons_dir)"
  if [ -z "$dir" ] || [ ! -d "$dir/WideAzerothView" ]; then
    echo "note: WideAzerothView addon folder not found; skipped Layout.lua (the addon will auto-detect a wide window, or use /wav side and /wav split)."
    return
  fi
  cat > "$dir/WideAzerothView/Layout.lua" <<EOF
-- Written by span-wow.sh on $(date -Iseconds). Delete or edit freely.
WAVLayout = { W = $1, H = $2, gx = $3, gy = $4, gw = $5, gh = $6 }
EOF
  echo "wrote $dir/WideAzerothView/Layout.lua"
}

do_span() {
  local win; win="$(find_window)"
  [ -n "$win" ] || { echo "no window with '$TITLE' in its title found. Is the game running (in Windowed mode)?"; return 1; }
  set -- $win; local id="$1" ox="$2" oy="$3" ow="$4" oh="$5"

  # Pick the monitors to cover.
  local chosen
  if [ -n "$MONITORS" ]; then
    chosen="$(echo "$MON_TABLE" | awk -v list=",$MONITORS," 'index(list, "," $1 ",") > 0')"
  else
    chosen="$MON_TABLE"
  fi
  [ -n "$chosen" ] || die "no matching monitors. Run: $0 --list"

  local left top right bottom
  left="$(echo "$chosen" | awk 'NR==1{m=$5} $5<m{m=$5} END{print m}')"
  top="$(echo "$chosen" | awk 'NR==1{m=$6} $6<m{m=$6} END{print m}')"
  right="$(echo "$chosen" | awk '{r=$5+$3} NR==1{m=r} r>m{m=r} END{print m}')"
  bottom="$(echo "$chosen" | awk '{b=$6+$4} NR==1{m=b} b>m{m=b} END{print m}')"
  local W=$((right - left)) H=$((bottom - top))

  # Which monitor is the game monitor (default: the primary one among the chosen).
  local game
  if [ -n "$GAME_MON" ]; then
    game="$(echo "$chosen" | awk -v n="$GAME_MON" '$1 == n { print; exit }')"
  else
    game="$(echo "$chosen" | awk '$7 == 1 { print; exit }')"
  fi
  [ -n "$game" ] || game="$(echo "$chosen" | head -1)"
  set -- $game; local gw="$3" gh="$4" gx=$(($5 - left)) gy=$(($6 - top))

  # Remember the original geometry once so --restore works.
  mkdir -p "$STATE_DIR"
  [ -f "$STATE_FILE" ] || echo "$id $ox $oy $ow $oh" > "$STATE_FILE"

  wmctrl -i -r "$id" -b remove,maximized_vert,maximized_horz,fullscreen 2>/dev/null
  if command -v xprop >/dev/null; then
    xprop -id "$id" -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "2, 0, 0, 0, 0" 2>/dev/null   # no borders
  fi
  wmctrl -i -r "$id" -e "0,$left,$top,$W,$H"
  echo "spanned '$TITLE' across ${W}x${H} at ($left,$top); game monitor ${gw}x${gh} at ($gx,$gy) inside it."
  write_layout "$W" "$H" "$gx" "$gy" "$gw" "$gh"
  echo "In WoW, type /reload to apply the exact layout."
  return 0
}

do_restore() {
  [ -f "$STATE_FILE" ] || die "nothing to restore (no saved state at $STATE_FILE)."
  local win; win="$(find_window)"
  [ -n "$win" ] || die "no window with '$TITLE' in its title found."
  set -- $win; local id="$1"
  set -- $(cat "$STATE_FILE"); local ox="$2" oy="$3" ow="$4" oh="$5"
  if command -v xprop >/dev/null; then
    xprop -id "$id" -f _MOTIF_WM_HINTS 32c -set _MOTIF_WM_HINTS "2, 0, 1, 0, 0" 2>/dev/null   # borders back
  fi
  wmctrl -i -r "$id" -e "0,$ox,$oy,$ow,$oh"
  rm -f "$STATE_FILE"
  echo "restored window to ${ow}x${oh} at ($ox,$oy)."
}

case "$MODE" in
  restore) do_restore; exit $? ;;
esac

if [ "$WATCH" -eq 1 ]; then
  echo "watching for '$TITLE' ... (Ctrl+C to stop)"
  last_id=""
  while true; do
    win="$(find_window)"
    if [ -n "$win" ]; then
      set -- $win; id="$1"
      if [ "$id" != "$last_id" ]; then
        sleep 5   # let the game finish creating its window before we resize it
        do_span && last_id="$id"
      fi
    else
      last_id=""
    fi
    sleep 3
  done
else
  do_span
fi
