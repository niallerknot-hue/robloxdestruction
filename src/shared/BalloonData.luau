--!strict
-- Numbers shared by the hot air balloon's server and client
export type Weapon = { Id: string, Name: string, Damage: number, Radius: number, Cooldown: number }

return table.freeze({
	-- What the pilot can drop. The first is free; the rest are the levels of the balloon's Weapon upgrade in
	-- VehicleData, bought in order. A pilot may use any they own: the smaller ones reload faster.
	Weapons = {
		{ Id = "balloon_rocks", Name = "Rocks", Damage = 60, Radius = 5, Cooldown = 1 },
		{ Id = "balloon_boulder", Name = "Boulder", Damage = 130, Radius = 7, Cooldown = 1.4 },
		{ Id = "balloon_keg", Name = "Powder Keg", Damage = 280, Radius = 9, Cooldown = 1.9 },
		{ Id = "balloon_fire", Name = "Fire Barrel", Damage = 560, Radius = 11, Cooldown = 2.4 },
		{ Id = "balloon_bomb", Name = "Iron Bomb", Damage = 1100, Radius = 13, Cooldown = 3 },
		{ Id = "balloon_thunder", Name = "Thunder Bomb", Damage = 2000, Radius = 15, Cooldown = 3.8 },
	} :: { Weapon },
	DropOffset = -1.5, -- height of the release point, from the ground point under the basket
	MinDropHeight = 8, -- clear air needed below the release point
	ModelName = "HotAirBalloon", -- in workspace
	PadTag = "BalloonPad", -- the balloon stands on the top of this part
	HelmAttribute = "BalloonHelm",
	HealthAttribute = "Health",
	MaxHealthAttribute = "MaxHealth",
	Riders = 12, -- counting the pilot
	MaxHealth = 6000,
	MaxHitDamage = 500, -- so even the biggest weapon needs twelve hits
	HealDelay = 15,
	HealPerSecond = 150,
	RespawnSeconds = 5,
	ShooterReward = 150,
	ForwardSpeed = 26,
	ReverseSpeed = 14,
	ClimbSpeed = 14,
	TurnRate = 0.7, -- radians per second
	MaxHeight = 190,
	EdgeMargin = 40, -- kept this far inside the map
	AbandonSeconds = 90, -- an empty balloon away from its pad returns
})
