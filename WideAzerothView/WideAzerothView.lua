-- WideAzerothView core: confine the game world + HUD to one rectangle of a window that is
-- stretched across several monitors. Works for any monitor sizes and any side.
--
-- Where the game rectangle comes from (first match wins):
--   1. Layout.lua, written by WideAzeroth.ps1 when you run "span": exact pixel rectangle of
--      the monitor you chose, so different-sized monitors just work.
--   2. Manual settings: /wav side left|right|top|bottom  and  /wav split <percent>.
local _, WAV = ...
WAV = WAV or {}
WAVDB = WAVDB or {}
WAV.Print = function(...) print("|cff66ccffWideAzerothView:|r", ...) end

local function Enabled() return WAVDB.enabled ~= false end

-- WorldFrame lives in a virtual coordinate space (e.g. 768 units tall on a 1440 px window).
-- Capture its full-window height once, before we shrink it, to convert pixels -> units.
local FULL_H, PH_AT_CAPTURE
local function Capture()
  if FULL_H then return end
  local _, ph = GetPhysicalScreenSize()
  FULL_H, PH_AT_CAPTURE = WorldFrame:GetHeight(), ph
end

-- World units per physical pixel.
function WAV.UPP()
  Capture()
  local _, ph = GetPhysicalScreenSize()
  return FULL_H / ph
end

-- Game rectangle in physical pixels, measured from the window's top-left corner.
-- Returns: W, H, gx, gy, gw, gh, source
function WAV.GameRect()
  local W, H = GetPhysicalScreenSize()
  local L = WAVLayout
  if L and not WAVDB.ignoreLayout and L.W == W and L.H == H and L.gw and L.gh then
    return W, H, L.gx, L.gy, L.gw, L.gh, "Layout.lua (from the span script)"
  end
  -- Manual mode only when the user asked for it (/wav side, /wav split); otherwise a window
  -- that is clearly spanned across two monitors is auto-detected, and anything else is left alone.
  local manual = WAVDB.manual or WAVDB.ignoreLayout or WAVDB.side ~= nil
  local wide = (W / H) >= 2.9   -- two 16:9 monitors side by side is ~3.55
  if not manual and not wide then
    return W, H, 0, 0, W, H, "none"   -- normal window: do nothing
  end
  local src = manual and "manual" or "auto-detected (very wide window, game on the left half)"
  local f = math.min(0.95, math.max(0.2, WAVDB.fraction or 0.5))
  local side = WAVDB.side or "left"
  if side == "right" then return W, H, W * (1 - f), 0, W * f, H, src
  elseif side == "top" then return W, H, 0, 0, W, H * f, src
  elseif side == "bottom" then return W, H, 0, H * (1 - f), W, H * f, src
  end
  return W, H, 0, 0, W * f, H, src
end

-- True when the addon is actually rearranging the screen (layout file, manual, or wide window).
function WAV.Managing()
  local src = select(7, WAV.GameRect())
  return src ~= "none"
end

-- Largest free region outside the game rectangle (where panels go).
-- Returns: x, y (top-left of that region in UIParent units, relative to UIParent's top-left),
--          side ("left"|"right"|"top"|"bottom"), width and height of the region in UIParent units.
function WAV.OffhandOrigin()
  local W, H, gx, gy, gw, gh = WAV.GameRect()
  local free = { left = gx, right = W - (gx + gw), top = gy, bottom = H - (gy + gh) }
  local best, bv = "right", -1
  for _, k in ipairs({ "right", "left", "bottom", "top" }) do
    if free[k] > bv then best, bv = k, free[k] end
  end
  local ox, oy, rw, rh
  if best == "left" then ox, oy, rw, rh = 0, 0, gx, H
  elseif best == "right" then ox, oy, rw, rh = gx + gw, 0, W - (gx + gw), H
  elseif best == "top" then ox, oy, rw, rh = 0, 0, W, gy
  else ox, oy, rw, rh = 0, gy + gh, W, H - (gy + gh) end
  local k = WAV.UPP() / UIParent:GetEffectiveScale()   -- pixels -> UIParent units
  return (ox - gx) * k, -(oy - gy) * k, best, rw * k, rh * k
end

local function Apply()
  if InCombatLockdown() or not Enabled() then return end
  Capture()
  if not WAV.Managing() then
    -- Normal window: leave the screen alone, but tell a new user once how to get going.
    if not WAV.hinted then
      WAV.hinted = true
      WAV.Print("the game window isn't stretched across several monitors, so nothing is moved. See the README (Span.cmd on Windows, span-wow.sh on Linux), or /wav side left|right|top|bottom to force it.")
    end
    return
  end
  local _, ph = GetPhysicalScreenSize()
  if PH_AT_CAPTURE and ph ~= PH_AT_CAPTURE then
    if not WAV.warnedResize then
      WAV.warnedResize = true
      WAV.Print("the window height changed since login; type /reload so the layout can be recalculated.")
    end
    return
  end
  local _, _, gx, gy, gw, gh = WAV.GameRect()
  local u = WAV.UPP()

  -- WorldFrame is anchored to the screen only (not to UIParent), so there is no circular
  -- anchor when UIParent is then anchored to WorldFrame.
  WorldFrame:ClearAllPoints()
  WorldFrame:SetPoint("TOPLEFT", nil, "TOPLEFT", gx * u, -gy * u)
  WorldFrame:SetPoint("BOTTOMRIGHT", nil, "TOPLEFT", (gx + gw) * u, -(gy + gh) * u)

  UIParent:ClearAllPoints()
  UIParent:SetPoint("TOPLEFT", WorldFrame, "TOPLEFT", 0, 0)
  UIParent:SetPoint("BOTTOMRIGHT", WorldFrame, "BOTTOMRIGHT", 0, 0)
  WAV.layoutReady = true   -- scale and anchors are now final; safe to compute panel positions
  if WAV.OnLayoutChanged then WAV.OnLayoutChanged() end
end
WAV.Apply = Apply

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_REGEN_ENABLED" }) do
  ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then Capture() end   -- before anything is shrunk
  C_Timer.After(0.2, Apply)
end)

SLASH_WIDEAZEROTHVIEW1 = "/wav"
SlashCmdList.WIDEAZEROTHVIEW = function(msg)
  local cmd, arg = msg:match("^(%S*)%s*(.-)$")
  cmd = cmd:lower(); arg = arg:lower()
  if cmd == "split" and tonumber(arg) then
    WAVDB.fraction = math.min(0.95, math.max(0.2, tonumber(arg) / 100))
    WAVDB.manual = true
    WAVDB.ignoreLayout = true   -- manual numbers win over the span script's layout
    Apply(); WAV.Print("game area is now " .. arg .. "% of the window (manual mode).")
  elseif cmd == "side" and (arg == "left" or arg == "right" or arg == "top" or arg == "bottom") then
    WAVDB.side = arg; WAVDB.manual = true; WAVDB.ignoreLayout = true
    Apply(); WAV.Print("game area is on the " .. arg .. " side (manual mode).")
  elseif cmd == "auto" then
    WAVDB.manual = false; WAVDB.side = nil; WAVDB.ignoreLayout = false
    Apply(); WAV.Print("using the layout from the span script when available.")
  elseif cmd == "info" or cmd == "debug" then
    local W, H, gx, gy, gw, gh, src = WAV.GameRect()
    WAV.Print(("window %dx%d px | game area %dx%d at (%d,%d) | source: %s"):format(W, H, gw, gh, gx, gy, src))
    local _, _, side = WAV.OffhandOrigin()
    WAV.Print(("panels go to the %s side | units per pixel %.4f | UIParent scale %.3f"):format(side, WAV.UPP(), UIParent:GetEffectiveScale()))
  elseif cmd == "off" then
    WAVDB.enabled = false; WAV.Print("disabled. Type /reload to restore the full window.")
  elseif cmd == "on" then
    WAVDB.enabled = true; Apply(); WAV.Print("enabled.")
  elseif (cmd == "" or cmd == "settings" or cmd == "options") and WAV.ToggleSettings then
    WAV.ToggleSettings()
  else
    WAV.Print("/wav                         - open the settings window")
    WAV.Print("/wav info                    - show the current layout")
    WAV.Print("/wav side left|right|top|bottom - which side of the window the game is on")
    WAV.Print("/wav split <percent>         - how much of the window the game fills (default 50)")
    WAV.Print("/wav auto                    - use the span script's exact monitor layout")
    WAV.Print("/wav off | /wav on           - toggle (off needs /reload)")
  end
end
