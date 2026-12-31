--!strict
local Constants = {
	CollisionGroups = {
		Default = "Default",
		Players = "Players",
		Debris = "Debris",
		Destructibles = "Destructibles",
	},
	Tags = {
		Destructible = "Destructible",
		Debris = "Debris",
		VillageStructure = "VillageStructure",
	},
	Remotes = {
		WeaponAction = "WeaponAction", -- client to server: ("Swing" and so on, position); see WeaponService
		WeaponEffect = "WeaponEffect", -- server to all clients: (Types.WeaponEffect)
		WeaponStatus = "WeaponStatus", -- server to one player: (Types.WeaponStatus)
		CrewChanged = "CrewChanged", -- server to all clients: see WorkerService
		SetCrewResting = "SetCrewResting", -- client to server: (resting)
		DamageDealt = "DamageDealt",
		CurrencyChanged = "CurrencyChanged",
		BuyItem = "BuyItem",
		EquipItem = "EquipItem",
		SyncInventory = "SyncInventory",
		PlayDestructionFX = "PlayDestructionFX",
		NotifyMessage = "NotifyMessage",
		ComboChanged = "ComboChanged",
		EventChanged = "EventChanged",
		RequestRebirth = "RequestRebirth",
		ClaimDaily = "ClaimDaily",
		RentSiege = "RentSiege",
		SummonSiege = "SummonSiege",
		DismissSiege = "DismissSiege",
		FireSiege = "FireSiege",
		SiegeLaunched = "SiegeLaunched",
		SiegeChanged = "SiegeChanged",
		PlaceCart = "PlaceCart",
		RemoveCart = "RemoveCart",
		CartControl = "CartControl",
		BalloonLift = "BalloonLift",
		BalloonExploded = "BalloonExploded",
		DropBalloonWeapon = "DropBalloonWeapon",
		BalloonWeaponDropped = "BalloonWeaponDropped",
		FireVehicleGun = "FireVehicleGun",
		VehicleGunFired = "VehicleGunFired",
	},
	Settings = {
		DebrisLifetime = 3.0,
		DebrisFadeTime = 0.8,
		StructureRespawnTime = 35.0,
		DefaultPartHealth = 50,
		MinImpulseForce = 25,
		MaxImpulseForce = 65,
	},
	Destruction = {
		BrickSize = 4,
		BrickHealth = 150,
		FalloffMin = 0.25,
		FragmentsPerBrick = 4,
		MaxFragments = 800,
		FragmentLifetime = 6,
		FallingBrickLifetime = 8,
		MaxBricksPerAttack = 600,
		StructureRestoreDelay = 35,
		RegenThreshold = 0.6,
		DamageShadeThreshold = 0.25,
		DamageShadeMaxDarkness = 0.5,
		ContactTolerance = 0.2,
		OverlapMin = 0.2,
		GroundTolerance = 0.5,
		UpwardImpulseFraction = 0.45,
		SpatialPad = 0.1,
		LooseContactTolerance = 0.6,
		MaxFragmentsPerAttack = 120,
		MaxFxEventsPerAttack = 12,
		CollapseRewardFraction = 0.5,
		-- Every payment for destruction is multiplied by one of these. Measured in play, see reports/027.
		RewardScale = 0.3,
		WorkerRewardScale = 0.25,
		RegenBatchSize = 100,
		RegenBlockedRetryDelay = 5,
	},
	Combat = {
		MeleeReach = 6,
		MeleeFacingDegrees = 60,
		MeleeServerSlack = 2,
		LauncherReach = 120,
		LauncherServerSlack = 15,
	},
	-- Health and dollar reward for one brick of each building material
	BrickTypes = {
		Plaster = { Health = 100, Reward = 4 },
		Timber = { Health = 120, Reward = 5 },
		Roof = { Health = 90, Reward = 4 },
		Stone = { Health = 260, Reward = 9 },
		CastleStone = { Health = 700, Reward = 22 },
		Glass = { Health = 20, Reward = 2 },
	},
	Combo = {
		WindowSeconds = 4,
		BonusPerHit = 0.1,
		MaxMultiplier = 2,
	},
	Rebirth = {
		BaseCost = 1000000,
		CostGrowth = 2.5,
		BonusPerRebirth = 0.25,
	},
	Daily = {
		CooldownSeconds = 72000, -- 20 hours
		StreakResetSeconds = 172800, -- 48 hours
		Rewards = { 100, 150, 200, 300, 400, 600, 1000 },
	},
	Quests = {
		ActiveCount = 3,
	},
	Events = {
		IntervalSeconds = 480,
		DurationSeconds = 90,
		Multiplier = 2,
	},
	Siege = {
		Gravity = 90, -- studs per second squared, used for every siege projectile
		SummonCooldown = 5,
		WarnSeconds = 30, -- tell the player this long before a rental ends
	},
	Autosave = {
		IntervalSeconds = 120,
	},
	-- Named areas on the map. Bounds are world X/Z in studs. The first match wins.
	Zones = {
		{ Id = "Castle", Name = "Castle Greywall", MinX = 440, MaxX = 775, MinZ = -185, MaxZ = 20, Bonus = 150 },
		{ Id = "Market", Name = "Kingsgate Market", MinX = 335, MaxX = 600, MinZ = -190, MaxZ = 70, Bonus = 125 },
		{ Id = "Village", Name = "Old English Village", MinX = -220, MaxX = 140, MinZ = -150, MaxZ = 190, Bonus = 50 },
		{ Id = "Hills", Name = "Watchtower Hills", MinX = 140, MaxX = 335, MinZ = -330, MaxZ = -75, Bonus = 100 },
		{ Id = "Lake", Name = "Mirror Lake", MinX = 190, MaxX = 440, MinZ = 110, MaxZ = 355, Bonus = 100 },
		{ Id = "Dock", Name = "River Dock", MinX = -300, MaxX = -220, MinZ = 0, MaxZ = 130, Bonus = 75 },
	},
}

return Constants
