-- The card: a small panel at the top of the screen after each level-up. Shows once you're
-- out of combat, stays SHOW_SECS (held while the mouse is on it), then fades. Left-click
-- opens MeioStats' level table when it's loaded; right-click or Esc closes.
--   char.last = the last ding's numbers (Track.Summary), so /ding shows it again later
local _, D = ...
local C = {}
D.Card = C

local W, PAD = 320, 12
local SHOW_SECS, FADE_SECS = 30, 1.5
local MAX_ROWS = 7
local MUTED = "|cff999999"
local GOOD, BAD = "|cff80ff80", "|cffff8080"
-- XP split colours: quests gold, kills red, exploring blue, other grey
local SPLIT = {
  { key = "quest", label = "Quests", r = 1, g = 0.82, b = 0 },
  { key = "kill", label = "Kills", r = 0.85, g = 0.3, b = 0.25 },
  { key = "explore", label = "Exploring", r = 0.35, g = 0.65, b = 1 },
  { key = "other", label = "Other", r = 0.6, g = 0.6, b = 0.6 },
}

local frame, timeLeft, waiting

local function Hex(c) return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end

------------------------------------------------------------------------------ frame
local function Place()
  local pos = D.db.pos
  frame:ClearAllPoints()
  if pos and pos.point then
    frame:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
  else
    -- under the minimap's height and Blizzard's level-up text, clear of the tracker
    frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
  end
end

function C.ResetPosition()
  D.db.pos = nil
  if frame then Place() end
end

local function Font(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(true)
  return fs
end

local function Create()
  frame = CreateFrame("Frame", "MeioDingCard", UIParent, "BackdropTemplate")
  frame:SetWidth(W)
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
  })
  frame:SetBackdropColor(0, 0, 0, 0)
  -- our own fill: the tooltip background tints lighter than wanted
  local fill = frame:CreateTexture(nil, "BACKGROUND")
  fill:SetPoint("TOPLEFT", 4, -4)
  fill:SetPoint("BOTTOMRIGHT", -4, 4)
  fill:SetColorTexture(0.03, 0.03, 0.05, 0.94)
  frame:SetBackdropBorderColor(1, 0.82, 0, 0.9)
  Place()
  tinsert(UISpecialFrames, frame:GetName())

  frame:SetScript("OnDragStart", function(self) self.dragging = true self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self:SetUserPlaced(false)
    local point, _, relPoint, x, y = self:GetPoint(1)
    if point then D.db.pos = { point = point, relPoint = relPoint, x = x, y = y } end
  end)
  frame:SetScript("OnMouseUp", function(self, button)
    if self.dragging then self.dragging = nil return end
    if button == "RightButton" then self:Hide()
    elseif D.Loaded("MeioStats") and MeioStats and MeioStats.UI and MeioStats.UI.Show then
      self:Hide()
      pcall(MeioStats.UI.Show, "level")
    end
  end)
  frame:SetScript("OnUpdate", function(self, elapsed)
    if not timeLeft then return end
    if self:IsMouseOver() then
      timeLeft = math.max(timeLeft, FADE_SECS)
      self:SetAlpha(1)
      return
    end
    timeLeft = timeLeft - elapsed
    if timeLeft <= 0 then
      timeLeft = nil
      self:Hide()
    elseif timeLeft < FADE_SECS then
      self:SetAlpha(timeLeft / FADE_SECS)
    end
  end)
  frame:SetScript("OnHide", function() timeLeft = nil end)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(24, 24)
  close:SetPoint("TOPRIGHT", -2, -2)

  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetSize(36, 36)
  frame.icon:SetPoint("TOPLEFT", PAD, -PAD)
  frame.icon:SetTexture("Interface\\Icons\\Spell_Holy_DivineSpirit")
  frame.title = Font(frame, "GameFontNormalLarge")
  frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 8, -1)
  frame.title:SetPoint("RIGHT", -28, 0)
  frame.sub = Font(frame, "GameFontHighlightSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", -PAD, 0)

  -- XP split bar and its legend
  -- regions only, no child frames: a window opened later must cover the whole card
  frame.bar = frame:CreateTexture(nil, "BORDER")
  frame.bar:SetSize(W - 2 * PAD, 10)
  frame.bar:SetColorTexture(0.2, 0.2, 0.2, 0.8)
  frame.bar.parts = {}
  for i, sp in ipairs(SPLIT) do
    local t = frame:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(sp.r, sp.g, sp.b, 1)
    t:SetHeight(10)
    frame.bar.parts[i] = t
  end
  frame.legend = Font(frame, "GameFontHighlightSmall")

  -- four tiles: kills, quests, deaths, gold
  frame.tiles = {}
  for i = 1, 4 do
    local value = Font(frame, "GameFontHighlightLarge", "CENTER")
    local label = Font(frame, "GameFontNormalSmall", "CENTER")
    value:SetWidth((W - 2 * PAD) / 4)
    label:SetWidth((W - 2 * PAD) / 4)
    label:SetPoint("TOP", value, "BOTTOM", 0, -2)
    frame.tiles[i] = { value = value, label = label }
  end

  frame.gains = Font(frame, "GameFontHighlightSmall")
  frame.gains:SetWidth(W - 2 * PAD)

  frame.line = frame:CreateTexture(nil, "ARTWORK")
  frame.line:SetColorTexture(1, 0.82, 0, 0.25)
  frame.line:SetSize(W - 2 * PAD, 1)
  frame.trainHead = Font(frame, "GameFontNormal")
  frame.trainHave = Font(frame, "GameFontHighlightSmall", "RIGHT")
  frame.rows = {}
  for i = 1, MAX_ROWS do
    local r = {}
    r.icon = frame:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.name = Font(frame, "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetWordWrap(false)
    r.cost = Font(frame, "GameFontHighlight", "RIGHT")
    r.cost:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    r.cost:SetPoint("TOP", r.icon, "TOP", 0, -1)
    r.name:SetPoint("RIGHT", r.cost, "LEFT", -6, 0)
    function r:SetShown(on)
      self.icon:SetShown(on)
      self.name:SetShown(on)
      self.cost:SetShown(on)
    end
    function r:IsShown() return self.name:IsShown() end
    function r:Place(y)
      self.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, y - 1)
      self:SetShown(true)
    end
    frame.rows[i] = r
  end
  frame.notes = Font(frame, "GameFontHighlightSmall")
  frame.notes:SetWidth(W - 2 * PAD)
  frame.guild = Font(frame, "GameFontHighlightSmall")
  frame.guild:SetWidth(W - 2 * PAD)
  frame.foot = Font(frame, "GameFontDisableSmall")
  frame.foot:SetWidth(W - 2 * PAD - 64)

  -- a child frame like the close button: small, so a window opened later still covers it
  local share = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  share:SetSize(60, 20)
  share:SetPoint("BOTTOMRIGHT", -PAD + 2, PAD - 4)
  share:SetText("Share")
  share:SetScript("OnClick", function()
    if frame.data then C.Share(frame.data.s, frame.data.soFar) end
  end)
  share:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Share")
    GameTooltip:AddLine("Puts this level in your chat box; press Enter to send it.",
      1, 1, 1, true)
    GameTooltip:Show()
  end)
  share:SetScript("OnLeave", GameTooltip_Hide)
  frame.share = share
  frame:Hide()
end

------------------------------------------------------------------------------ content
-- "Level 33 took 2h 10m - 12m faster than 32"
local function SubLine(s, soFar)
  if not s.played then
    return soFar and "Played time comes a few seconds after login" or nil
  end
  local text = soFar and ("%s at level %d so far"):format(D.Duration(s.played), s.level)
    or ("Level %d took %s"):format(s.level, D.Duration(s.played))
  local prev = s.prevPlayed
  if not soFar and prev then
    local diff = prev - s.played
    if math.abs(diff) < 60 then
      text = text .. (" - as fast as %d"):format(s.level - 1)
    elseif diff > 0 then
      text = text .. (" - %s%s faster|r than %d"):format(GOOD, D.Duration(diff), s.level - 1)
    else
      text = text .. (" - %s slower than %d"):format(D.Duration(-diff), s.level - 1)
    end
  end
  return text
end

local function Split(s)
  local total = 0
  for _, sp in ipairs(SPLIT) do total = total + (s.xp[sp.key] or 0) end
  local parts, legend = {}, {}
  for _, sp in ipairs(SPLIT) do
    local share = total > 0 and (s.xp[sp.key] or 0) / total or 0
    parts[#parts + 1] = share
    local pct = math.floor(share * 100 + 0.5)
    if pct > 0 then legend[#legend + 1] = Hex(sp) .. sp.label .. "|r " .. pct .. "%" end
  end
  return total > 0 and parts or nil, table.concat(legend, "   ")
end

-- ", 1g 30s", or nothing before any trainer visit priced them
local function Cost(c) return c > 0 and (", " .. D.Coins(c)) or "" end

local function TrainRows(level, soFar)
  local out = { rows = {}, notes = {} }
  local Tr = D.Train
  local at = soFar and level + 1 or level
  if not Tr.HasData() then return out end
  local new, older = Tr.At(at)
  out.rows = new
  out.total = Tr.Total(new)
  out.head = soFar and ("Train at %d"):format(at) or "Train now"
  if #new == 0 then
    out.head = "Training"
    local nextLevel, list = Tr.Next(at)
    if nextLevel then
      out.notes[#out.notes + 1] = ("Nothing new at %d. Next at %d: %d spell%s%s"):format(at,
        nextLevel, #list, #list == 1 and "" or "s", Cost(Tr.Total(list)))
    else
      out.notes[#out.notes + 1] = ("Nothing new to train at %d."):format(at)
    end
  end
  if #older > 0 then
    out.notes[#out.notes + 1] = ("Still to train from earlier levels: %d%s"):format(#older,
      Cost(Tr.Total(older)))
  end
  if not Tr.HasCosts() then
    out.notes[#out.notes + 1] = MUTED .. "Visit your class trainer once: from then on the"
      .. " card shows what each spell costs.|r"
  end
  if #new > 0 and D.Loaded("MeioAutoRank") then
    out.notes[#out.notes + 1] = MUTED .. "New ranks go on your bars by themselves"
      .. " (MeioAutoRank).|r"
  end
  return out
end

-- "Health +52 (1,240)  Mana +38 (980)  Stamina +2  Intellect +3  Spirit +3  1 talent point"
local LABEL = "|cffffd100"
local STATS = { { "str", 1, "Strength" }, { "agi", 2, "Agility" }, { "sta", 3, "Stamina" },
  { "int", 4, "Intellect" }, { "spi", 5, "Spirit" } }

local function Max(fn, ...)
  local ok, v = pcall(fn, "player", ...)
  return ok and D.Usable(v) and type(v) == "number" and v > 0 and v or nil
end

function C.GainsText(s)
  local g = s.gains
  if not g then return nil end
  -- new totals only while this is still your level (an old card from /ding would mislead)
  local current = UnitLevel("player") == s.level + 1
  local parts = {}
  local function Add(label, n, total)
    parts[#parts + 1] = LABEL .. label .. "|r +" .. BreakUpLargeNumbers(n)
      .. (total and (MUTED .. " (" .. BreakUpLargeNumbers(total) .. ")|r") or "")
  end
  if g.health then Add(HEALTH or "Health", g.health, current and Max(UnitHealthMax)) end
  -- the event counts mana whatever form you are in
  if g.power then
    Add(MANA or "Mana", g.power, current and Max(UnitPowerMax, Enum.PowerType.Mana))
  end
  for _, st in ipairs(STATS) do
    if g[st[1]] then Add(_G["SPELL_STAT" .. st[2] .. "_NAME"] or st[3], g[st[1]]) end
  end
  if g.talents and g.talents > 0 then
    parts[#parts + 1] = GOOD .. g.talents .. (g.talents == 1 and " talent point" or " talent points")
      .. "|r"
  end
  return #parts > 0 and table.concat(parts, "   ") or nil
end

local function GuildLine()
  local G = D.Loaded("MeioGuildRace") and MeioGuildRace
  if not (G and G.UI and G.UI.Summary and G.Board) then return nil end
  local ok, text = pcall(function() return G.UI.Summary(G.Board()) end)
  return ok and type(text) == "string" and text ~= "" and text or nil
end

local function Render(s, soFar)
  if not frame then Create() end
  local level = soFar and s.level or s.level + 1
  frame.title:SetText(soFar and ("Level %d so far"):format(s.level) or ("Level %d"):format(level))
  local sub = SubLine(s, soFar)
  frame.sub:SetText(sub or "")
  local y = -PAD - 36 - 8

  local parts, legend = Split(s)
  frame.bar:SetShown(parts ~= nil)
  if not parts then
    for _, t in ipairs(frame.bar.parts) do t:Hide() end
  end
  frame.legend:SetShown(parts ~= nil)
  if parts then
    frame.bar:SetPoint("TOPLEFT", PAD, y)
    local x, width = 0, W - 2 * PAD
    for i, t in ipairs(frame.bar.parts) do
      local w = parts[i] * width
      t:SetShown(w >= 1)
      t:ClearAllPoints()
      t:SetPoint("LEFT", frame.bar, "LEFT", x, 0)
      t:SetWidth(math.max(w, 1))
      x = x + w
    end
    frame.legend:SetPoint("TOPLEFT", PAD, y - 14)
    frame.legend:SetText(legend .. (s.partial and (MUTED .. "  (since install)|r") or ""))
    y = y - 14 - 16
  end

  local tiles = {
    { s.kills or 0, "Kills" }, { s.quests or 0, "Quests" },
    { (s.deaths or 0) > 0 and (BAD .. s.deaths .. "|r") or 0, "Deaths" },
    { (s.gold or 0) ~= 0 and D.Coins(s.gold, true) or "0", "Gold" },
  }
  for i, t in ipairs(frame.tiles) do
    t.value:ClearAllPoints()
    t.value:SetPoint("TOPLEFT", PAD + (i - 1) * (W - 2 * PAD) / 4, y - 4)
    t.value:SetText(tostring(tiles[i][1]))
    t.label:SetText(tiles[i][2])
  end
  y = y - 4 - 34

  local gains = D.Option("stats") and not soFar and C.GainsText(s)
  frame.gains:SetShown(gains and true or false)
  if gains then
    frame.gains:SetPoint("TOPLEFT", PAD, y - 4)
    frame.gains:SetText(gains)
    y = y - 4 - frame.gains:GetStringHeight() - 2
  end

  for _, r in ipairs(frame.rows) do r:SetShown(false) end
  local train = D.Option("train") and TrainRows(level, soFar)
  local shown = train and (train.head or #train.notes > 0)
  frame.line:SetShown(shown and true or false)
  frame.trainHead:SetShown(train and train.head and true or false)
  frame.trainHave:SetShown(train and train.head and true or false)
  if shown then
    y = y - 6
    frame.line:SetPoint("TOPLEFT", PAD, y)
    y = y - 8
    if train.head then
      frame.trainHead:SetPoint("TOPLEFT", PAD, y)
      frame.trainHead:SetText(train.head)
      frame.trainHave:SetPoint("TOPRIGHT", -PAD, y - 1)
      local money = GetMoney()
      local afford = not train.total or train.total <= money
      frame.trainHave:SetText((train.total and train.total > 0)
        and ((afford and "" or BAD) .. "Total " .. D.Coins(train.total)
          .. (afford and "" or "|r") .. MUTED .. " - you have|r " .. D.Coins(money))
        or "")
      y = y - 18
    end
    local n = math.min(#train.rows, MAX_ROWS)
    if #train.rows > MAX_ROWS then n = MAX_ROWS - 1 end
    for i = 1, n do
      local sp, r = train.rows[i], frame.rows[i]
      r.icon:SetTexture(sp.icon or 134400)
      r.name:SetText(sp.name .. (sp.rank and (MUTED .. " " .. sp.rank .. "|r") or ""))
      r.cost:SetText(sp.cost and D.Coins(sp.cost) or "")
      r:Place(y)
      y = y - 19
    end
    if n < #train.rows then
      local r = frame.rows[MAX_ROWS]
      r.icon:SetTexture(nil)
      local rest = { unpack(train.rows, n + 1) }
      r.name:SetText(MUTED .. ("and %d more|r"):format(#rest))
      r.cost:SetText(D.Coins(D.Train.Total(rest)))
      r:Place(y)
      y = y - 19
    end
    if #train.notes > 0 then
      frame.notes:SetPoint("TOPLEFT", PAD, y - 2)
      frame.notes:SetText(table.concat(train.notes, "\n"))
      y = y - 2 - frame.notes:GetStringHeight() - 4
    end
  end
  frame.notes:SetShown(shown and #train.notes > 0 or false)

  local guild = D.Option("guild") and GuildLine()
  frame.guild:SetShown(guild and true or false)
  if guild then
    frame.guild:SetPoint("TOPLEFT", PAD, y - 6)
    frame.guild:SetText(guild)
    y = y - 6 - frame.guild:GetStringHeight()
  end
  local hints = {}
  if D.Loaded("MeioStats") then hints[#hints + 1] = "Click: every level in MeioStats" end
  hints[#hints + 1] = "Right-click: close"
  frame.foot:SetPoint("TOPLEFT", PAD, y - 6)
  frame.foot:SetText(table.concat(hints, "\n"))
  y = y - 6 - math.max(frame.foot:GetStringHeight(), 16)
  frame:SetHeight(-y + PAD)
end

------------------------------------------------------------------------------ share
-- plain text: the chat box would show colour codes as typed
local function PlainCoins(c)
  c = math.floor(math.abs(c) + 0.5)
  local g, sv = math.floor(c / 10000), math.floor(c / 100) % 100
  if g > 0 then return g .. "g" .. (sv > 0 and (" " .. sv .. "s") or "") end
  if sv > 0 then return sv .. "s" end
  return (c % 100) .. "c"
end

local function Plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

-- "Level 34! Level 33 took 2h 10m (12m faster): 55% of XP from quests, 31 kills, 1 death,
-- +4g 20s"
function C.ShareText(s, soFar)
  local head = soFar and ("Level %d so far"):format(s.level)
    or ("Level %d!"):format(s.level + 1)
  local parts = {}
  if s.played then
    local took = soFar and D.Duration(s.played) or ("Level %d took %s"):format(s.level,
      D.Duration(s.played))
    local diff = not soFar and s.prevPlayed and s.prevPlayed - s.played
    if diff and math.abs(diff) >= 60 then
      took = took .. (" (%s %s)"):format(D.Duration(math.abs(diff)),
        diff > 0 and "faster" or "slower")
    end
    parts[#parts + 1] = took
  end
  local stats = {}
  local total = 0
  for _, sp in ipairs(SPLIT) do total = total + (s.xp[sp.key] or 0) end
  if total > 0 and (s.xp.quest or 0) > 0 then
    local pct = math.floor((s.xp.quest or 0) / total * 100 + 0.5)
    stats[#stats + 1] = pct .. "% of XP from quests"
  end
  stats[#stats + 1] = Plural(s.kills or 0, "kill")
  stats[#stats + 1] = Plural(s.deaths or 0, "death")
  if (s.gold or 0) ~= 0 then
    stats[#stats + 1] = (s.gold > 0 and "+" or "-") .. PlainCoins(s.gold)
  end
  local body = table.concat(stats, ", ")
  if #parts > 0 then return head .. " " .. parts[1] .. ": " .. body end
  return head .. " " .. body
end

-- into the chat box on its current channel; the player sends it with Enter
function C.Share(s, soFar)
  local text = C.ShareText(s, soFar)
  local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
  if not (open and pcall(open, text)) then D.Print(text) end
  return text
end

------------------------------------------------------------------------------ showing
-- Blizzard prints its own "Screen captured" line
local function TakeShot()
  if not D.Option("shot") then return end
  local ok, err = pcall(Screenshot)
  if not ok then geterrorhandler()(err) end
end

local function Show(s, soFar, auto)
  Render(s, soFar)
  frame.data = { s = s, soFar = soFar }
  frame:SetAlpha(1)
  frame:Show()
  frame:Raise()
  timeLeft = auto and SHOW_SECS or nil
  -- a moment for the card to draw before the picture
  if auto then
    C_Timer.After(0.5, function()
      if frame:IsShown() and frame.data.s == s then TakeShot() end
    end)
  end
end

function C.Frame() return frame end

-- a few seconds after the ding (MeioStats' and our level times settle), out of combat
function C.OnDing(newLevel)
  local s = D.Track.Summary(newLevel - 1)
  C_Timer.After(2.5, function()
    s = D.Track.Summary(newLevel - 1) or s
    if not s then return end
    D.char.last = s
    if not D.Option("auto") then return TakeShot() end
    if InCombatLockdown() or UnitAffectingCombat("player") then
      -- a second level in the same fight: the first gets its picture without a card
      if waiting then TakeShot() end
      waiting = s
    else
      Show(s, false, true)
    end
  end)
end

D.On("PLAYER_REGEN_ENABLED", function()
  if waiting then
    local s = waiting
    waiting = nil
    C_Timer.After(1, function() Show(s, false, true) end)
  end
end)

function C.ShowNow()
  local level = UnitLevel("player")
  local s = D.Track.Summary(level, true) or { level = level, xp = {}, partial = true }
  Show(s, true, false)
end

function C.ShareLast()
  local s = D.char.last
  if s then return C.Share(s, false) end
  local level = UnitLevel("player")
  local now = D.Track.Summary(level, true) or { level = level, xp = {}, partial = true }
  return C.Share(now, true)
end

function C.ShowLast()
  local s = D.char.last
  if s then Show(s, false, false) else C.ShowNow() end
end
