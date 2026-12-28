--!strict
-- Numbers shared by the hot air balloon's server and client
export type Weapon = { Id: string, Name: string, Damage: number, Radius: number, Cooldown: number }

return table.freeze({
	-- What the pilot can drop. The first is free; the rest are the levels of the balloon's Weapon upgrade in
	-- VehicleData, bought in order. A pilot may use any they own: the smaller ones reload faster.
	Weapons = {
		{ Id = "balloon_rocks", Name = "Rocks", Damage = 600, Radius = 6, Cooldown = 1 },
		{ Id = "balloon_boulder", Name = "Boulder", Damage = 1800, Radius = 8, Cooldown = 1.4 },
		{ Id = "balloon_keg", Name = "Powder Keg", Damage = 4500, Radius = 11, Cooldown = 1.9 },
		{ Id = "balloon_fire", Name = "Fire Barrel", Damage = 9000, Radius = 14, Cooldown = 2.4 },
		{ Id = "balloon_bomb", Name = "Iron Bomb", Damage = 16000, Radius = 18, Cooldown = 3 },
		{ Id = "balloon_thunder", Name = "Thunder Bomb", Damage = 30000, Radius = 22, Cooldown = 3.8 },
	} :: { Weapon },
	DropOffset = -1.5, -- height of the release point, from the ground point under the basket
	MinDropHeight = 8, -- clear air needed below the release point
	ModelName = "HotAirBalloon", -- in workspace
	PadTag = "BalloonPad", -- the balloon stands on the top of this part
	HelmAttribute = "BalloonHelm",
	HealthAttribute = "Health",
	MaxHealthAttribute = "MaxHealth",
	Riders = 12, -- counting the pilot
	MaxHealth = 40000,
	MaxHitDamage = 10000, -- so even the biggest weapon needs four hits
	HealDelay = 15,
	HealPerSecond = 1000,
	RespawnSeconds = 5,
	ShooterReward = 500,
	ForwardSpeed = 26,
	ReverseSpeed = 14,
	ClimbSpeed = 14,
	TurnRate = 0.7, -- radians per second
	MaxHeight = 190,
	EdgeMargin = 40, -- kept this far inside the map
	AbandonSeconds = 90, -- an empty balloon away from its pad returns
})
