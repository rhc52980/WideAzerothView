-- Settings window: /wav (or /wav settings, /wavs). Every button just runs the same slash
-- commands you could type, so there is only one code path for each action.
local _, WAV = ...
WAV = WAV or {}
WAVDB = WAVDB or {}

local f                 -- the window, built the first time it is opened
local checks = {}       -- checkboxes to refresh
local refreshing = false

-- Run a slash command; quiet = hide the chat message it would print.
local function Cmd(slash, msg, quiet)
  local h = SlashCmdList[slash]
  if not h then return end
  local oldPrint = WAV.Print
  if quiet then WAV.Print = function() end end
  local ok, err = pcall(h, msg)
  WAV.Print = oldPrint
  if not ok then geterrorhandler()(err) end
end

local function Button(parent, text, w, h, onclick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(); bg:SetColorTexture(0.18, 0.2, 0.28, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER"); fs:SetWidth(w - 8); fs:SetText(text)
  b.text = fs
  b:SetScript("OnMouseDown", function() bg:SetColorTexture(0.1, 0.12, 0.2, 1) end)
  b:SetScript("OnMouseUp", function() bg:SetColorTexture(0.18, 0.2, 0.28, 1) end)
  b:SetScript("OnClick", onclick)
  return b
end

local function Check(parent, text, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(328, 22)
  local box = b:CreateTexture(nil, "BACKGROUND")
  box:SetSize(16, 16); box:SetPoint("LEFT", 0, 0); box:SetColorTexture(0.18, 0.2, 0.28, 1)
  local tick = b:CreateTexture(nil, "ARTWORK")
  tick:SetSize(24, 24); tick:SetPoint("CENTER", box, "CENTER", 0, 0)
  tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", box, "RIGHT", 8, 0); fs:SetText(text)
  function b:Refresh() tick:SetShown(get() and true or false) end
  b:SetScript("OnClick", function() set(not get()); b:Refresh() end)
  checks[#checks + 1] = b
  return b
end

local function Header(parent, text, y)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", 16, y); fs:SetText(text)
  return fs
end

local function Note(parent, text, y, h)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  fs:SetPoint("TOPLEFT", 16, y); fs:SetWidth(328); fs:SetHeight(h or 28)
  fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP"); fs:SetText(text)
  return fs
end

local function Refresh()
  if not f then return end
  refreshing = true
  local W, H, gx, gy, gw, gh, src = WAV.GameRect()
  local _, _, side = WAV.OffhandOrigin()
  f.status:SetText(("Window: %dx%d px\nGame area: %dx%d at (%d,%d)\nSource: %s\nOther windows go to the %s side"):format(
    W, H, gw, gh, gx, gy, src, side)
    .. ((WAV.WindowMismatch and WAV.WindowMismatch()) and "\n|cffff5555Window is not stretched across the monitors yet.|r" or ""))
  if f.RefreshPresets then f.RefreshPresets() end
  local pct = (side == "left" or side == "right") and (gw / W * 100) or (gh / H * 100)
  f.slider:SetValue(math.floor(pct + 0.5))
  f.sliderText:SetText(("Game size: %d%% of the window"):format(math.floor(pct + 0.5)))
  for _, c in ipairs(checks) do c:Refresh() end
  refreshing = false
end

local function Later() C_Timer.After(0.5, Refresh) end

local function SavePos()
  WAVDB.settingsPos = { x = f:GetLeft() - UIParent:GetLeft(), y = f:GetTop() - UIParent:GetTop() }
end

local function Build()
  f = CreateFrame("Frame", "WAVSettingsFrame", UIParent)
  f:SetSize(360, 770)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true); f:SetClampedToScreen(false); f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos() end)

  local edge = f:CreateTexture(nil, "BACKGROUND", nil, -2)
  edge:SetAllPoints(); edge:SetColorTexture(0.45, 0.5, 0.65, 1)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
  bg:SetPoint("TOPLEFT", 1, -1); bg:SetPoint("BOTTOMRIGHT", -1, 1); bg:SetColorTexture(0.05, 0.06, 0.09, 0.97)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -12); title:SetText("WideAzeroth View")
  local close = Button(f, "X", 22, 22, function() f:Hide() end)
  close:SetPoint("TOPRIGHT", -8, -8)

  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.status:SetPoint("TOPLEFT", 16, -40); f.status:SetWidth(328); f.status:SetHeight(66)
  f.status:SetJustifyH("LEFT"); f.status:SetJustifyV("TOP")

  -- ---- Game monitor ----
  Header(f, "Game monitor", -104)
  local sides = { "left", "right", "top", "bottom" }
  for i, s in ipairs(sides) do
    local b = Button(f, s:sub(1, 1):upper() .. s:sub(2), 77, 22, function()
      Cmd("WIDEAZEROTHVIEW", "side " .. s, true); Later()
    end)
    b:SetPoint("TOPLEFT", 16 + (i - 1) * 83.7, -126)
  end
  local auto = Button(f, "Auto: use the span script's monitor layout", 328, 22, function()
    Cmd("WIDEAZEROTHVIEW", "auto", true); Later()
  end)
  auto:SetPoint("TOPLEFT", 16, -154)

  f.sliderText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.sliderText:SetPoint("TOPLEFT", 16, -186)
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL"); s:SetSize(328, 16); s:SetPoint("TOPLEFT", 16, -206)
  s:SetMinMaxValues(20, 95); s:SetValueStep(1)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouse(true)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT", 0, 0); track:SetPoint("RIGHT", 0, 0); track:SetHeight(4)
  track:SetColorTexture(0.25, 0.28, 0.38, 1)
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local thumb = s:GetThumbTexture()
  if thumb then thumb:SetSize(20, 26) end
  local token = 0
  s:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v + 0.5)
    f.sliderText:SetText(("Game size: %d%% of the window"):format(v))
    if refreshing then return end
    token = token + 1
    local mine = token
    C_Timer.After(0.35, function()
      if mine == token then Cmd("WIDEAZEROTHVIEW", "split " .. v, true); Later() end
    end)
  end)
  f.slider = s
  Note(f, "Choosing a side or size switches to manual mode. Auto goes back to the exact monitor layout the span script wrote.", -228, 30)

  -- ---- Windows ----
  Header(f, "Windows", -272)
  Check(f, "Layout enabled (turning it off needs /reload)",
    function() return WAVDB.enabled ~= false end,
    function(v) Cmd("WIDEAZEROTHVIEW", v and "on" or "off") end):SetPoint("TOPLEFT", 16, -294)
  Check(f, "Open new windows on the other monitor",
    function() return WAVDB.autoroute ~= false end,
    function(v) Cmd("WAVPANELS", "route " .. (v and "on" or "off"), true) end):SetPoint("TOPLEFT", 16, -318)
  Check(f, "Keep the map open and in place",
    function() return not (WAVDB.unpin and WAVDB.unpin.WorldMapFrame) end,
    function(v) Cmd("WAVPANELS", "pin WorldMapFrame " .. (v and "on" or "off")) end):SetPoint("TOPLEFT", 16, -342)

  Check(f, "Lock windows (turns off Shift-drag)",
    function() return WAVDB.locked and true or false end,
    function(v) Cmd("WAVPANELS", "lock " .. (v and "on" or "off")) end):SetPoint("TOPLEFT", 16, -366)
  Check(f, "Separate window positions per character (needs /reload)",
    function() return WAVDB.perChar and true or false end,
    function(v) if WAV.SetPerChar then WAV.SetPerChar(v) end end):SetPoint("TOPLEFT", 16, -390)
  Check(f, "Reload the UI by itself once the window is stretched",
    function() return WAVDB.autoReload ~= false end,
    function(v) Cmd("WIDEAZEROTHVIEW", "autoreload " .. (v and "on" or "off"), true) end):SetPoint("TOPLEFT", 16, -414)

  local function Row(y, t1, fn1, t2, fn2)
    Button(f, t1, 160, 24, fn1):SetPoint("TOPLEFT", 16, y)
    local b2 = Button(f, t2, 160, 24, fn2)
    b2:SetPoint("TOPLEFT", 184, y)
    return b2
  end
  Row(-444, "Arrange minimap & trackers", function() Cmd("WAVPANELS", "hud") end,
          "Send main panels over", function() Cmd("WAVPANELS", "send") end)
  Row(-474, "Chat on the other monitor", function() Cmd("WAVPANELS", "chat") end,
          "Chat on the game monitor", function() Cmd("WAVPANELS", "chat main") end)
  local resetT = 0
  local reset
  reset = Row(-504, "Show/hide guide line", function() Cmd("WAVPANELS", "line") end,
                    "Reset all positions", function()
    if resetT > 0 then
      resetT = 0; reset.text:SetText("Reset all positions"); Cmd("WAVPANELS", "recover")
    else
      resetT = 1; reset.text:SetText("Click again to reset")
      C_Timer.After(4, function() resetT = 0; reset.text:SetText("Reset all positions") end)
    end
  end)
  -- ---- Saved layouts ----
  Header(f, "Saved layouts", -540)
  local eb = CreateFrame("EditBox", nil, f)
  eb:SetSize(216, 22); eb:SetPoint("TOPLEFT", 16, -562)
  eb:SetAutoFocus(false); eb:SetFontObject("GameFontHighlightSmall"); eb:SetTextInsets(6, 6, 0, 0)
  eb:SetMaxLetters(24)
  local ebg = eb:CreateTexture(nil, "BACKGROUND"); ebg:SetAllPoints(); ebg:SetColorTexture(0.12, 0.14, 0.2, 1)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local function SaveIt()
    if WAV.SavePreset and WAV.SavePreset(eb:GetText()) then eb:SetText(""); eb:ClearFocus(); Refresh() end
  end
  eb:SetScript("OnEnterPressed", SaveIt)
  Button(f, "Save current", 104, 22, SaveIt):SetPoint("TOPLEFT", 240, -562)
  local pbtn = {}
  for i = 1, 6 do
    local b = Button(f, "", 160, 22, function(self)
      local n = self.presetName
      if not n then return end
      if IsShiftKeyDown() then WAV.DeletePreset(n) else WAV.LoadPreset(n) end
      Refresh()
    end)
    b:SetPoint("TOPLEFT", 16 + ((i - 1) % 2) * 168, -590 - math.floor((i - 1) / 2) * 26)
    pbtn[i] = b
  end
  f.RefreshPresets = function()
    local names = WAV.PresetNames and WAV.PresetNames() or {}
    for i, b in ipairs(pbtn) do
      b.presetName = names[i]
      b.text:SetText(names[i] or "-")
      b:SetShown(i <= math.max(2, #names))
    end
  end
  Note(f, "Click a layout to load it. Shift-click to delete. Arrange your windows first, then save.", -668, 28)
  local rl = Button(f, "Reload UI", 328, 24, function() ReloadUI() end)
  rl:SetPoint("TOPLEFT", 16, -702)
  Button(f, "Copy diagnostics", 160, 24, function() if WAV.ShowDiagnose then WAV.ShowDiagnose() end end):SetPoint("TOPLEFT", 16, -732)
  local fixT = 0
  local fix
  fix = Button(f, "Fix my layout", 160, 24, function()
    if fixT > 0 then fixT = 0; if WAV.FixLayout then WAV.FixLayout() end
    else
      fixT = 1; fix.text:SetText("Click again: reset + reload")
      C_Timer.After(4, function() fixT = 0; fix.text:SetText("Fix my layout") end)
    end
  end)
  fix:SetPoint("TOPLEFT", 184, -732)

  table.insert(UISpecialFrames, "WAVSettingsFrame")
  f:SetScript("OnShow", Refresh)

  -- Open on the other monitor if we have one, remembering where you drag it.
  f:ClearAllPoints()
  local p = WAVDB.settingsPos
  if p then
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p.x, p.y)
  elseif WAV.Managing and WAV.Managing() then
    local ox, oy = WAV.OffhandOrigin()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", ox + 60, oy - 60)
  else
    f:SetPoint("CENTER", UIParent, "CENTER")
  end
end

function WAV.ToggleSettings()
  if not f then Build() end
  if f:IsShown() then f:Hide() else f:Show() end
end

SLASH_WAVSETTINGS1 = "/wavs"
SlashCmdList.WAVSETTINGS = function() WAV.ToggleSettings() end
