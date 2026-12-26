--!strict
local Types = require(script.Parent.Types)

export type QuestTemplate = {
	Id: string,
	Kind: Types.QuestKind,
	Title: string, -- one %d, replaced by the goal
	ZoneId: string?,
	Goal: number,
	Reward: number,
}

local QuestData = {}

-- Goal and reward grow by this fraction of the base value per rebirth
QuestData.GoalGrowthPerRebirth = 0.25
QuestData.RewardGrowthPerRebirth = 0.5
-- A combo can't be grown forever inside one quest
QuestData.MaxComboGoal = 60

QuestData.Templates = {
	{ Id = "parts_small", Kind = "DestroyParts", Title = "Smash %d blocks", Goal = 60, Reward = 300 },
	{ Id = "parts_medium", Kind = "DestroyParts", Title = "Tear down %d blocks", Goal = 200, Reward = 900 },
	{ Id = "parts_large", Kind = "DestroyParts", Title = "Demolish %d blocks", Goal = 600, Reward = 2800 },
	{
		Id = "zone_village",
		Kind = "DestroyInZone",
		Title = "Smash %d blocks in the village",
		ZoneId = "Village",
		Goal = 80,
		Reward = 450,
	},
	{
		Id = "zone_market",
		Kind = "DestroyInZone",
		Title = "Wreck %d blocks at Kingsgate Market",
		ZoneId = "Market",
		Goal = 120,
		Reward = 1200,
	},
	{
		Id = "zone_castle",
		Kind = "DestroyInZone",
		Title = "Breach %d blocks of Castle Greywall",
		ZoneId = "Castle",
		Goal = 100,
		Reward = 2500,
	},
	{
		Id = "zone_hills",
		Kind = "DestroyInZone",
		Title = "Topple %d blocks in Watchtower Hills",
		ZoneId = "Hills",
		Goal = 60,
		Reward = 1000,
	},
	{
		Id = "zone_lake",
		Kind = "DestroyInZone",
		Title = "Break %d blocks by Mirror Lake",
		ZoneId = "Lake",
		Goal = 40,
		Reward = 800,
	},
	{
		Id = "zone_dock",
		Kind = "DestroyInZone",
		Title = "Smash %d blocks at the River Dock",
		ZoneId = "Dock",
		Goal = 40,
		Reward = 600,
	},
	{ Id = "level_one", Kind = "LevelStructures", Title = "Level %d building", Goal = 1, Reward = 700 },
	{ Id = "level_three", Kind = "LevelStructures", Title = "Level %d buildings", Goal = 3, Reward = 2400 },
	{ Id = "earn_small", Kind = "EarnDollars", Title = "Earn $%d from demolition", Goal = 500, Reward = 250 },
	{ Id = "earn_medium", Kind = "EarnDollars", Title = "Earn $%d from demolition", Goal = 3000, Reward = 1200 },
	{ Id = "earn_large", Kind = "EarnDollars", Title = "Earn $%d from demolition", Goal = 15000, Reward = 5000 },
	{ Id = "combo_short", Kind = "ReachCombo", Title = "Reach a %d hit combo", Goal = 5, Reward = 350 },
	{ Id = "combo_long", Kind = "ReachCombo", Title = "Reach a %d hit combo", Goal = 15, Reward = 1500 },
} :: { QuestTemplate }

function QuestData.Create(template: QuestTemplate, rebirths: number): Types.QuestState
	local goal = math.floor(template.Goal * (1 + rebirths * QuestData.GoalGrowthPerRebirth) + 0.5)
	if template.Kind == "ReachCombo" then
		goal = math.min(goal, QuestData.MaxComboGoal)
	end
	return {
		TemplateId = template.Id,
		Kind = template.Kind,
		Title = string.format(template.Title, goal),
		ZoneId = template.ZoneId,
		Goal = goal,
		Progress = 0,
		Reward = math.floor(template.Reward * (1 + rebirths * QuestData.RewardGrowthPerRebirth) + 0.5),
	}
end

return QuestData
