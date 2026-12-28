--!strict
-- The guns on rail carts and rowboats, and the vehicle upgrades sold for dollars. Upgrades belong to the player and
-- work on whichever cart, boat or balloon they are driving.
local BalloonData = require(script.Parent.BalloonData)

export type VehicleId = "Cart" | "Boat" | "Balloon"
export type UpgradeId = "Power" | "FireRate" | "Speed" | "Weapon"
export type Upgrade = {
	Id: UpgradeId,
	Name: string,
	Unit: string,
	Values: { number },
	Names: { string }?, -- when each level is a thing of its own, such as a new weapon
}
export type Vehicle = { Id: VehicleId, Name: string, PriceFactor: number, Upgrades: { Upgrade } }
export type Levels = { [string]: { [string]: number } }

local balloonDamage: { number } = {}
local balloonNames: { string } = {}
for _, weapon in BalloonData.Weapons do
	table.insert(balloonDamage, weapon.Damage)
	table.insert(balloonNames, weapon.Name)
end

local VehicleData = {
	MaxLevel = 5,
	-- Dollars for levels 1 to 5, before the vehicle's PriceFactor
	LevelPrices = { 15000, 45000, 120000, 300000, 750000 },

	Gun = {
		Id = "vehicle_gun", -- DamageSource.Id
		Radius = 4,
		Range = 180,
		BallSpeed = 240,
		MaxPitchDown = 35, -- degrees the barrel can dip below level
		SwivelName = "GunSwivel", -- the part that turns; its LookVector is the barrel's direction
		MuzzleName = "GunMuzzle", -- an Attachment on the swivel, at the end of the barrel
		BoatHelmAttribute = "BoatHelm", -- true on a rowboat's VehicleSeat
	},

	Order = { "Cart", "Boat", "Balloon" } :: { VehicleId },
	-- Values[1] is level 0, what everybody has for free
	Vehicles = {
		Cart = {
			Id = "Cart",
			Name = "Rail Cart",
			PriceFactor = 1,
			Upgrades = {
				{ Id = "Power", Name = "Gun Power", Unit = "damage", Values = { 60, 100, 160, 240, 350, 500 } },
				{ Id = "FireRate", Name = "Fire Rate", Unit = "shots a second", Values = { 2, 2.5, 3, 3.5, 4.2, 5 } },
				{ Id = "Speed", Name = "Top Speed", Unit = "speed", Values = { 42, 46, 50, 54, 58, 62 } },
			},
		},
		Boat = {
			Id = "Boat",
			Name = "Rowboat",
			PriceFactor = 0.8,
			Upgrades = {
				{ Id = "Power", Name = "Gun Power", Unit = "damage", Values = { 60, 100, 160, 240, 350, 500 } },
				{ Id = "FireRate", Name = "Fire Rate", Unit = "shots a second", Values = { 2, 2.5, 3, 3.5, 4.2, 5 } },
				{ Id = "Speed", Name = "Top Speed", Unit = "speed", Values = { 18, 21, 24, 27, 30, 34 } },
			},
		},
		Balloon = {
			Id = "Balloon",
			Name = "Balloon",
			PriceFactor = 2,
			Upgrades = {
				{ Id = "Weapon", Name = "Weapon", Unit = "damage", Values = balloonDamage, Names = balloonNames },
			},
		},
	} :: { [string]: Vehicle },
}

function VehicleData.GetUpgrade(vehicleId: string, upgradeId: string): Upgrade?
	local vehicle = VehicleData.Vehicles[vehicleId]
	if vehicle then
		for _, upgrade in vehicle.Upgrades do
			if upgrade.Id == upgradeId then
				return upgrade
			end
		end
	end
	return nil
end

function VehicleData.GetLevel(levels: Levels?, vehicleId: string, upgradeId: string): number
	local vehicle = levels and levels[vehicleId]
	return vehicle and vehicle[upgradeId] or 0
end

-- What the player's level gives them, or the free value if levels is nil
function VehicleData.GetValue(levels: Levels?, vehicleId: VehicleId, upgradeId: UpgradeId): number
	local upgrade = VehicleData.GetUpgrade(vehicleId, upgradeId) :: Upgrade
	return upgrade.Values[VehicleData.GetLevel(levels, vehicleId, upgradeId) + 1]
end

-- The price of reaching a level from the one below
function VehicleData.GetPrice(vehicleId: string, level: number): number
	return VehicleData.LevelPrices[level] * VehicleData.Vehicles[vehicleId].PriceFactor
end

-- The id BuyItem takes, with category "VehicleUpgrade". It names the level, so a double press can't buy two.
function VehicleData.ItemId(vehicleId: string, upgradeId: string, level: number): string
	return string.format("%s.%s.%d", vehicleId, upgradeId, level)
end

return VehicleData
