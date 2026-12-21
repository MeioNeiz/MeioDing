-- Settings panel (Esc > Options > AddOns > MeioDing, or /ding settings): the checkboxes in
-- the same words as their chat toggles, then the card buttons.
local _, D = ...

local category

local function Toggle(key, name, tip)
  if not (Settings.RegisterProxySetting and Settings.CreateCheckbox) then return end
  local setting = Settings.RegisterProxySetting(category, "MEIODING_" .. key:upper(),
    Settings.VarType.Boolean, name, D.OPTIONS[key].default,
    function() return D.Option(key) end, function(v) D.SetOption(key, v) end)
  Settings.CreateCheckbox(category, setting, tip)
end

local function Register()
  if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory(D.TITLE)
  Toggle("auto", "Card at level-up", "A small card at the top of the screen when"
    .. " you level up: how long the level took, quests vs kills, deaths and gold. It waits"
    .. " until you are out of combat and fades after 30 seconds (/ding auto on||off).")
  if layout and CreateSettingsListSectionHeaderInitializer then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("On the card",
      "What the card shows besides the level's numbers. Type /ding help for every command."))
  end
  Toggle("train", "Spells to train", "The spells you can train at your new level and what"
    .. " they cost, from your last visit to your class trainer (/ding train on||off).")
  Toggle("guild", "Guild race place", "With MeioGuildRace: where you now stand"
    .. " in your guild and how far ahead or behind the next members are"
    .. " (/ding guild on||off).")
  Toggle("stats", "Stat gains", "Health, mana, each stat and talent points the level gave"
    .. " you, with your new health and mana (/ding stats on||off).")
  if layout and CreateSettingsListSectionHeaderInitializer then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Keepsake"))
  end
  Toggle("shot", "Screenshot", "A game screenshot at each level-up, with the card when it is set to"
    .. " show, saved in your Screenshots folder (/ding shot on||off).")
  if layout and CreateSettingsButtonInitializer then
    layout:AddInitializer(CreateSettingsButtonInitializer("Last level-up", "Show the card",
      function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        D.Card.ShowLast()
      end, "Close Settings and show the last level-up card (same as /ding).", true))
    layout:AddInitializer(CreateSettingsButtonInitializer("Card position", "Reset",
      D.ResetPosition, "Put the card back at the top of the screen (same as /ding reset).",
      true))
  end
  Settings.RegisterAddOnCategory(category)
end

D.On("PLAYER_LOGIN", function()
  local ok, err = pcall(Register)
  if not ok then geterrorhandler()(err) end
end)

function D.OpenSettings()
  if category then
    Settings.OpenToCategory(category:GetID())
  else
    D.Print("the Settings panel isn't available; /ding help lists every command")
  end
end
