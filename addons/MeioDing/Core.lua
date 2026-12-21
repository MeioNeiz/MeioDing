-- MeioDing: a card at each level-up (how long the level took, quests vs kills, deaths, gold,
-- the spells to train now and their cost), then it fades. Track.lua counts per level
-- (MeioStats' numbers win when it's loaded), Train.lua lists what to train (the shared
-- MeioSpellList), Card.lua draws the card.
--   MeioDingDB = { options, pos, costs = MeioSpellList store }        account
--   MeioDingCharDB = { levels = { [lvl] = rec }, last }
local addonName, D = ...
MeioDing = D

D.TITLE = "MeioDing"

-- scenarios swap in fixed clocks
function D.Now() return time() end
function D.Clock() return GetTime() end

function D.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffb090ff" .. D.TITLE .. ":|r " .. msg)
end

-- secret values (combat chat, lockdown) can't be compared or parsed
local canaccess = canaccessvalue or function() return true end
function D.Usable(v) return v ~= nil and canaccess(v) end

function D.Loaded(name)
  return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) and true or false
end

-- 1h 05m / 12m 30s / 45s
function D.Duration(sec)
  if not sec then return nil end
  sec = math.max(0, math.floor(sec + 0.5))
  local d, h = math.floor(sec / 86400), math.floor(sec / 3600) % 24
  local m = math.floor(sec / 60) % 60
  if d > 0 then return ("%dd %dh"):format(d, h) end
  if h > 0 then return ("%dh %02dm"):format(h, m) end
  if m >= 10 then return m .. "m" end
  if m > 0 then return ("%dm %02ds"):format(m, sec % 60) end
  return sec .. "s"
end

-- 12g 34s / 5s 6c: two units at most, coin colours
function D.Coins(c, signed)
  if not c then return "-" end
  local neg = c < 0
  c = math.floor(math.abs(c) + 0.5)
  local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
  local text
  if g >= 100 then text = BreakUpLargeNumbers(g) .. G
  elseif g > 0 then text = g .. G .. (s > 0 and (" " .. s .. S) or "")
  elseif s > 0 then text = s .. S .. (cp > 0 and (" " .. cp .. C) or "")
  else text = cp .. C end
  return (neg and "-" or (signed and "+" or "")) .. text
end

local events = CreateFrame("Frame")
local handlers = {}
function D.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    events:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
events:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event]) do fn(...) end
end)

local loaders = {}
function D.OnLoad(fn) loaders[#loaders + 1] = fn end

D.OPTIONS = {
  auto = { label = "card at level-up", default = true },
  train = { label = "spells to train on the card", default = true },
  guild = { label = "guild race place", default = true },
  stats = { label = "stat gains on the card", default = false },
  shot = { label = "screenshot at each level-up", default = false },
}

function D.Option(key)
  local v = D.db and D.db.options[key]
  if v == nil then return D.OPTIONS[key].default end
  return v
end

function D.SetOption(key, on) D.db.options[key] = on end

D.On("ADDON_LOADED", function(name)
  if name ~= addonName then return end
  MeioDingDB = MeioDingDB or {}
  MeioDingCharDB = MeioDingCharDB or {}
  D.db, D.char = MeioDingDB, MeioDingCharDB
  D.db.options = D.db.options or {}
  D.char.levels = D.char.levels or {}
  for _, fn in ipairs(loaders) do fn(D.db, D.char) end
end)

---------------------------------------------------------------------------- slash
local function Cmd(text) return "|cffffd100" .. text .. "|r" end
local function OnOff(on) return on and "|cff80ff80on|r" or "|cffff8080off|r" end
local function Now(key) return " (now " .. (D.Option(key) and "on" or "off") .. ")" end

local HELP = {
  { "/ding", "show the last level-up card again" },
  { "/ding now", "this level so far, and what to train at the next" },
  { "/ding share", "put the last level-up in your chat box to send" },
  { "/ding auto on||off", function() return "the card at each level-up" .. Now("auto") end },
  { "/ding train on||off", function()
    return "spells to train and their cost on the card" .. Now("train")
  end },
  { "/ding guild on||off", function()
    return "your place in the guild race, with MeioGuildRace" .. Now("guild")
  end },
  { "/ding stats on||off", function()
    return "health, mana and stats gained, on the card" .. Now("stats")
  end },
  { "/ding shot on||off", function()
    return "a screenshot at each level-up, with the card when it shows" .. Now("shot")
  end },
  { "/ding reset", "put the card back at the top of the screen" },
}

local function Help()
  D.Print("a card at each level-up: time, quests vs kills, deaths, gold, spells to train")
  for _, h in ipairs(HELP) do
    local text = h[2]
    if type(text) == "function" then text = text() end
    DEFAULT_CHAT_FRAME:AddMessage("  " .. Cmd(h[1] --[[@as string]]) .. " - " .. text)
  end
  DEFAULT_CHAT_FRAME:AddMessage("  Settings: Esc > Options > AddOns > " .. D.TITLE .. " ("
    .. Cmd("/ding settings") .. ")")
end

local function OptionCmd(key, word, typed)
  local on
  if word == "on" then on = true
  elseif word == "off" then on = false
  elseif word == "" then on = not D.Option(key)
  else
    D.Print('unknown command "' .. typed .. '"')
    return Help()
  end
  D.SetOption(key, on)
  D.Print(D.OPTIONS[key].label .. " " .. OnOff(on))
end

function D.ResetPosition()
  D.Card.ResetPosition()
  D.Print("card moved back to the top of the screen")
end

local commands = {
  help = Help,
  ["?"] = Help,
  now = function() D.Card.ShowNow() end,
  share = function() D.Card.ShareLast() end,
  auto = function(rest) return OptionCmd("auto", rest:lower(), "auto " .. rest) end,
  train = function(rest) return OptionCmd("train", rest:lower(), "train " .. rest) end,
  guild = function(rest) return OptionCmd("guild", rest:lower(), "guild " .. rest) end,
  stats = function(rest) return OptionCmd("stats", rest:lower(), "stats " .. rest) end,
  shot = function(rest) return OptionCmd("shot", rest:lower(), "shot " .. rest) end,
  reset = function() D.ResetPosition() end,
  settings = function() D.OpenSettings() end,
  options = function() D.OpenSettings() end,
}

local function Slash(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "" then return D.Card.ShowLast() end
  local fn = commands[cmd]
  if fn then return fn(rest) end
  D.Print('unknown command "' .. cmd .. '"')
  Help()
end

SLASH_MEIODING1 = "/ding"
SlashCmdList.MEIODING = Slash

function MeioDing_OnAddonCompartmentClick() D.Card.ShowLast() end
