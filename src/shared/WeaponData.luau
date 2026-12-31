--!strict
-- The four weapons. Each plays differently; a level makes one stronger, it never becomes another weapon.
-- Every weapon a player owns is in their hotbar at once. WeaponService (server) and CombatController (client) read this.
local Types = require(script.Parent.Types)

local WeaponData = {
	StarterId = "war_hammer",
	MaxLevel = 6,
	Order = { "war_hammer", "grapple_chain", "powder_barrels", "dragon_horn" },
	-- Dollars for levels 2 to 6, before the weapon's UpgradeFactor
	UpgradePrices = { 1500, 5000, 16000, 48000, 140000 },

	Weapons = {
		war_hammer = {
			Id = "war_hammer",
			Name = "War Hammer",
			AimMode = "Melee",
			PriceDollars = 0,
			UpgradeFactor = 1,
			Description = "Swing it, or hold to charge and leap into a slam that cracks the street and bursts walls.",
			-- Damage, Radius and Cooldown are the swing. Slam* are the charged leap; its crack runs SlamLength ahead.
			Levels = {
				{
					Damage = 50,
					Radius = 5.5,
					Cooldown = 0.65,
					SlamDamage = 110,
					SlamRadius = 7,
					SlamLength = 24,
					SlamCooldown = 7,
				},
				{
					Damage = 70,
					Radius = 5.8,
					Cooldown = 0.62,
					SlamDamage = 150,
					SlamRadius = 7.3,
					SlamLength = 30,
					SlamCooldown = 6.6,
				},
				{
					Damage = 100,
					Radius = 6.2,
					Cooldown = 0.6,
					SlamDamage = 210,
					SlamRadius = 7.6,
					SlamLength = 36,
					SlamCooldown = 6.2,
				},
				{
					Damage = 140,
					Radius = 6.6,
					Cooldown = 0.57,
					SlamDamage = 290,
					SlamRadius = 8,
					SlamLength = 42,
					SlamCooldown = 5.8,
				},
				{
					Damage = 200,
					Radius = 7,
					Cooldown = 0.54,
					SlamDamage = 400,
					SlamRadius = 8.5,
					SlamLength = 50,
					SlamCooldown = 5.4,
				},
				{
					Damage = 280,
					Radius = 7.5,
					Cooldown = 0.5,
					SlamDamage = 560,
					SlamRadius = 9,
					SlamLength = 60,
					SlamCooldown = 5,
				},
			},
		},
		grapple_chain = {
			Id = "grapple_chain",
			Name = "Grapple Chain",
			AimMode = "Mouse",
			PriceDollars = 6000,
			UpgradeFactor = 1.5,
			Description = "Throw the hook into a wall or tower, lean back, and drag it down on top of the street.",
			-- The hook bites, strains for StrainSeconds, then tears out everything within Radius towards the thrower
			Levels = {
				{ Damage = 400, Radius = 7, Cooldown = 6, Range = 70, StrainSeconds = 1.2 },
				{ Damage = 560, Radius = 7.8, Cooldown = 5.6, Range = 76, StrainSeconds = 1.1 },
				{ Damage = 800, Radius = 8.6, Cooldown = 5.2, Range = 82, StrainSeconds = 1 },
				{ Damage = 1150, Radius = 9.4, Cooldown = 4.8, Range = 88, StrainSeconds = 0.9 },
				{ Damage = 1600, Radius = 10.2, Cooldown = 4.4, Range = 94, StrainSeconds = 0.8 },
				{ Damage = 2200, Radius = 11, Cooldown = 4, Range = 100, StrainSeconds = 0.7 },
			},
		},
		powder_barrels = {
			Id = "powder_barrels",
			Name = "Powder Barrels",
			AimMode = "Mouse",
			PriceDollars = 30000,
			UpgradeFactor = 2,
			Description = "Stick barrels all over a building, then set them off one after another.",
			-- Damage and Radius are per barrel. Count is how many can be carried or stuck at once; one returns every Recharge.
			Levels = {
				{ Damage = 260, Radius = 10, Cooldown = 0.45, Range = 60, Count = 3, Recharge = 4 },
				{ Damage = 370, Radius = 11, Cooldown = 0.45, Range = 60, Count = 4, Recharge = 3.6 },
				{ Damage = 530, Radius = 12, Cooldown = 0.4, Range = 65, Count = 5, Recharge = 3.3 },
				{ Damage = 760, Radius = 13, Cooldown = 0.4, Range = 65, Count = 6, Recharge = 3 },
				{ Damage = 1100, Radius = 14, Cooldown = 0.35, Range = 70, Count = 7, Recharge = 2.7 },
				{ Damage = 1600, Radius = 15, Cooldown = 0.35, Range = 70, Count = 8, Recharge = 2.4 },
			},
		},
		dragon_horn = {
			Id = "dragon_horn",
			Name = "Dragon Horn",
			AimMode = "Mouse",
			PriceDollars = 120000,
			UpgradeFactor = 3,
			Description = "Sound the horn and a dragon sweeps down the street you point at, breathing fire.",
			-- The fire runs Length along the ground through the aimed point, away from the caller; one strike every 10 studs
			Levels = {
				{ Damage = 500, Radius = 12, Cooldown = 90, Range = 150, Length = 90 },
				{ Damage = 700, Radius = 13, Cooldown = 84, Range = 150, Length = 100 },
				{ Damage = 1000, Radius = 14, Cooldown = 78, Range = 160, Length = 112 },
				{ Damage = 1450, Radius = 15, Cooldown = 72, Range = 160, Length = 125 },
				{ Damage = 2100, Radius = 16, Cooldown = 66, Range = 170, Length = 138 },
				{ Damage = 3000, Radius = 17, Cooldown = 60, Range = 170, Length = 150 },
			},
		},
	} :: { [string]: Types.WeaponInfo },
}

-- 1 for a weapon with no stored upgrades
function WeaponData.GetLevel(levels: { [string]: number }?, weaponId: string): number
	return math.clamp(levels and levels[weaponId] or 1, 1, WeaponData.MaxLevel)
end

function WeaponData.GetStats(levels: { [string]: number }?, weaponId: string): Types.WeaponLevel
	return WeaponData.Weapons[weaponId].Levels[WeaponData.GetLevel(levels, weaponId)]
end

-- The price of reaching a level (2 or more) from the one below
function WeaponData.GetUpgradePrice(weaponId: string, level: number): number
	return WeaponData.UpgradePrices[level - 1] * WeaponData.Weapons[weaponId].UpgradeFactor
end

-- The id BuyItem takes, with category "WeaponUpgrade". It names the level, so a double press can't buy two.
function WeaponData.UpgradeItemId(weaponId: string, level: number): string
	return string.format("%s.%d", weaponId, level)
end

return WeaponData
