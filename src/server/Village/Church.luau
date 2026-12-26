--!strict
-- The North Green church: nave to the east, square tower to the west. Local +X is east.
local Builder = require(script.Parent.Builder)

local Church = {}

local BASE_Y = 2
local NAVE_HEIGHT = 14
local TOWER_HEIGHT = 28
local THICKNESS = 1.5
local BRICK_SIZE = 6
local ROOF_BRICK_SIZE = 5.3

local STONE = Color3.fromRGB(125, 125, 130)
local TRIM = Color3.fromRGB(160, 160, 165)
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
	prop("ChurchAltar", Vector3.new(3, 3.2, 8), Vector3.new(23, 3.85, 0), TRIM, Enum.Material.Marble)
	prop("AltarCloth", Vector3.new(3.2, 0.3, 8.4), Vector3.new(23, 5.6, 0), STAINED[1], Enum.Material.Fabric)
	for _, z in { -2.5, 2.5 } do
		prop("Candlestick", Vector3.new(0.4, 1.6, 0.4), Vector3.new(23, 6.55, z), GOLD, Enum.Material.Metal)
	end
	prop("Pulpit", Vector3.new(3, 4.5, 3), Vector3.new(16, 4.5, -9), WOOD, Enum.Material.WoodPlanks)
	for _, z in { -7, 7 } do
		for row = 0, 3 do
			local x = -7 + row * 6
			prop("ChurchPewSeat", Vector3.new(2, 1.6, 8), Vector3.new(x, 3.05, z), WOOD, Enum.Material.Wood)
			prop("ChurchPewBack", Vector3.new(0.5, 3.2, 8), Vector3.new(x - 1.25, 3.85, z), WOOD, Enum.Material.Wood)
		end
	end
end

function Church.Build(parent: Instance, origin: CFrame)
	local site = Builder.NewSite(parent, origin, "church", "Village Church", 50, BASE_Y)
	local position = origin.Position
	Builder.RegisterFootprint(position.X - 30.5, position.X + 30.5, position.Z - 16, position.Z + 16)

	local stone = { color = STONE, material = Enum.Material.Cobblestone, brickType = "Stone" }
	local trimmed: Builder.PartOptions = { brickType = "Stone", structural = true }
	local turned = CFrame.Angles(0, math.rad(90), 0)

	local function ground(name: string, size: Vector3, at: Vector3, color: Color3)
		Builder.Ground(site, name, size, CFrame.new(at), color, Enum.Material.Cobblestone)
	end
	ground("NaveFoundation", Vector3.new(45, 2, 31), Vector3.new(7, 1, 0), PAVING)
	ground("TowerFoundation", Vector3.new(13, 2, 15), Vector3.new(-22, 1, 0), PAVING)
	ground("NaveFloor", Vector3.new(41.5, 0.25, 27), Vector3.new(6.75, 2.125, 0), TRIM)
	ground("TowerFloor", Vector3.new(11, 0.25, 11), Vector3.new(-21, 2.125, 0), TRIM)
	-- Walkable steps up to the tower door
	ground("ChurchStep", Vector3.new(1, 1.35, 6), Vector3.new(-29, 0.675, 0), PAVING)
	ground("ChurchStep", Vector3.new(1, 0.7, 6), Vector3.new(-30, 0.35, 0), PAVING)

	-- Nave: north and south walls run the full length, east and west walls fit between them
	local windows = {}
	for _, x in { -12.85, -3.45, 5.95, 15.35 } do
		table.insert(windows, rect(x - 1.4, x + 1.4, 4, 10))
	end
	for _, side in { -1, 1 } do
		local wall = CFrame.new(6.75, BASE_Y, side * 14.25)
		Builder.Wall(site, wall, 44.5, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, windows)
		for i, opening in windows do
			Builder.Window(site, wall, THICKNESS, side, opening, TRIM, STAINED[i])
		end
		for _, x in { -17.55, -8.15, 1.25, 10.65, 20.05 } do
			for segment = 0, 1 do
				Builder.Part(
					site,
					"Buttress",
					Vector3.new(1.6, 5.5, 0.9),
					CFrame.new(6.75 + x, BASE_Y + 2.75 + segment * 5.5, side * 15.45),
					TRIM,
					Enum.Material.Cobblestone,
					trimmed
				)
			end
		end
	end

	local eastWall = CFrame.new(28.25, BASE_Y, 0) * turned
	local eastWindow = rect(-4.1, 4.1, 4, 11)
	Builder.Wall(site, eastWall, 27, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, { eastWindow })
	Builder.Window(site, eastWall, THICKNESS, 1, eastWindow, TRIM, STAINED[2])
	-- The nave's west wall is also the foot of the tower's east side, with the arch between them
	local westWall = CFrame.new(-14.75, BASE_Y, 0) * turned
	Builder.Wall(site, westWall, 27, NAVE_HEIGHT, THICKNESS, stone, BRICK_SIZE, { rect(-4.1, 4.1, 0, 9.4) })

	-- Tower: the west wall spans the full width, north and south fit between it and the nave wall
	local belfry = rect(-1.6, 1.6, 19, 24)
	for _, side in { -1, 1 } do
		local wall = CFrame.new(-21, BASE_Y, side * 6.25)
		Builder.Wall(site, wall, 11, TOWER_HEIGHT, THICKNESS, stone, BRICK_SIZE, { belfry })
	end
	local portal = CFrame.new(-27.25, BASE_Y, 0) * turned
	local door = rect(-2.3, 2.3, 0, 9.4)
	Builder.Wall(site, portal, 14, TOWER_HEIGHT, THICKNESS, stone, BRICK_SIZE, { door, belfry })
	Builder.Wall(
		site,
		CFrame.new(-14.75, BASE_Y + NAVE_HEIGHT, 0) * turned,
		14,
		TOWER_HEIGHT - NAVE_HEIGHT,
		THICKNESS,
		stone,
		BRICK_SIZE,
		{ rect(-1.6, 1.6, 5, 10) },
		false
	)
	Builder.Part(
		site,
		"ChurchOakDoor",
		Vector3.new(0.6, 9.4, 4.6),
		CFrame.new(-27.25, BASE_Y + 4.7, 0),
		WOOD,
		Enum.Material.WoodPlanks,
		{ health = 90, reward = 20, structural = true }
	)

	-- Tower roof, spire and pinnacles
	local towerTop = BASE_Y + TOWER_HEIGHT
	Builder.Panel(
		site,
		CFrame.new(-21, towerTop + 0.6, 0),
		Vector3.new(15, 1.2, 15),
		{ color = SLATE, material = Enum.Material.Slate, brickType = "Roof" },
		5
	)
	local y = towerTop + 1.2
	for _, tier in { Vector2.new(9, 3), Vector2.new(6, 3.5), Vector2.new(3, 4) } do
		Builder.Part(
			site,
			"Spire",
			Vector3.new(tier.X, tier.Y, tier.X),
			CFrame.new(-21, y + tier.Y / 2, 0),
			SLATE,
			Enum.Material.Slate,
			trimmed
		)
		y += tier.Y
	end
	local cross = CFrame.new(-21, y + 1.5, 0)
	Builder.Part(site, "SpireCross", Vector3.new(0.5, 3, 0.5), cross, GOLD, Enum.Material.Metal, trimmed)
	local arm = CFrame.new(-21, y + 2, 0)
	Builder.Part(site, "SpireCrossArm", Vector3.new(0.4, 0.5, 2), arm, GOLD, Enum.Material.Metal, trimmed)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Builder.Part(
				site,
				"TowerPinnacle",
				Vector3.new(2, 3.5, 2),
				CFrame.new(-21 + sx * 6, towerTop + 2.95, sz * 6),
				TRIM,
				Enum.Material.Cobblestone,
				trimmed
			)
		end
	end

	-- Nave roof: the roof frame's Z axis points east along the ridge
	local frame = CFrame.new(7.3, 0, 0) * turned
	local angle = math.rad(40)
	local halfSpan = 14.25
	local wallTop = BASE_Y + NAVE_HEIGHT
	Builder.Gable(site, frame, 28.25 - 7.3, halfSpan, wallTop, halfSpan * math.tan(angle), THICKNESS, stone)
	-- West gable: only the two corners that show beside the tower
	local towerHalf = 7
	local run = halfSpan - towerHalf
	for _, side in { -1, 1 } do
		local z = -14.75 - 7.3
		Builder.Wedge(site, frame, side, towerHalf, wallTop, z, run, run * math.tan(angle), THICKNESS, stone)
	end
	Builder.Roof(
		site,
		frame,
		{ Builder.Pitch(halfSpan, wallTop, angle, 1.5) },
		45,
		{ color = SLATE, material = Enum.Material.Slate, brickType = "Roof" },
		Color3.fromRGB(48, 48, 53),
		ROOF_BRICK_SIZE
	)

	furnish(site)
end

return Church
