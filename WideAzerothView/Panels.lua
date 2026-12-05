-- Step 2: shift-drag Blizzard panels (onto the offhand monitor), remember positions.
-- No scaling or auto-layout yet.
local _, WAV = ...
WAV = WAV or { Print = print }
WAVDB = WAVDB or {}

local FRAMES = {
  "WorldMapFrame", "EncounterJournal", "QuestLogFrame", "CharacterFrame",
  "PlayerSpellsFrame", "SpellBookFrame", "ContainerFrameCombinedBags", "SSQFrame", "ForeverDungeonJournalFrame",
}
local hooked = {}

local MIN_SCALE, MAX_SCALE = 0.4, 1.6   -- hard caps so a panel can never blow up again
local NO_GRIP = { SSQFrame = true, ForeverDungeonJournalFrame = true, Questie_BaseFrame = true, ChatFrame1 = true } -- have their own resize handle

local repairing = false   -- true while WE re-anchor, so our SetPoint hook ignores our own calls
local dragging = {}       -- name -> true while the user is moving that panel

-- The whole spanned window in UIParent units, measured from UIParent's top-left:
-- minx, maxx, miny (bottom), maxy (top). nil when the layout isn't active.
local function Bounds()
  if not (WAV.Managing and WAV.Managing()) then return end
  local W, H, gx, gy = WAV.GameRect()
  local k = WAV.UPP() / UIParent:GetEffectiveScale()
  return -gx * k, (W - gx) * k, -(H - gy) * k, gy * k
end

-- Keep a window's top-left (x, y) so the whole window stays inside the spanned window.
local function Clamp(x, y, w, h)
  local minx, maxx, miny, maxy = Bounds()
  if not minx then return x, y end
  if w >= maxx - minx then x = minx else x = math.max(minx, math.min(maxx - w, x)) end
  if h >= maxy - miny then y = maxy else y = math.max(miny + h, math.min(maxy, y)) end
  return x, y
end

local function Apply(f, name, persist)
  local s = WAVDB.scale and WAVDB.scale[name]
  if s then
    s = math.min(MAX_SCALE, math.max(MIN_SCALE, s))
    if math.abs(f:GetScale() - s) > 0.001 then f:SetScale(s) end
  end
  local p = WAVDB.pos and WAVDB.pos[name]
  if not p then return end
  if InCombatLockdown() and f:IsProtected() then return end
  local ratio = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  -- Keep it inside the monitors. Only once the layout is final (early in login the scale is
  -- still settling), and only the position we apply is clamped: the saved one is rewritten
  -- only when the user has just dropped the window (persist).
  local x, y = p.x, p.y
  if WAV.layoutReady then
    x, y = Clamp(x, y, (f:GetWidth() or 0) * ratio, (f:GetHeight() or 0) * ratio)
    if persist then p.x, p.y = x, y end
  end
  repairing = true
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / ratio, y / ratio)
  repairing = false
end

-- Panel routing: windows that open for the first time (no saved position) go to the
-- offhand monitor by default. Override per window with /wavp route <Frame> main|offhand|auto.
-- Every window we manage opens on the offhand monitor, except these. The action bars and
-- unit frames are never registered at all, so they always stay on the game monitor.
local ROUTE_EXCLUDE = {
  GameMenuFrame = true,   -- the Esc menu stays where you can reach it from the game screen
  MainMenuBar = true, MainActionBar = true, MultiBarBottomLeft = true, MultiBarBottomRight = true,
  MultiBarLeft = true, MultiBarRight = true, StanceBar = true, PetActionBar = true,
  OverrideActionBar = true, ExtraActionBarFrame = true, PlayerFrame = true, TargetFrame = true,
}
local nextSlot = 0
local function RouteIfNew(f, name)
  WAVDB.pos = WAVDB.pos or {}
  if WAVDB.pos[name] then return end
  if not WAV.Managing() then return end   -- normal window: nothing to route to
  local route = WAVDB.route and WAVDB.route[name]
  if route == nil then
    if WAVDB.autoroute == false or ROUTE_EXCLUDE[name] then return end
    route = "offhand"
  end
  if route ~= "offhand" then return end
  local ox, oy, _, rw, rh = WAV.OffhandOrigin()
  if name == "ChatFrame1" then
    -- Chat goes at the bottom-left of the offhand area, leaving room for its tabs and text box.
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local h = (f:GetHeight() or 120) * r
    WAVDB.pos[name] = { x = ox + 40, y = oy - (rh - h - 90) }
    return
  end
  -- Cascade new windows down the offhand area so they don't stack exactly.
  local i = nextSlot % 6
  nextSlot = nextSlot + 1
  WAVDB.pos[name] = { x = ox + 40 + i * 30, y = oy - 60 - i * 40 }
end

local function Save(f, name)
  local ratio = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  WAVDB.pos = WAVDB.pos or {}
  WAVDB.pos[name] = {
    x = f:GetLeft() * ratio - UIParent:GetLeft(),
    y = f:GetTop() * ratio - UIParent:GetTop(),
  }
end

local function SetPanelScale(f, name, s)
  s = math.min(MAX_SCALE, math.max(MIN_SCALE, s))
  if f:GetLeft() then Save(f, name) end   -- remember the top-left corner first
  WAVDB.scale = WAVDB.scale or {}
  WAVDB.scale[name] = s
  f:SetScale(s)
  Apply(f, name)                          -- re-anchor so the top-left corner stays put
end

-- Bottom-right grip: drag to resize (implemented as scaling, which keeps Blizzard's
-- layout intact). The panel's top-left corner stays fixed.
local function AddGrip(f, name)
  local g = CreateFrame("Button", nil, f)
  g:SetSize(22, 22)
  g:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  g:SetFrameLevel(f:GetFrameLevel() + 50)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  g:SetScript("OnMouseDown", function()
    if InCombatLockdown() then return end
    Save(f, name)
    g:SetScript("OnUpdate", function()
      local cx = GetCursorPosition() / UIParent:GetEffectiveScale()   -- UIParent units
      local left = f:GetLeft() * (f:GetEffectiveScale() / UIParent:GetEffectiveScale())
      local width = cx - left
      if width > 50 then
        -- on-screen width = scale * unscaled width * (UIParent->frame parent scale ratio of 1)
        SetPanelScale(f, name, width / f:GetWidth())
      end
    end)
  end)
  g:SetScript("OnMouseUp", function() g:SetScript("OnUpdate", nil) end)
  g:SetScript("OnHide", function() g:SetScript("OnUpdate", nil) end)
end

-- A strip across the top of each window that grabs the mouse only while Shift is held,
-- so windows whose title area eats mouse input (bags) can still be dragged, and normal
-- clicks and Shift-clicks on items are never blocked.
local strips = {}
local function AddDragStrip(f, name)
  local s = CreateFrame("Frame", nil, f)
  s:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  s:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, 0)
  s:SetHeight(36)
  s:SetFrameLevel(f:GetFrameLevel() + 40)
  s:EnableMouse(false)
  s:RegisterForDrag("LeftButton")
  s:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    -- Some addons (Questie's tracker) switch movability and screen-clamping back on and off;
    -- force both right before we move.
    f:SetMovable(true)
    f:SetClampedToScreen(false)
    dragging[name] = true
    f:StartMoving()
  end)
  s:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    dragging[name] = nil
    Save(f, name)
  end)
  strips[#strips + 1] = s
end

local mod = CreateFrame("Frame")
mod:RegisterEvent("MODIFIER_STATE_CHANGED")
mod:SetScript("OnEvent", function()
  local down = IsShiftKeyDown()
  for _, s in ipairs(strips) do s:EnableMouse(down and not WAVDB.locked) end
end)

-- Pinned windows: Blizzard's panel manager closes and re-anchors "UI panels" whenever another
-- one opens (e.g. the quest turn-in window closes the map). Taking a pinned window out of that
-- table makes it a plain frame: it stays open, stays where we put it, and only the user closes
-- it. Turn off per window with /wavp pin <Frame> off.
local PIN = { WorldMapFrame = true }
local pinnedInfo = {}
local function PinAll()
  if not (WAV.Managing and WAV.Managing()) or not UIPanelWindows then return end
  for name in pairs(PIN) do
    if UIPanelWindows[name] and not pinnedInfo[name] and not (WAVDB.unpin and WAVDB.unpin[name]) then
      pinnedInfo[name] = UIPanelWindows[name]
      UIPanelWindows[name] = nil
    end
  end
end
local function Unpin(name)
  WAVDB.unpin = WAVDB.unpin or {}
  WAVDB.unpin[name] = true
  if pinnedInfo[name] and UIPanelWindows then UIPanelWindows[name] = pinnedInfo[name]; pinnedInfo[name] = nil end
end
WAV.PinAll = PinAll

local scaling = false
local function Register(name)
  local f = _G[name]
  if not f or hooked[name] or not f.HookScript then return end
  hooked[name] = true
  PinAll()
  -- Some windows (the map) reset their own scale when their mode changes; hold our saved size.
  hooksecurefunc(f, "SetScale", function(self, s)
    if scaling or dragging[name] then return end
    local want = WAVDB.scale and WAVDB.scale[name]
    if want and math.abs((s or 0) - want) > 0.001 then
      scaling = true
      self:SetScale(math.min(MAX_SCALE, math.max(MIN_SCALE, want)))
      scaling = false
    end
  end)
  AddDragStrip(f, name)
  if not NO_GRIP[name] then AddGrip(f, name) end
  f:SetMovable(true)
  f:SetClampedToScreen(false)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:HookScript("OnDragStart", function(self)
    if IsShiftKeyDown() and not InCombatLockdown() then
      self:SetMovable(true); self:SetClampedToScreen(false)
      dragging[name] = true; self:StartMoving()
    end
  end)
  f:HookScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    dragging[name] = nil
    Save(self, name)
  end)
  -- Treat ANY move as a drag, whoever starts it (Blizzard's own title-bar drag, another addon,
  -- or ours). Otherwise the anti-snap-back below fights the mouse and the window lags or
  -- rubber-bands. The position is saved the moment the move ends.
  hooksecurefunc(f, "StartMoving", function() dragging[name] = true end)
  hooksecurefunc(f, "StopMovingOrSizing", function(self)
    if dragging[name] then
      dragging[name] = nil
      if self:GetLeft() then Save(self, name); Apply(self, name, true) end   -- keeps it inside the monitors
    end
  end)
  -- Blizzard's panel manager re-anchors frames when they open; route new ones, put ours back.
  f:HookScript("OnShow", function(self)
    for _, st in ipairs(strips) do if st:GetParent() == self then st:EnableMouse(IsShiftKeyDown()) end end
    RouteIfNew(self, name)
    Apply(self, name)
    C_Timer.After(0, function() Apply(self, name) end)
  end)
  -- Anti-snap-back: whenever anything else re-anchors this frame, restore our saved position
  -- on the next frame. Skipped while we're re-anchoring, while dragging, in combat, or
  -- when the user hasn't moved/routed this window (so untouched windows behave normally).
  local pending = false
  hooksecurefunc(f, "SetPoint", function(self)
    if repairing or dragging[name] or pending or InCombatLockdown() then return end
    if not (WAVDB.pos and WAVDB.pos[name]) then return end
    pending = true
    C_Timer.After(0, function()
      pending = false
      if self:IsShown() and not dragging[name] and not InCombatLockdown() then Apply(self, name) end
    end)
  end)
  -- Windows already on screen at login (minimap, tracker) are routed once the layout is ready.
  if f:IsShown() then
    if WAV.layoutReady then RouteIfNew(f, name) end
    Apply(f, name)
  end
end

-- Common windows that are not always in Blizzard's panel table (bags, bank, vendors, ...).
local COMMON = {
  "BankFrame", "MerchantFrame", "MailFrame", "TradeFrame", "GossipFrame", "QuestFrame",
  "FriendsFrame", "ProfessionsFrame", "AuctionHouseFrame", "ClassTalentFrame",
  "AchievementFrame", "CollectionsJournal", "PVEFrame", "GroupFinderFrame", "CommunitiesFrame",
  "ReputationFrame", "HelpFrame", "InspectFrame", "ItemSocketingFrame", "ProfessionsBookFrame",
  -- Always-on HUD pieces the user wants on the offhand monitor:
  "MinimapCluster", "ObjectiveTrackerFrame",
  -- Main chat window (its tabs, text box and docked chat windows are anchored to it and follow).
  "ChatFrame1",
}
for i = 1, 13 do COMMON[#COMMON + 1] = "ContainerFrame" .. i end

local function RegisterAll()
  for _, n in ipairs(FRAMES) do Register(n) end
  for _, n in ipairs(COMMON) do Register(n) end
  -- Every window Blizzard manages as a "UI panel" (character, spellbook, map, ...).
  if UIPanelWindows then for n in pairs(UIPanelWindows) do Register(n) end end
  for _, n in ipairs(WAVDB.extra or {}) do Register(n) end
end

-- Blizzard re-anchors the bags every time any bag opens or closes; reapply ours afterwards.
local function ReapplyBags()
  local names = { "ContainerFrameCombinedBags" }
  for i = 1, 13 do names[#names + 1] = "ContainerFrame" .. i end
  for _, n in ipairs(names) do
    local f = _G[n]
    if f and hooked[n] and f:IsShown() then Apply(f, n) end
  end
end
if UpdateContainerFrameAnchors then hooksecurefunc("UpdateContainerFrameAnchors", ReapplyBags) end
if ContainerFrameSettingsManager and ContainerFrameSettingsManager.SetCombinedBagsEnabled then
  hooksecurefunc(ContainerFrameSettingsManager, "SetCombinedBagsEnabled", function() C_Timer.After(0, ReapplyBags) end)
end

-- Opening any managed window (e.g. the character panel) makes Blizzard re-lay-out the other
-- open ones, which snaps them back to the main screen. Put every shown panel back afterwards.
local function ReapplyAll()
  if InCombatLockdown() then return end
  for name in pairs(hooked) do
    local f = _G[name]
    if f and f:IsShown() and WAVDB.pos and WAVDB.pos[name] then Apply(f, name) end
  end
end
WAV.ReapplyAll = ReapplyAll
if UpdateUIPanelPositions then
  hooksecurefunc("UpdateUIPanelPositions", function() C_Timer.After(0, ReapplyAll) end)
end

-- Chat: Blizzard re-docks and restores its saved chat layout at login and whenever windows are
-- created or changed. Put the main chat window back each time.
local function ReapplyChat()
  local f = _G.ChatFrame1
  if f and hooked.ChatFrame1 and WAVDB.pos and WAVDB.pos.ChatFrame1 and not InCombatLockdown() then
    Apply(f, "ChatFrame1")
  end
end
for _, fn in ipairs({ "FCF_DockUpdate", "FCF_RestorePositionAndDimensions", "FCF_SavePositionAndDimensions" }) do
  if _G[fn] then hooksecurefunc(fn, function() C_Timer.After(0, ReapplyChat) end) end
end
local chatEv = CreateFrame("Frame")
chatEv:RegisterEvent("UPDATE_CHAT_WINDOWS")
chatEv:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
chatEv:SetScript("OnEvent", function() C_Timer.After(0.1, ReapplyChat) end)

-- Runs after the core has applied the layout (login, zoning, resolution change).
WAV.OnLayoutChanged = function()
  WAVDB.pos = WAVDB.pos or {}
  local fresh = next(WAVDB.pos) == nil   -- nothing saved yet: a brand-new install
  if not WAVDB.fixedV1 then
    -- v0.6 routed these at login before the UI scale settled and saved wrong spots.
    WAVDB.pos.MinimapCluster, WAVDB.pos.ObjectiveTrackerFrame = nil, nil
    WAVDB.fixedV1 = true
  end
  PinAll()
  if InCombatLockdown() then return end
  for name in pairs(hooked) do
    local f = _G[name]
    if f and f:IsShown() then RouteIfNew(f, name); Apply(f, name) end
  end

  -- Settle: at login Blizzard restores its own layouts (chat, edit-mode frames) in several waves
  -- over the first few seconds. Put every saved window back after each wave, shown or not.
  for _, delay in ipairs({ 0.5, 1.5, 3, 6 }) do
    C_Timer.After(delay, function()
      if InCombatLockdown() then return end
      for name in pairs(hooked) do
        local f = _G[name]
        if f and WAVDB.pos and WAVDB.pos[name] then Apply(f, name) end
      end
    end)
  end

  -- First run on a new install: arrange the minimap and trackers once and say what to do next.
  -- Existing users (anything already saved) are left exactly as they are.
  if not WAVDB.firstRunDone then
    WAVDB.firstRunDone = true
    if fresh and not InCombatLockdown() then
      C_Timer.After(1.5, function()
        if InCombatLockdown() then return end
        if WAV.LayoutHUD then WAV.LayoutHUD() end
        WAV.Print("welcome! Shift-drag any window to move it (positions are saved). Type /wavp for all commands, /wav info for the current layout.")
      end)
    end
  end
end

-- DungeonJournal creates its window on first open, so keep looking for it for a while.
-- Same for Questie's quest tracker, which is built shortly after login.
local LATE = { "ForeverDungeonJournalFrame", "Questie_BaseFrame" }
C_Timer.NewTicker(2, function(t)
  local all = true
  for _, n in ipairs(LATE) do
    Register(n)
    if not hooked[n] then all = false end
  end
  if all then t:Cancel() end
end, 90)

-- Anything shown through Blizzard's panel system registers itself the first time it opens.
hooksecurefunc("ShowUIPanel", function(frame)
  local n = frame and frame.GetName and frame:GetName()
  if n then Register(n) end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED") -- on-demand Blizzard UIs load later
ev:SetScript("OnEvent", RegisterAll)

-- Guide line at the monitor boundary (right edge of the shrunken HUD area).
local line = UIParent:CreateTexture(nil, "OVERLAY")
line:SetColorTexture(1, 0.3, 0.3, 0.8)
line:SetWidth(2)
line:Hide()

local function Send()
  WAVDB.pos = WAVDB.pos or {}
  -- Only the main dashboard panels, cascaded; other windows keep wherever you drag them.
  local ox, oy = WAV.OffhandOrigin()
  local y = oy - 80
  for _, name in ipairs(FRAMES) do
    if hooked[name] then
      WAVDB.pos[name] = { x = ox + 40, y = y }
      y = y - 40
      local f = _G[name]
      if f and f:IsShown() then Apply(f, name) end
    end
  end
  WAV.Print("panels will open on the offhand monitor. Shift-drag to fine-tune.")
end

local function Recover()
  WAVDB.pos, WAVDB.scale = {}, {}
  for name in pairs(hooked) do
    local f = _G[name]
    if f then
      f:SetScale(1)
      if f:IsShown() then f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "CENTER") end
    end
  end
  WAV.Print("saved positions cleared. /reload restores Blizzard defaults.")
end

-- Put a window at (x, y) UIParent units from the top-left of the offhand area (x right, y down).
local function PlaceAt(name, x, y)
  local f = _G[name]
  if not f then return false end
  Register(name)
  local ox, oy = WAV.OffhandOrigin()
  WAVDB.pos = WAVDB.pos or {}
  WAVDB.pos[name] = { x = ox + x, y = oy - y }
  Apply(f, name)
  return true
end

-- Tidy HUD layout on the offhand area: minimap top-right, Questie tracker under it,
-- Blizzard objectives tracker at the top-left.
local function LayoutHUD()
  local _, _, _, rw = WAV.OffhandOrigin()
  local function size(f)
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (f:GetWidth() or 0) * r, (f:GetHeight() or 0) * r
  end
  local y = 40
  local mm, tr, qb = _G.MinimapCluster, _G.ObjectiveTrackerFrame, _G.Questie_BaseFrame
  if mm then
    local w, h = size(mm)
    PlaceAt("MinimapCluster", rw - w - 40, y)
    y = y + h + 30
  end
  if qb then
    local w = size(qb)
    PlaceAt("Questie_BaseFrame", rw - w - 40, y)
  end
  if tr then PlaceAt("ObjectiveTrackerFrame", 40, 40) end
  WAV.Print("HUD windows arranged on the offhand area.")
end
WAV.LayoutHUD = LayoutHUD

SLASH_WAVPANELS1 = "/wavp"
SlashCmdList.WAVPANELS = function(msg)
  local cmd, a, b = msg:match("^(%S*)%s*(%S*)%s*(%S*)")
  cmd = (cmd or ""):lower()
  if cmd == "send" then Send()
  elseif cmd == "hud" then LayoutHUD()
  elseif cmd == "chat" then
    -- Re-place the main chat window at the bottom of the offhand area (or "chat main" to undo).
    local f = _G.ChatFrame1
    if f then
      Register("ChatFrame1")
      WAVDB.pos = WAVDB.pos or {}
      WAVDB.pos.ChatFrame1 = nil
      WAVDB.route = WAVDB.route or {}
      WAVDB.route.ChatFrame1 = (a == "main") and "main" or nil
      RouteIfNew(f, "ChatFrame1"); Apply(f, "ChatFrame1")
      WAV.Print(a == "main" and "chat stays on the main screen after /reload." or "chat placed on the offhand area.")
    end
  elseif cmd == "pos" then
    local fname, px, py = msg:match("^%S+%s+(%S+)%s+(%-?[%d%.]+)%s+(%-?[%d%.]+)")
    if fname and PlaceAt(fname, tonumber(px), tonumber(py)) then
      WAV.Print(("%s placed at %s, %s (from the top-left of the offhand area)"):format(fname, px, py))
    else
      WAV.Print("/wavp pos <FrameName> <x> <y>  (try 100 100; frame must exist)")
    end
  elseif cmd == "scale" and hooked[a] and tonumber(b) then
    SetPanelScale(_G[a], a, tonumber(b))
    WAV.Print(("%s scale = %.2f (limits %.1f-%.1f)"):format(a, WAVDB.scale[a], MIN_SCALE, MAX_SCALE))
  elseif cmd == "line" then
    -- Draw the guide on the edge of the game area that borders the offhand area.
    local _, _, side = WAV.OffhandOrigin()
    line:ClearAllPoints()
    if side == "right" then
      line:SetWidth(2); line:SetHeight(0)
      line:SetPoint("TOP", UIParent, "TOPRIGHT", 0, 0); line:SetPoint("BOTTOM", UIParent, "BOTTOMRIGHT", 0, 0)
    elseif side == "left" then
      line:SetWidth(2); line:SetHeight(0)
      line:SetPoint("TOP", UIParent, "TOPLEFT", 0, 0); line:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", 0, 0)
    elseif side == "top" then
      line:SetHeight(2); line:SetWidth(0)
      line:SetPoint("LEFT", UIParent, "TOPLEFT", 0, 0); line:SetPoint("RIGHT", UIParent, "TOPRIGHT", 0, 0)
    else
      line:SetHeight(2); line:SetWidth(0)
      line:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, 0); line:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
    end
    line:SetShown(not line:IsShown())
  elseif cmd == "recover" then Recover()
  elseif cmd == "route" then
    WAVDB.route = WAVDB.route or {}
    if a == "" or a == "list" then
      WAV.Print("auto-routing new windows to the offhand monitor: " .. ((WAVDB.autoroute == false) and "OFF" or "ON"))
      local n = 0
      for name, r in pairs(WAVDB.route) do WAV.Print("  " .. name .. " -> " .. r); n = n + 1 end
      if n == 0 then WAV.Print("  (no per-window overrides)") end
    elseif a == "on" or a == "off" then
      WAVDB.autoroute = (a == "on")
      WAV.Print("auto-routing " .. a:upper())
    elseif b == "main" or b == "offhand" or b == "auto" then
      WAVDB.route[a] = (b ~= "auto") and b or nil
      if WAVDB.pos then WAVDB.pos[a] = nil end   -- re-evaluate on next open
      WAV.Print(("%s -> %s (applies the next time it opens)"):format(a, b))
    else
      WAV.Print("/wavp route list | on | off | <Frame> main|offhand|auto")
    end
  elseif cmd == "bring" then
    -- Find windows that are off every monitor (shown ones by where they are, saved ones by
    -- their saved spot) and put them back on the other monitor.
    WAVDB.pos = WAVDB.pos or {}
    local ox, oy, _, rw, rh = WAV.OffhandOrigin()
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    local minx, maxx = math.min(0, ox), math.max(uw, ox + rw)
    local miny, maxy = math.min(-uh, oy - rh), math.max(0, oy)
    local n = 0
    local function lost(cx, cy) return cx < minx or cx > maxx or cy < miny or cy > maxy end
    for name in pairs(hooked) do
      local f = _G[name]
      local bad = false
      if f and f:IsShown() and f:GetLeft() then
        local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        bad = lost((f:GetLeft() + f:GetWidth() / 2) * r - UIParent:GetLeft(),
                   (f:GetTop() - f:GetHeight() / 2) * r - UIParent:GetTop())
      elseif WAVDB.pos[name] then
        bad = lost(WAVDB.pos[name].x + 40, WAVDB.pos[name].y - 40)
      end
      if bad then
        WAVDB.pos[name] = { x = ox + 40 + n * 30, y = oy - 60 - n * 40 }
        if f and f:IsShown() then Apply(f, name) end
        n = n + 1
        WAV.Print("moved " .. name .. " back on screen.")
      end
    end
    WAVDB.settingsPos = nil
    local sf = _G.WAVSettingsFrame
    if sf and sf:IsShown() then sf:ClearAllPoints(); sf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", ox + 60, oy - 60) end
    if n == 0 then WAV.Print("no lost windows found. If one is still missing, /wavp recover clears all positions.") end
  elseif cmd == "where" then
    -- Diagnostic: every open Blizzard panel, whether we manage it, and where it is.
    local n = 0
    for name in pairs(UIPanelWindows or {}) do
      local f = _G[name]
      if f and f.IsShown and f:IsShown() and f:GetLeft() then
        n = n + 1
        WAV.Print(("%s%s  left=%d top=%d  %dx%d  scale %.2f"):format(name, hooked[name] and "" or " (NOT managed)",
          f:GetLeft(), f:GetTop(), f:GetWidth(), f:GetHeight(), f:GetEffectiveScale()))
      end
    end
    if n == 0 then WAV.Print("no open panels found. Open the missing window first, then run this.") end
  elseif cmd == "pin" then
    if a ~= "" and b == "off" then
      Unpin(a); WAV.Print(a .. " unpinned (Blizzard may close/move it again after /reload).")
    elseif a ~= "" and b == "on" then
      PIN[a] = true
      if WAVDB.unpin then WAVDB.unpin[a] = nil end
      PinAll(); WAV.Print(a .. " pinned: it stays open and in place until you close it.")
    else
      WAV.Print("/wavp pin <Frame> on|off - keep a window open and in place (default: WorldMapFrame)")
    end
  elseif cmd == "add" and a ~= "" then
    WAVDB.extra = WAVDB.extra or {}
    table.insert(WAVDB.extra, a); Register(a)
    WAV.Print(_G[a] and ("added " .. a) or (a .. " not found (yet)."))
  else
    WAV.Print("Shift-drag a panel to move it; position is saved.")
    WAV.Print("Map: drag the grip in its bottom-right corner to resize.")
    WAV.Print("/wavp scale <Frame> <0.4-1.6> - set a panel's size, e.g. WorldMapFrame 1.2")
    WAV.Print("/wavp route list|on|off|<Frame> main|offhand|auto - where new windows open")
    WAV.Print("/wavp hud     - arrange minimap and trackers neatly on the offhand monitor")
    WAV.Print("/wavp chat [main] - put the chat window on the offhand monitor (or keep it on main)")
    WAV.Print("/wavp pos <Frame> <x> <y> - place a window by number, e.g. MinimapCluster 100 50")
    WAV.Print("/wavp send    - default all panels to the offhand monitor")
    WAV.Print("/wavp line    - show/hide the monitor boundary line")
    WAV.Print("/wavp bring   - bring windows that are off-screen back")
    WAV.Print("/wavp recover - bring panels back to the main screen")
    WAV.Print("/wavp pin <Frame> on|off - keep a window open and in place (the map is pinned by default)")
    WAV.Print("/wavp add <FrameName> - register another frame (/fstack shows names)")
  end
end

