-- What to train at a level, and what it costs: the shared MeioSpellList (SpellList.lua, the
-- class's trainer spells from the client's tables). Costs come from class trainer visits,
-- kept in MeioDingDB.costs (MeioTrainerCompare keeps its own; either one prices both).
local _, D = ...
local Tr = {}
D.Train = Tr

local function S() return MeioSpellList end

local function Row(e)
  local name, rank, icon = S().Info(e)
  return { name = name, rank = rank, icon = icon, level = e.level, cost = S().Cost(e), id = e.id }
end

local function Rows(spells)
  local out = {}
  for _, e in ipairs(spells) do out[#out + 1] = Row(e) end
  table.sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return (a.rank or "") < (b.rank or "")
  end)
  return out
end

-- spells first trainable at exactly this level, and older ones never trained
function Tr.At(level)
  local new, older = S().At(level)
  return Rows(new), Rows(older)
end

-- the next level above this one with new spells, and those spells
function Tr.Next(level)
  local best, list = S().Next(level)
  if best then return best, Rows(list) end
end

function Tr.Total(list)
  local c = 0
  for _, s in ipairs(list) do c = c + (s.cost or 0) end
  return c
end

function Tr.HasData() return #S().List() > 0 end
function Tr.HasCosts() return S().HasCosts() end

D.OnLoad(function(db, char)
  db.costs = db.costs or {}
  S().Attach(db.costs)
  -- 0.1.0 kept each visit's list per character: its costs still count
  if char and type(char.train) == "table" then
    for _, s in pairs(char.train) do
      if s.spellID and s.cost then S().Remember(s.spellID, nil, s.cost) end
    end
    char.train, char.trainSeen, char.trainNoFuture = nil, nil, nil
  end
end)
