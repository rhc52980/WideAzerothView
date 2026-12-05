-- Extras: monitor-setup profiles, "window isn't stretched" banner with automatic reload,
-- window lock, and saved layouts (presets). Loaded after Panels.lua.
local _, WAV = ...
WAV = WAV or {}
WAVDB = WAVDB or {}

local FIELDS = { "pos", "scale", "route", "unpin" }
local activeKey

local function DeepCopy(t)
  if type(t) ~= "table" then return t end
  local c = {}
  for k, v in pairs(t) do c[k] = DeepCopy(v) end
  return c
end

-- ---------------------------------------------------------------------------------------
-- Profiles: window positions belong to one monitor setup (and optionally one character).
-- Switch monitors or resolution and a fresh set is used; switch back and your old one returns.
-- ---------------------------------------------------------------------------------------
local function LayoutBase()
  local L = WAVLayout
  if L and L.W and L.H then
    return ("%dx%d:%d,%d,%dx%d"):format(L.W, L.H, L.gx or 0, L.gy or 0, L.gw or 0, L.gh or 0)
  end
  return "default"
end

local function Activate()
  WAVDB.profiles = WAVDB.profiles or {}
  local P = WAVDB.profiles
  local base = LayoutBase()
  local key = base
  if WAVDB.perChar then
    key = base .. "|" .. (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
  end
  local old = WAVDB.profileKey

  if not old then
    -- First run of this version: whatever is saved belongs to the current setup.
    P[key] = {}
    for _, f in ipairs(FIELDS) do P[key][f] = WAVDB[f] end
  elseif not P[key] then
    P[key] = {}
    local oldBase = old:match("^[^|]*")
    if oldBase == base then
      -- Same monitors, new character: start from the previous character's windows.
      local src = P[old] or WAVDB
      for _, f in ipairs(FIELDS) do P[key][f] = DeepCopy(src[f]) end
    else
      WAV.newProfile = true   -- different monitors: start clean (HUD gets arranged below)
    end
  end

  for _, f in ipairs(FIELDS) do
    P[key][f] = P[key][f] or {}
    WAVDB[f] = P[key][f]
  end
  WAVDB.profileKey = key
  activeKey = key
end

local function Stash()
  if not activeKey then return end
  WAVDB.profiles = WAVDB.profiles or {}
  local p = WAVDB.profiles[activeKey] or {}
  for _, f in ipairs(FIELDS) do p[f] = WAVDB[f] end
  WAVDB.profiles[activeKey] = p
end

function WAV.SetPerChar(v)
  Stash()
  WAVDB.perChar = v and true or false
  WAV.Print(v and "each character will keep its own window positions after /reload."
              or "all characters will share one set of window positions after /reload.")
end

-- ---------------------------------------------------------------------------------------
-- "Window isn't stretched" banner. When the span script (or Watch.cmd) stretches the window
-- later, the UI reloads itself once so the layout is applied cleanly.
-- ---------------------------------------------------------------------------------------
function WAV.WindowMismatch()
  local L = WAVLayout
  if not L or WAVDB.ignoreLayout or WAVDB.enabled == false then return false end
  local W, H = GetPhysicalScreenSize()
  return not (L.W == W and L.H == H)
end

local banner
local function BuildBanner()
  banner = CreateFrame("Frame", "WAVBanner", UIParent)
  banner:SetSize(520, 74)
  banner:SetFrameStrata("FULLSCREEN_DIALOG")
  banner:SetPoint("TOP", UIParent, "TOP", 0, -60)
  local edge = banner:CreateTexture(nil, "BACKGROUND", nil, -2)
  edge:SetAllPoints(); edge:SetColorTexture(0.9, 0.3, 0.3, 1)
  local bg = banner:CreateTexture(nil, "BACKGROUND", nil, -1)
  bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1); bg:SetColorTexture(0.1, 0.04, 0.04, 0.95)
  local t = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  t:SetPoint("TOPLEFT", 12, -10); t:SetPoint("TOPRIGHT", -12, -10)
  t:SetJustifyH("LEFT"); t:SetSpacing(2)
  t:SetText("WideAzeroth: the game window isn't stretched across your monitors yet.\n"
         .. "Run Watch.cmd once (it does this by itself every launch), or Span.cmd now. The UI reloads automatically when it works.")
  local b = CreateFrame("Button", nil, banner)
  b:SetSize(80, 18); b:SetPoint("BOTTOMRIGHT", -8, 6)
  local bb = b:CreateTexture(nil, "BACKGROUND"); bb:SetAllPoints(); bb:SetColorTexture(0.25, 0.1, 0.1, 1)
  local bt = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); bt:SetPoint("CENTER"); bt:SetText("Hide")
  b:SetScript("OnClick", function() WAV.bannerHidden = true; banner:Hide() end)
end

local seenBad, goodTicks = false, 0
local W0, H0 = GetPhysicalScreenSize()
local lastW, lastH, stable = W0, H0, 0
C_Timer.NewTicker(1, function()
  local W, H = GetPhysicalScreenSize()
  if W ~= lastW or H ~= lastH then lastW, lastH, stable = W, H, 0 else stable = stable + 1 end
  if WAV.WindowMismatch() then
    seenBad, goodTicks = true, 0
    -- The window changed size during this session (monitor unplugged, resolution change) and
    -- has settled, but the layout in memory is the old one. The watcher rewrites Layout.lua, so
    -- reload once to read it. After the reload the "changed" test is false again: no loops.
    if (W ~= W0 or H ~= H0) and stable >= 6 and not InCombatLockdown() and WAVDB.autoReload ~= false then
      seenBad = false
      WAV.Print("the window size changed - reloading the UI to read the new monitor layout.")
      C_Timer.After(0.5, ReloadUI)
      return
    end
    if not WAV.bannerHidden and WAVDB.noBanner ~= true then
      if not banner then BuildBanner() end
      banner:Show()
    end
  else
    if banner then banner:Hide() end
    if seenBad then
      goodTicks = goodTicks + 1
      if goodTicks >= 3 and not InCombatLockdown() then
        seenBad = false
        if WAVDB.autoReload ~= false then
          WAV.Print("the window is stretched now - reloading the UI to apply the layout.")
          C_Timer.After(0.5, ReloadUI)
        else
          WAV.Print("the window is stretched now - type /reload to apply the layout.")
        end
      end
    end
  end
end)

-- ---------------------------------------------------------------------------------------
-- Presets: named copies of window positions and sizes (per monitor setup).
-- ---------------------------------------------------------------------------------------
local function Store()
  WAVDB.presets = WAVDB.presets or {}
  WAVDB.presets[activeKey or "default"] = WAVDB.presets[activeKey or "default"] or {}
  return WAVDB.presets[activeKey or "default"]
end

function WAV.PresetNames()
  local t = {}
  for n in pairs(Store()) do t[#t + 1] = n end
  table.sort(t, function(a, b) return a:lower() < b:lower() end)
  return t
end

function WAV.SavePreset(name)
  name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then WAV.Print("give the layout a name."); return false end
  Store()[name] = { pos = DeepCopy(WAVDB.pos), scale = DeepCopy(WAVDB.scale) }
  WAV.Print(("saved layout \"%s\"."):format(name))
  return true
end

function WAV.LoadPreset(name)
  local p = Store()[name]
  if not p then WAV.Print(("no layout named \"%s\"."):format(tostring(name))); return false end
  WAVDB.pos = DeepCopy(p.pos)
  WAVDB.scale = DeepCopy(p.scale)
  if WAV.ReapplyAll then WAV.ReapplyAll() end
  WAV.Print(("loaded layout \"%s\" (windows not open now move when you open them)."):format(name))
  return true
end

function WAV.DeletePreset(name)
  if Store()[name] then Store()[name] = nil; WAV.Print(("deleted layout \"%s\"."):format(name)) end
end

-- ---------------------------------------------------------------------------------------
-- Diagnostics: one block of text you can copy and paste when something looks wrong.
-- ---------------------------------------------------------------------------------------
local function CountKeys(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

function WAV.DiagnoseText()
  local out = {}
  local function add(...) out[#out + 1] = (select("#", ...) > 1) and string.format(...) or tostring((...)) end
  local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local ver, build = getMeta and getMeta("WideAzerothView", "Version") or "?", select(2, GetBuildInfo())
  add("WideAzerothView %s | game build %s", tostring(ver), tostring(build))
  local W, H = GetPhysicalScreenSize()
  add("window %dx%d px | UI scale %.3f | effective %.3f", W, H, UIParent:GetScale(), UIParent:GetEffectiveScale())
  local L = WAVLayout
  if L then add("Layout.lua: window %dx%d, game %dx%d at (%d,%d)", L.W or 0, L.H or 0, L.gw or 0, L.gh or 0, L.gx or 0, L.gy or 0)
  else add("Layout.lua: none") end
  local _, _, gx, gy, gw, gh, src = WAV.GameRect()
  add("game area %.0fx%.0f at (%.0f,%.0f) | source: %s", gw, gh, gx, gy, src)
  add("window matches layout: %s", WAV.WindowMismatch() and "NO (not stretched or layout out of date)" or "yes")
  if WAV.Managing() then
    local _, _, side = WAV.OffhandOrigin()
    add("managing: yes, other windows go to the %s side", side)
  else add("managing: no") end
  add("profile: %s | per character: %s", tostring(activeKey), WAVDB.perChar and "yes" or "no")
  add("saved positions: %d | sizes: %d | layouts: %d", CountKeys(WAVDB.pos), CountKeys(WAVDB.scale), CountKeys(Store()))
  add("enabled: %s | locked: %s | auto reload: %s | manual: %s", tostring(WAVDB.enabled ~= false),
      tostring(WAVDB.locked and true or false), tostring(WAVDB.autoReload ~= false), tostring(WAVDB.manual and true or false))
  add("map pinned: %s | route new windows: %s", tostring(not (WAVDB.unpin and WAVDB.unpin.WorldMapFrame)), tostring(WAVDB.autoroute ~= false))
  add("in combat: %s", tostring(InCombatLockdown() and true or false))
  return table.concat(out, "\n")
end

local dframe
function WAV.ShowDiagnose()
  local text = WAV.DiagnoseText()
  for line in text:gmatch("[^\n]+") do print("|cff66ccffWAV:|r " .. line) end
  if not dframe then
    dframe = CreateFrame("Frame", "WAVDiagFrame", UIParent)
    dframe:SetSize(540, 300)
    dframe:SetFrameStrata("DIALOG")
    dframe:SetPoint("CENTER", UIParent, "CENTER")
    dframe:SetMovable(true); dframe:EnableMouse(true); dframe:RegisterForDrag("LeftButton")
    dframe:SetScript("OnDragStart", function(self) self:StartMoving() end)
    dframe:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local e = dframe:CreateTexture(nil, "BACKGROUND", nil, -2); e:SetAllPoints(); e:SetColorTexture(0.45, 0.5, 0.65, 1)
    local b = dframe:CreateTexture(nil, "BACKGROUND", nil, -1)
    b:SetPoint("TOPLEFT", 1, -1); b:SetPoint("BOTTOMRIGHT", -1, 1); b:SetColorTexture(0.05, 0.06, 0.09, 0.97)
    local t = dframe:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("TOPLEFT", 12, -10); t:SetText("Diagnostics - press Ctrl+C, then paste it where you ask for help")
    local eb = CreateFrame("EditBox", nil, dframe)
    eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFontObject("GameFontHighlightSmall")
    eb:SetPoint("TOPLEFT", 12, -34); eb:SetSize(516, 220)
    eb:SetScript("OnEscapePressed", function() dframe:Hide() end)
    dframe.eb = eb
    local close = CreateFrame("Button", nil, dframe)
    close:SetSize(80, 22); close:SetPoint("BOTTOMRIGHT", -10, 8)
    local cb = close:CreateTexture(nil, "BACKGROUND"); cb:SetAllPoints(); cb:SetColorTexture(0.18, 0.2, 0.28, 1)
    local ct = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); ct:SetPoint("CENTER"); ct:SetText("Close")
    close:SetScript("OnClick", function() dframe:Hide() end)
    table.insert(UISpecialFrames, "WAVDiagFrame")
  end
  dframe.eb:SetText(text)
  dframe:Show()
  dframe.eb:SetFocus(); dframe.eb:HighlightText()
end

-- Clear everything that could make the layout look wrong, then reload.
function WAV.FixLayout()
  WAVDB.manual, WAVDB.side, WAVDB.ignoreLayout, WAVDB.fraction = false, nil, false, nil
  WAVDB.enabled, WAVDB.noBanner = true, nil
  WAVDB.pos, WAVDB.scale, WAVDB.route = {}, {}, {}
  Stash()
  WAV.Print("layout reset - reloading.")
  C_Timer.After(0.5, ReloadUI)
end

-- Extra sub-commands on the existing slash commands.
local origP = SlashCmdList.WAVPANELS
SlashCmdList.WAVPANELS = function(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "lock" then
    WAVDB.locked = (rest:lower() ~= "off")
    WAV.Print("windows are " .. (WAVDB.locked and "LOCKED (Shift-drag off)." or "unlocked (Shift-drag to move)."))
  elseif cmd == "preset" or cmd == "layout" then
    local sub, name = rest:match("^(%S*)%s*(.-)$")
    sub = sub:lower()
    if sub == "save" then WAV.SavePreset(name)
    elseif sub == "load" then WAV.LoadPreset(name)
    elseif sub == "delete" then WAV.DeletePreset(name)
    else
      local names = WAV.PresetNames()
      WAV.Print("saved layouts: " .. (#names > 0 and table.concat(names, ", ") or "none yet"))
      WAV.Print("/wavp preset save|load|delete <name>")
    end
  else
    return origP(msg)
  end
end

local origW = SlashCmdList.WIDEAZEROTHVIEW
SlashCmdList.WIDEAZEROTHVIEW = function(msg)
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd, arg = cmd:lower(), arg:lower()
  if cmd == "banner" then
    WAVDB.noBanner = (arg == "off"); WAV.bannerHidden = false
    WAV.Print("the 'window isn't stretched' banner is " .. (WAVDB.noBanner and "off." or "on."))
  elseif cmd == "diagnose" or cmd == "diag" then
    WAV.ShowDiagnose()
  elseif cmd == "fix" then
    WAV.FixLayout()
  elseif cmd == "autoreload" then
    WAVDB.autoReload = (arg ~= "off")
    WAV.Print("automatic reload after the window is stretched: " .. (WAVDB.autoReload and "on." or "off."))
  else
    return origW(msg)
  end
end

-- ---------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(self, e, arg1)
  if e == "ADDON_LOADED" then
    if arg1 ~= "WideAzerothView" then return end
    WAVDB = WAVDB or {}
    Activate()
  elseif e == "PLAYER_LOGOUT" then
    Stash()
  elseif e == "PLAYER_ENTERING_WORLD" then
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if WAV.newProfile then
      C_Timer.After(4, function()
        if InCombatLockdown() or not (WAV.Managing and WAV.Managing()) then return end
        if WAV.LayoutHUD then WAV.LayoutHUD() end
        WAV.Print("new monitor setup detected - started a fresh set of window positions (your old ones come back if you switch back).")
      end)
    end
  end
end)
