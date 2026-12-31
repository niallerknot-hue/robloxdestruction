--!strict
-- The wrecking crew: helpers hired for good, who chip away at the village while their employer is in the server.
-- They are meant to be a steady trickle, well below what an active player earns.
local Types = require(script.Parent.Types)

local WorkerData = {
	SourceId = "worker", -- DamageSource.Id
	MaxLevel = 5,
	-- A level's price, as a share of the hire price, for levels 2 to 5
	UpgradeShares = { 0.8, 1.6, 3.2, 6.4 },
	DamageGrowth = 1.4, -- per level
	PayGrowth = 1.2, -- per level: walking takes most of their time, so damage alone would hardly pay
	WalkSpeed = 11, -- studs per second
	SearchRadius = 90, -- how far from their employer they look for something to break
	LeashRadius = 160, -- further than this from their employer they give up and come back

	Order = { "peasant", "stonemason", "blacksmith", "sapper", "ogre" },
	Workers = {
		peasant = {
			Id = "peasant",
			Name = "Peasant",
			Description = "Has a cudgel and a grudge. Slow but keen.",
			Damage = 15,
			Radius = 3,
			Cooldown = 1.6,
			HirePrice = 500,
			Style = "Swing",
			Scale = 1,
		},
		stonemason = {
			Id = "stonemason",
			Name = "Stonemason",
			Description = "Built half of these walls, so knows where the weak spots are.",
			Damage = 32,
			Radius = 3.2,
			Cooldown = 1.6,
			HirePrice = 1800,
			Style = "Swing",
			Scale = 1,
		},
		blacksmith = {
			Id = "blacksmith",
			Name = "Blacksmith",
			Description = "Swings a hammer all day anyway. Happier hitting houses.",
			Damage = 70,
			Radius = 3.5,
			Cooldown = 1.7,
			HirePrice = 6000,
			Style = "Swing",
			Scale = 1.1,
		},
		sapper = {
			Id = "sapper",
			Name = "Sapper",
			Description = "Lobs little powder pots and giggles.",
			Damage = 130,
			Radius = 5.5,
			Cooldown = 3.2,
			HirePrice = 14000,
			Style = "Throw",
			Scale = 1,
		},
		ogre = {
			Id = "ogre",
			Name = "Ogre",
			Description = "Works for food. Does not use a hammer, is one.",
			Damage = 300,
			Radius = 6.5,
			Cooldown = 3,
			HirePrice = 40000,
			Style = "Smash",
			Scale = 1.8,
		},
	} :: { [string]: Types.WorkerInfo },
}

-- 0 if not hired
function WorkerData.GetLevel(crew: { [string]: number }?, workerId: string): number
	return math.clamp(crew and crew[workerId] or 0, 0, WorkerData.MaxLevel)
end

function WorkerData.GetDamage(workerId: string, level: number): number
	return math.floor(WorkerData.Workers[workerId].Damage * WorkerData.DamageGrowth ^ (level - 1) + 0.5)
end

-- How much of each brick's worth they bring back, 1 at level 1
function WorkerData.GetPay(level: number): number
	return WorkerData.PayGrowth ^ (level - 1)
end

-- Level 1 is hiring them
function WorkerData.GetPrice(workerId: string, level: number): number
	local hire = WorkerData.Workers[workerId].HirePrice
	return if level <= 1 then hire else math.floor(hire * WorkerData.UpgradeShares[level - 1] + 0.5)
end

-- The id BuyItem takes, with category "Worker"
function WorkerData.ItemId(workerId: string, level: number): string
	return string.format("%s.%d", workerId, level)
end

return WorkerData
