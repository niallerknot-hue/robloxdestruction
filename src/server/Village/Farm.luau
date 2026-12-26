--!strict
-- The red gambrel barn, its hay bales and the windmill
local Builder = require(script.Parent.Builder)

local Farm = {}

local BARN_HEIGHT = 16
local BRICK_SIZE = 5.36 -- five whole bricks across the barn front
local RED = Color3.fromRGB(165, 35, 30)
local WHITE = Color3.fromRGB(240, 240, 245)
local HAY = Color3.fromRGB(220, 185, 80)
local SLATE = Color3.fromRGB(50, 50, 55)
local WOOD = Color3.fromRGB(95, 60, 35)

local function barn(parent: Instance, origin: CFrame)
	local w, l = 28, 36
	local site = Builder.NewSite(parent, origin, "farm_barn", "Farm Barn", 40, 0)
	Builder.RegisterOrientedFootprint(origin, (w + 2) / 2, (l + 2) / 2)

	local boards = { color = RED, material = Enum.Material.WoodPlanks, brickType = "Timber" }
	local turned = CFrame.Angles(0, math.rad(90), 0)
	local doorway = { MinX = -8.04, MaxX = 8.04, MinY = 0, MaxY = 10.72 }
	Builder.Wall(site, CFrame.new(0, 0, l / 2), w - 1.2, BARN_HEIGHT, 1, boards, BRICK_SIZE, { doorway })
	Builder.Wall(site, CFrame.new(0, 0, -l / 2), w - 1.2, BARN_HEIGHT, 1, boards, BRICK_SIZE)
	for _, side in { -1, 1 } do
		Builder.Wall(site, CFrame.new(side * w / 2, 0, 0) * turned, l - 1.2, BARN_HEIGHT, 1, boards, BRICK_SIZE)
	end
	Builder.CornerPosts(site, w / 2, l / 2, 0, BARN_HEIGHT, BRICK_SIZE, WHITE)

	-- Double doors, each in two pieces, with a diagonal brace
	for _, side in { -1, 1 } do
		for level = 0, 1 do
			Builder.Part(
				site,
				"BarnDoor",
				Vector3.new(8, 5.36, 0.6),
				CFrame.new(side * 4.02, 2.68 + level * 5.36, l / 2),
				Color3.fromRGB(120, 30, 25),
				Enum.Material.WoodPlanks,
				{ health = 60, reward = 20, structural = true }
			)
		end
		Builder.Part(
			site,
			"BarnDoorBrace",
			Vector3.new(0.7, 8, 0.2),
			CFrame.new(side * 4.02, 5.36, l / 2 + 0.4) * CFrame.Angles(0, 0, side * math.rad(34)),
			WHITE,
			Enum.Material.WoodPlanks,
			{ health = 40, reward = 6, structural = true }
		)
	end

	-- Gambrel roof: a steep lower pitch and a shallow upper one
	local wallTop, halfSpan = BARN_HEIGHT, w / 2
	local kneeX = 8.5
	local lower, upper = math.rad(55), math.rad(22)
	local kneeRise = (halfSpan - kneeX) * math.tan(lower)
	local rise = kneeRise + kneeX * math.tan(upper)
	for _, side in { -1, 1 } do
		local z = side * l / 2
		Builder.Gable(site, CFrame.identity, z, halfSpan, wallTop, rise, 1, boards, kneeX, kneeRise)
		Builder.Part(
			site,
			"LoftHatch",
			Vector3.new(5, 5, 0.3),
			CFrame.new(0, wallTop + 3.2, z + side * 0.65),
			WHITE,
			Enum.Material.WoodPlanks,
			{ health = 50, reward = 10, structural = true }
		)
	end
	local overhang = 0.8
	local eave = {
		fromX = halfSpan + overhang,
		fromY = wallTop - overhang * math.tan(lower),
		toX = kneeX,
		toY = wallTop + kneeRise,
	}
	local crown = { fromX = kneeX, fromY = wallTop + kneeRise, toX = 0, toY = wallTop + rise }
	local slate = { color = SLATE, material = Enum.Material.Slate, brickType = "Roof" }
	Builder.Roof(site, CFrame.identity, { eave, crown }, l + 3, slate, WHITE, 5.7)

	local function bale(at: Vector3)
		local options = { health = 35, reward = 10 }
		Builder.Part(site, "HayBale", Vector3.new(4, 3, 3), CFrame.new(at), HAY, Enum.Material.Fabric, options)
	end
	local random = Random.new(1485)
	for i = 0, 4 do
		bale(Vector3.new(-random:NextInteger(17, 21), 1.5, -14 + i * 6.5))
	end
	for _, at in { Vector3.new(10, 1.5, -15), Vector3.new(10, 4.5, -15), Vector3.new(5.5, 1.5, -15) } do
		bale(at)
	end
	for i = -1, 1 do
		local divider = CFrame.new(-10, 2, i * 7)
		local options = { health = 45, reward = 10 }
		Builder.Part(site, "StallDivider", Vector3.new(7, 4, 0.5), divider, WOOD, Enum.Material.WoodPlanks, options)
	end
end

local function windmill(parent: Instance, origin: CFrame)
	local site = Builder.NewSite(parent, origin, "farm_windmill", "Village Windmill", 45, 0)
	Builder.RegisterOrientedFootprint(origin, 9, 9)

	local function piece(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material,
		health: number
	)
		local options = { health = health, reward = health // 4, structural = true }
		Builder.Part(site, name, size, cf, color, material, options)
	end

	for tier = 0, 3 do
		local width = (8 - tier * 1.2) * 2
		piece(
			"WindmillTowerTier" .. tier,
			Vector3.new(width, 7, width),
			CFrame.new(0, tier * 7 + 3.5, 0),
			Color3.fromRGB(160, 155, 145),
			Enum.Material.Cobblestone,
			180
		)
	end
	piece("WindmillCap", Vector3.new(10, 3, 10), CFrame.new(0, 29.5, 0), SLATE, Enum.Material.Slate, 120)
	piece("WindmillDoor", Vector3.new(4, 7, 0.4), CFrame.new(0, 3.5, 8.2), WOOD, Enum.Material.WoodPlanks, 50)

	-- The hub is turned with the sails, so each sail meets one of its faces and no two sails overlap
	local hub = CFrame.new(0, 28, 5.6) * CFrame.Angles(0, 0, math.rad(45))
	piece("WindmillHub", Vector3.new(2.4, 2.4, 1.6), hub, WOOD, Enum.Material.Wood, 80)
	for i = 0, 3 do
		local sail = hub * CFrame.Angles(0, 0, math.rad(i * 90)) * CFrame.new(0, 8.2, 0.4)
		piece(
			"WindmillSail" .. i,
			Vector3.new(2.4, 14, 0.4),
			sail,
			Color3.fromRGB(230, 220, 200),
			Enum.Material.WoodPlanks,
			60
		)
	end
end

function Farm.Build(parent: Instance, centre: CFrame)
	barn(parent, centre)
	windmill(parent, centre * CFrame.new(45, 0, 0))
end

return Farm
