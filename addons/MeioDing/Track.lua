-- Our own numbers per level, so the card works without MeioStats:
--   char.levels[lvl] = { startPlayed, played, xp = { quest, explore, total }, kills, quests,
--     deaths, gold, partial, dinged }
--   played: seconds of /played spent in the level (TIME_PLAYED_MSG gives the time in the
--   current level, so it is exact even for a level we joined part way); partial: we weren't
--   there from its start, so the counts are short.
-- XP: every change measured from UnitXP; quest and exploring XP come with their own events,
-- the rest is kills (rested bonus included). A kill is a "dies, you gain" chat line.
-- When MeioStats is loaded, Summary() takes its level record instead (same fields, finer
-- XP sources, gold without trading).
local _, D = ...
local T = {}
D.Track = T

local char
local played          -- { total, at = D.Clock() } from TIME_PLAYED_MSG
local last            -- { xp, max, level }

function T.Rec(level, fresh)
  local rec = char.levels[level]
  if not rec then
    rec = { xp = {}, kills = 0, quests = 0, deaths = 0, gold = 0, partial = not fresh or nil }
    char.levels[level] = rec
  end
  return rec
end

local function Current() return T.Rec(UnitLevel("player")) end

------------------------------------------------------------------------------ played time
-- RequestTimePlayed prints to chat; the chat frames are muted while our request is out
local muted = {}
local function Unmute()
  for _, f in ipairs(muted) do f:RegisterEvent("TIME_PLAYED_MSG") end
  wipe(muted)
end

function T.RequestPlayed()
  if #muted == 0 then
    for i = 1, NUM_CHAT_WINDOWS or 10 do
      local f = _G["ChatFrame" .. i]
      if f and f:IsEventRegistered("TIME_PLAYED_MSG") then
        f:UnregisterEvent("TIME_PLAYED_MSG")
        muted[#muted + 1] = f
      end
    end
    C_Timer.After(10, Unmute)
  end
  RequestTimePlayed()
end

-- MeioStats asks at login and after each ding; we only listen then
local function Ask() if not D.Loaded("MeioStats") then T.RequestPlayed() end end

function T.PlayedNow()
  return played and played.total + (D.Clock() - played.at)
end

D.On("TIME_PLAYED_MSG", function(total, levelTime)
  if #muted > 0 then C_Timer.After(0, Unmute) end
  if not (D.Usable(total) and D.Usable(levelTime)) then return end
  played = { total = total, at = D.Clock() }
  Current().startPlayed = total - levelTime
end)

------------------------------------------------------------------------------ XP and kills
local function Pattern(fmt)
  if not fmt then return nil end
  local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%s", "(.-)"):gsub("%%d", "(%%d+)")
  return "^" .. p
end

local P = {}

local function AddXP(level, kind, n)
  if n <= 0 then return end
  local rec = T.Rec(level)
  rec.xp[kind] = (rec.xp[kind] or 0) + n
end

local function Measure()
  local xp, max, lvl = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
  if not (D.Usable(xp) and D.Usable(max)) then return end
  if last then
    if lvl > last.level then
      AddXP(last.level, "total", last.max - last.xp)
      AddXP(lvl, "total", xp)
    elseif lvl == last.level then
      -- XP fell without a new level: the ding's XP update came before UnitLevel moved;
      -- keep the old state so the next update splits the gain across the two levels
      if xp < last.xp then return end
      AddXP(lvl, "total", xp - last.xp)
    end
  end
  last = { xp = xp, max = max, level = lvl }
end

local function OnCombatXP(msg)
  if not D.Usable(msg) then return end
  if msg:match(P.rested or "^$") or msg:match(P.kill or "^$") then
    local rec = Current()
    rec.kills = (rec.kills or 0) + 1
  end
end

local lastExplore
local function OnSystem(msg)
  if not D.Usable(msg) or msg == lastExplore then return end
  local _, xp = msg:match(P.explore or "^$")
  xp = tonumber(xp)
  if not xp then return end
  lastExplore = msg
  C_Timer.After(1, function() lastExplore = nil end)
  AddXP(UnitLevel("player"), "explore", xp)
end

------------------------------------------------------------------------------ gold
-- every change of your money except while a mailbox, trade, guild bank or auction house is
-- open (moving gold between characters isn't levelling); kept 1 s after the close, as the
-- last money update can land after it
local money
local trading = {}

local function Trading()
  local now = D.Clock()
  for _, v in pairs(trading) do
    if v == true or now < v then return true end
  end
  return false
end

for open, close in pairs({ MAIL_SHOW = "MAIL_CLOSED", TRADE_SHOW = "TRADE_CLOSED",
  AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED",
  GUILDBANKFRAME_OPENED = "GUILDBANKFRAME_CLOSED" }) do
  D.On(open, function() trading[open] = true end)
  D.On(close, function() trading[open] = D.Clock() + 1 end)
end

D.On("PLAYER_MONEY", function()
  local m = GetMoney()
  local d = money and m - money or 0
  money = m
  if d == 0 or Trading() then return end
  local rec = Current()
  rec.gold = (rec.gold or 0) + d
end)

------------------------------------------------------------------------------ summary
local function MeioStatsRec(level)
  local db = D.Loaded("MeioStats") and MeioStatsCharDB
  return db and type(db.levels) == "table" and db.levels[level] or nil
end

local function FromMeioStats(ms)
  local x = ms.xp or {}
  return {
    played = ms.played, kills = ms.kills, quests = ms.quests, deaths = ms.deaths,
    gold = ms.gold, partial = ms.partial, source = "MeioStats",
    xp = { quest = x.quest or 0, kill = (x.kill or 0) + (x.rested or 0),
      explore = x.explore or 0, other = x.other or 0 },
  }
end

local function FromOwn(rec)
  local x = rec.xp or {}
  local quest, explore = x.quest or 0, x.explore or 0
  return {
    played = rec.played, kills = rec.kills, quests = rec.quests, deaths = rec.deaths,
    gold = rec.gold, partial = rec.partial,
    xp = { quest = quest, explore = explore,
      kill = math.max(0, (x.total or 0) - quest - explore), other = 0 },
  }
end

-- The level's numbers for the card: MeioStats' record when it has a whole one, else ours.
-- so far: the level you're in now, played up to this moment
function T.Summary(level, soFar)
  local ms, own = MeioStatsRec(level), char.levels[level]
  local s
  if ms and not ms.partial then s = FromMeioStats(ms)
  elseif own then s = FromOwn(own)
  elseif ms then s = FromMeioStats(ms)
  else return nil end
  s.level = level
  if soFar then
    local now, start = T.PlayedNow(), (own and own.startPlayed) or (ms and ms.startPlayed)
    s.played = now and start and now - start or nil
  else
    s.played = s.played or (own and own.played) or (ms and ms.played)
  end
  local nextOwn = not soFar and char.levels[level + 1]
  s.gains = nextOwn and nextOwn.gains or nil
  local prevMs, prevOwn = MeioStatsRec(level - 1), char.levels[level - 1]
  s.prevPlayed = (prevMs and prevMs.played) or (prevOwn and prevOwn.played)
  return s
end

------------------------------------------------------------------------------ events
D.OnLoad(function(_, c)
  char = c
  P.rested = Pattern(COMBATLOG_XPGAIN_EXHAUSTION1)
  P.kill = Pattern(COMBATLOG_XPGAIN_FIRSTPERSON)
  P.explore = Pattern(ERR_ZONE_EXPLORED_XP)
end)

local entered
D.On("PLAYER_ENTERING_WORLD", function()
  money = GetMoney()
  Current()
  Measure()
  if entered then return end
  entered = true
  -- after the login requests of other addons (MeioStats' at 4 s)
  C_Timer.After(6, Ask)
end)

D.On("PLAYER_XP_UPDATE", function(unit)
  if unit == nil or unit == "player" then Measure() end
end)

-- the game's own numbers for what this level gave; health and mana new totals are read when
-- the card shows (the max values move a moment after the event)
local GAINS = { "health", "power", "talents", "pvp", "str", "agi", "sta", "int", "spi" }

local function Gains(...)
  local g = {}
  for i, key in ipairs(GAINS) do
    local v = select(i, ...)
    if D.Usable(v) and type(v) == "number" and v ~= 0 and key ~= "pvp" then g[key] = v end
  end
  return next(g) and g or nil
end

D.On("PLAYER_LEVEL_UP", function(newLevel, ...)
  if not D.Usable(newLevel) then return end
  local old = T.Rec(newLevel - 1)
  local now = T.PlayedNow()
  if now and old.startPlayed then old.played = now - old.startPlayed end
  old.dinged = D.Now()
  -- XP already measured into the new level (event order varies) is kept
  local rec = T.Rec(newLevel, true)
  rec.partial, rec.startPlayed = nil, now
  rec.gains = Gains(...)
  Measure()
  -- the client's level time is exact; ours is off by the time since the last request
  C_Timer.After(2, Ask)
  D.Card.OnDing(newLevel)
end)

D.On("QUEST_TURNED_IN", function(_, xp)
  local rec = Current()
  rec.quests = (rec.quests or 0) + 1
  if D.Usable(xp) and type(xp) == "number" then AddXP(UnitLevel("player"), "quest", xp) end
end)

D.On("PLAYER_DEAD", function()
  local rec = Current()
  rec.deaths = (rec.deaths or 0) + 1
end)

D.On("CHAT_MSG_COMBAT_XP_GAIN", OnCombatXP)
D.On("CHAT_MSG_SYSTEM", OnSystem)
D.On("UI_INFO_MESSAGE", function(_, msg) OnSystem(msg) end)
