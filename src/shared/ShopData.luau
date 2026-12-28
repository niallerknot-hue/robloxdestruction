--!strict
local Types = require(script.Parent.Types)

local ShopData = {
	Skins = {
		default = {
			Id = "default",
			Name = "Standard Finish",
			PriceDollars = 0,
			Color = Color3.fromRGB(150, 150, 150),
			Material = Enum.Material.Metal,
			Description = "Default factory forged appearance.",
		},
		golden = {
			Id = "golden",
			Name = "Pure Gold",
			PriceDollars = 25000,
			GamePassId = 2028500272,
			Color = Color3.fromRGB(255, 215, 0),
			Material = Enum.Material.Glass,
			Description = "Shining solid 24k gold finish that gleams under the sun.",
		},
		magma = {
			Id = "magma",
			Name = "Molten Magma",
			PriceDollars = 75000,
			GamePassId = 2029034268,
			Color = Color3.fromRGB(255, 69, 0),
			Material = Enum.Material.Neon,
			Description = "Cracked volcanic rock glowing with molten lava.",
		},
		void_obsidian = {
			Id = "void_obsidian",
			Name = "Void Obsidian",
			PriceDollars = 150000,
			GamePassId = 2030108260,
			Color = Color3.fromRGB(20, 20, 35),
			Material = Enum.Material.SmoothPlastic,
			Description = "Deep midnight obsidian that absorbs all light.",
		},
		galaxy = {
			Id = "galaxy",
			Name = "Cosmic Galaxy",
			PriceDollars = 350000,
			GamePassId = 2029340258,
			Color = Color3.fromRGB(170, 0, 255),
			Material = Enum.Material.Neon,
			Description = "Forged in the heart of a nebula with cosmic hues.",
		},
	} :: { [string]: Types.SkinInfo },

	Auras = {
		none = {
			Id = "none",
			Name = "None",
			PriceDollars = 0,
			Color = Color3.new(1, 1, 1),
			ParticleType = "None",
			Description = "No aura equipped.",
		},
		dollar_rain = {
			Id = "dollar_rain",
			Name = "Dollar Shower",
			PriceDollars = 15000,
			GamePassId = 2029172263,
			Color = Color3.fromRGB(50, 205, 50),
			ParticleType = "CashRain",
			Description = "Green banknotes and coin sparks flutter around you as you walk.",
		},
		electric_storm = {
			Id = "electric_storm",
			Name = "Electric Storm",
			PriceDollars = 50000,
			GamePassId = 2028830266,
			Color = Color3.fromRGB(0, 191, 255),
			SecondaryColor = Color3.fromRGB(255, 255, 255),
			ParticleType = "Lightning",
			Description = "Crackling cyan electricity coils violently around your character.",
		},
		inferno_blaze = {
			Id = "inferno_blaze",
			Name = "Inferno Blaze",
			PriceDollars = 120000,
			GamePassId = 2029034269,
			Color = Color3.fromRGB(255, 60, 0),
			SecondaryColor = Color3.fromRGB(255, 200, 0),
			ParticleType = "Fire",
			Description = "Roaring flames burst from your feet and shoulders.",
		},
		shadow_rift = {
			Id = "shadow_rift",
			Name = "Shadow Rift",
			PriceDollars = 300000,
			GamePassId = 2030648258,
			Color = Color3.fromRGB(80, 0, 140),
			SecondaryColor = Color3.fromRGB(20, 0, 40),
			ParticleType = "Smoke",
			Description = "Dark ethereal void tendrils drift around you.",
		},
	} :: { [string]: Types.AuraInfo },

	CurrencyPacks = {
		{
			Id = "cash_starter",
			Name = "$5,000 Cash",
			Dollars = 5000,
			Robux = 49,
			DevProductId = 3718210185,
		},
		{
			Id = "cash_medium",
			Name = "$25,000 Cash",
			Dollars = 25000,
			Robux = 199,
			DevProductId = 3718210329,
		},
		{
			Id = "cash_mega",
			Name = "$100,000 Cash",
			Dollars = 100000,
			Robux = 599,
			DevProductId = 3718210379,
		},
		{
			Id = "cash_titan",
			Name = "$500,000 Cash",
			Dollars = 500000,
			Robux = 1499,
			DevProductId = 3718210435,
		},
	},
}

return ShopData
