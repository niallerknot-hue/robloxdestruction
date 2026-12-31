--!strict
-- The town church: a nave and a tall square tower. Local +X runs from the tower to the altar; the town turns it
-- half round, so the tower and its door stand on the square. It fills 42 x 22.
local Builder = require(script.Parent.Builder)

local Church = {}

local BASE_Y = 2
local NAVE_HEIGHT = 14
local TOWER_HEIGHT = 40 -- with the spire, the tallest thing in town
local THICKNESS = 1.5
local BRICK_SIZE = 6
local ROOF_BRICK_SIZE = 6
local HALF_SPAN = 9.6 -- to the centre lines of the nave's side walls

local STONE = Color3.fromRGB(138, 134, 128)
local TRIM = Color3.fromRGB(172, 168, 158)
local PAVING = Color3.fromRGB(115, 115, 120)
local SLATE = Color3.fromRGB(60, 60, 65)
local WOOD = Color3.fromRGB(85, 52, 30)
local GOLD = Color3.fromRGB(215, 175, 70)
local STAINED = {
	Color3.fromRGB(180, 50, 60),
	Color3.fromRGB(50, 90, 180),
	Color3.fromRGB(210, 165, 50),
	Color3.fromRGB(60, 140, 90),
}

local function rect(minX: number, maxX: number, minY: number, maxY: number): Builder.Rect
	return { MinX = minX, MaxX = maxX, MinY = minY, MaxY = maxY }
end

local function furnish(site: Builder.Site)
	local function prop(name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material)
		Builder.Part(site, name, size, CFrame.new(at), color, material, { health = 45, reward = 10 })
	end
	prop("ChurchAltar", Vector3.new(2.6, 3.2, 6), Vector3.new(17, 3.85, 0), TRIM, Enum.Material.Marble)
	prop("AltarCloth", Vector3.new(2.8, 0.3, 6.4), Vector3.new(17, 5.6, 0), STAINED[1], Enum.Material.Fabric)
	for _, z in { -2, 2 } do
		prop("Candlestick", Vector3.new(0.4, 1.6, 0.4), Vector3.new(17, 6.55, z), GOLD, Enum.Material.Metal)
	end
	prop("Pulpit", Vector3.new(2.6, 4.5, 2.6), Vector3.new(12, 4.5, -6.5), WOOD, Enum.Material.WoodPlanks)
	for _, z in { -5.2, 5.2 } do
		for row = 0, 2 do
			local x = -5 + row * 5.5
			prop("ChurchPewSeat", Vector3.new(2, 1.6, 6), Vector3.new(x, 3.05, z), WOOD, Enum.Material.Wood)
			prop("ChurchPewBack", Vector3.new(0.5, 3.2, 6), Vector3.new(x - 1.25, 3.85, z), WOOD, Enum.Material.Wood)
		end
	end
end

local function nave(site: Builder.Site, stone: Builder.Style)
	local trimmed: Builder.PartOptions = { brickType = "Stone", structural = true }
	local turned = CFrame.Angles(0, math.rad(90), 0)
	local windows = {}
	for _, x in { -8.2, -1.2, 5.8 } do
		table.insert(windows, rect(x - 1.4, x + 1.4, 4, 10))
	end
	for _, side in { -1, 1 } do
		local wall = CFrame.new(5.675, BASE_Y, side * HALF_SPAN)
		Builder.Wall(site, wall, 29.35, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, windows)
		for i, opening in windows do
			Builder.Window(site, wall, THICKNESS, side, opening, TRIM, STAINED[i])
		end
		for _, x in { -6, 1, 8, 15 } do
			for segment = 0, 1 do
				local at = CFrame.new(x, BASE_Y + 2.75 + segment * 5.5, side * (HALF_SPAN + 1))
				local size = Vector3.new(1.6, 5.5, 0.6)
				Builder.Part(site, "Buttress", size, at, TRIM, Enum.Material.Cobblestone, trimmed)
			end
		end
	end

	local inner = 2 * HALF_SPAN - THICKNESS
	local eastWall = CFrame.new(19.6, BASE_Y, 0) * turned
	local eastWindow = rect(-3, 3, 4, 11)
	Builder.Wall(site, eastWall, inner, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, { eastWindow })
	Builder.Window(site, eastWall, THICKNESS, 1, eastWindow, TRIM, STAINED[2])
	-- The nave's west wall is also the foot of the tower's east side, with the arch between them
	local westWall = CFrame.new(-9.75, BASE_Y, 0) * turned
	Builder.Wall(site, westWall, inner, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, { rect(-3, 3, 0, 9.4) })
end

local function tower(site: Builder.Site, stone: Builder.Style)
	local trimmed: Builder.PartOptions = { brickType = "Stone", structural = true }
	local turned = CFrame.Angles(0, math.rad(90), 0)
	-- The west wall spans the full width, north and south fit between it and the nave wall
	local belfry = rect(-1.6, 1.6, 30, 36)
	for _, side in { -1, 1 } do
		local wall = CFrame.new(-15, BASE_Y, side * 5.25)
		Builder.Wall(site, wall, 9, TOWER_HEIGHT, THICKNESS, stone, BRICK_SIZE, { belfry })
	end
	local portal = CFrame.new(-20.25, BASE_Y, 0) * turned
	local door = rect(-2.3, 2.3, 0, 9.4)
	Builder.Wall(site, portal, 12, TOWER_HEIGHT, THICKNESS, stone, BRICK_SIZE, { door, belfry })
	Builder.Wall(
		site,
		CFrame.new(-9.75, BASE_Y + NAVE_HEIGHT, 0) * turned,
		12,
		TOWER_HEIGHT - NAVE_HEIGHT,
		THICKNESS,
		stone,
		BRICK_SIZE,
		{ rect(-1.6, 1.6, 16, 22) },
		false
	)
	Builder.Part(
		site,
		"ChurchOakDoor",
		Vector3.new(0.6, 9.4, 4.6),
		CFrame.new(-20.25, BASE_Y + 4.7, 0),
		WOOD,
		Enum.Material.WoodPlanks,
		{ health = 90, reward = 20, structural = true }
	)

	-- Tower roof, spire and pinnacles
	local top = BASE_Y + TOWER_HEIGHT
	Builder.Panel(
		site,
		CFrame.new(-15, top + 0.6, 0),
		Vector3.new(12, 1.2, 12),
		{ color = SLATE, material = Enum.Material.Slate, brickType = "Roof" },
		6
	)
	local y = top + 1.2
	for _, tier in { Vector2.new(8, 3.5), Vector2.new(5.5, 4), Vector2.new(3, 4.5) } do
		local at = CFrame.new(-15, y + tier.Y / 2, 0)
		local size = Vector3.new(tier.X, tier.Y, tier.X)
		Builder.Part(site, "Spire", size, at, SLATE, Enum.Material.Slate, trimmed)
		y += tier.Y
	end
	local cross = CFrame.new(-15, y + 1.5, 0)
	Builder.Part(site, "SpireCross", Vector3.new(0.5, 3, 0.5), cross, GOLD, Enum.Material.Metal, trimmed)
	local arm = CFrame.new(-15, y + 2, 0)
	Builder.Part(site, "SpireCrossArm", Vector3.new(0.4, 0.5, 2), arm, GOLD, Enum.Material.Metal, trimmed)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local at = CFrame.new(-15 + sx * 5, top + 2.95, sz * 5)
			local size = Vector3.new(1.8, 3.5, 1.8)
			Builder.Part(site, "TowerPinnacle", size, at, TRIM, Enum.Material.Cobblestone, trimmed)
		end
	end
end

function Church.Build(parent: Instance, origin: CFrame)
	local site = Builder.NewSite(parent, origin, "church", "Village Church", 50, BASE_Y)
	local stone = { color = STONE, material = Enum.Material.Cobblestone, brickType = "Stone" }
	local turned = CFrame.Angles(0, math.rad(90), 0)

	local function ground(name: string, size: Vector3, at: Vector3, color: Color3)
		Builder.Ground(site, name, size, CFrame.new(at), color, Enum.Material.Cobblestone)
	end
	ground("NaveFoundation", Vector3.new(30, 2, 22), Vector3.new(6, 1, 0), PAVING)
	ground("TowerFoundation", Vector3.new(12, 2, 12), Vector3.new(-15, 1, 0), PAVING)
	ground("NaveFloor", Vector3.new(27.85, 0.25, 17.7), Vector3.new(4.925, 2.125, 0), TRIM)
	ground("TowerFloor", Vector3.new(9, 0.25, 9), Vector3.new(-15, 2.125, 0), TRIM)
	-- Walkable steps up to the tower door
	ground("ChurchStep", Vector3.new(1, 1.35, 6), Vector3.new(-21.5, 0.675, 0), PAVING)
	ground("ChurchStep", Vector3.new(1, 0.7, 6), Vector3.new(-22.5, 0.35, 0), PAVING)

	nave(site, stone)
	tower(site, stone)

	-- Nave roof: the roof frame's Z axis points east along the ridge
	local frame = CFrame.new(6, 0, 0) * turned
	local angle = math.rad(40)
	local wallTop = BASE_Y + NAVE_HEIGHT
	Builder.Gable(site, frame, 19.6 - 6, HALF_SPAN, wallTop, HALF_SPAN * math.tan(angle), THICKNESS, stone)
	-- West gable: only the two corners that show beside the tower
	local towerHalf = 6
	local run = HALF_SPAN - towerHalf
	for _, side in { -1, 1 } do
		local z = -9.75 - 6
		Builder.Wedge(site, frame, side, towerHalf, wallTop, z, run, run * math.tan(angle), THICKNESS, stone)
	end
	Builder.Roof(
		site,
		frame,
		{ Builder.Pitch(HALF_SPAN, wallTop, angle, 0.7) },
		30,
		{ color = SLATE, material = Enum.Material.Slate, brickType = "Roof" },
		Color3.fromRGB(48, 48, 53),
		ROOF_BRICK_SIZE
	)

	furnish(site)
end

return Church
