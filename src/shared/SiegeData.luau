--!strict
-- Siege engines, rented for a limited time. Time only runs while the engine is out in the world.
local Types = require(script.Parent.Types)

local SiegeData = {
	-- Rental lengths sold for dollars. PriceFactor multiplies the engine's PricePerMinute * Minutes.
	Segments = {
		{ Id = "short", Label = "2 min", Minutes = 2, PriceFactor = 1 },
		{ Id = "medium", Label = "5 min", Minutes = 5, PriceFactor = 0.9 },
		{ Id = "long", Label = "15 min", Minutes = 15, PriceFactor = 0.75 },
	} :: { Types.SiegeSegment },

	MaxStoredSeconds = 3600, -- renting again adds time, up to this much per engine

	Engines = {
		battering_ram = {
			Id = "battering_ram",
			Name = "Battering Ram",
			Description = "Drive it up to a wall and swing. Cheap, tough and very close range.",
			Damage = 2500,
			Radius = 9,
			Cooldown = 1.2,
			MinRange = 0,
			MaxRange = 0, -- strikes straight ahead of the ram's head
			LaunchSpeed = 0,
			DriveSpeed = 16,
			TurnRate = 1.1,
			PricePerMinute = 1000,
			RobuxMinutes = 15,
			PriceRobux = 49,
			DevProductId = 0,
		},
		ballista = {
			Id = "ballista",
			Name = "Ballista",
			Description = "Fires heavy bolts fast and flat. Good for picking off towers.",
			Damage = 6000,
			Radius = 10,
			Cooldown = 1.6,
			MinRange = 12,
			MaxRange = 180,
			LaunchSpeed = 200,
			DriveSpeed = 13,
			TurnRate = 1,
			PricePerMinute = 6000,
			RobuxMinutes = 15,
			PriceRobux = 79,
			DevProductId = 0,
		},
		catapult = {
			Id = "catapult",
			Name = "Catapult",
			Description = "Lobs boulders over walls with a wide blast.",
			Damage = 14000,
			Radius = 18,
			Cooldown = 3,
			MinRange = 30,
			MaxRange = 200,
			LaunchSpeed = 125,
			DriveSpeed = 11,
			TurnRate = 0.9,
			PricePerMinute = 14000,
			RobuxMinutes = 15,
			PriceRobux = 99,
			DevProductId = 0,
		},
		trebuchet = {
			Id = "trebuchet",
			Name = "Trebuchet",
			Description = "Slow and enormous. One stone can bring down a tower.",
			Damage = 45000,
			Radius = 28,
			Cooldown = 5.5,
			MinRange = 50,
			MaxRange = 280,
			LaunchSpeed = 150,
			DriveSpeed = 8,
			TurnRate = 0.7,
			PricePerMinute = 18000,
			RobuxMinutes = 15,
			PriceRobux = 149,
			DevProductId = 0,
		},
	} :: { [string]: Types.SiegeEngineInfo },
}

function SiegeData.GetSegment(segmentId: string): Types.SiegeSegment?
	for _, segment in SiegeData.Segments do
		if segment.Id == segmentId then
			return segment
		end
	end
	return nil
end

function SiegeData.GetPrice(engine: Types.SiegeEngineInfo, segment: Types.SiegeSegment): number
	return math.floor(engine.PricePerMinute * segment.Minutes * segment.PriceFactor + 0.5)
end

return SiegeData
