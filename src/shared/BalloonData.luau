--!strict
-- Numbers shared by the hot air balloon's server and client
return table.freeze({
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
