--!strict
-- Castle Greywall on the eastern plateau: curtain walls, towers, gatehouse, keep, great hall, chapel and courtyard.
local PartBuilder = require(script.Parent.PartBuilder)

local Castle = {}

local ZONE = "Castle"
local FLOOR = 35.2 -- top of the bailey paving
local WEST, EAST = 447, 543 -- curtain wall centre lines
local NORTH, SOUTH = -127, -43
local WALL_HEIGHT = 20
local WALL_THICKNESS = 4
local TOWER_APOTHEM = 6
local GATE_Z = -85
local GATE_HALF = 8
local KEEP_X, KEEP_Z = 520, -85

local STONE = Color3.fromRGB(148, 142, 132)
local STONE_DARK = Color3.fromRGB(108, 104, 100)
local STONE_WARM = Color3.fromRGB(166, 150, 128)
local SLATE_BLUE = Color3.fromRGB(62, 78, 112)
local ROOF_RED = Color3.fromRGB(128, 58, 48)
local OAK = Color3.fromRGB(88, 58, 36)
local CRIMSON = Color3.fromRGB(160, 30, 38)
local GOLD = Color3.fromRGB(214, 170, 60)
local PAVING = Color3.fromRGB(122, 116, 106)

local QUARTER = CFrame.Angles(0, math.pi / 2, 0)
local TURNED = CFrame.Angles(0, math.pi, 0)

type Openings = { { MinX: number, MaxX: number, MinY: number, MaxY: number } }

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function structure(parent: Instance, id: string, name: string): PartBuilder.Structure
	return PartBuilder.Structure(parent, id, name, ZONE, FLOOR, 60)
end

-- A banner hanging on a wall; cf is its centre, facing local Z
local function banner(s: PartBuilder.Structure, cf: CFrame)
	PartBuilder.Piece(s, "Banner", Vector3.new(3, 7, 0.25), cf, CRIMSON, Enum.Material.Fabric, "Timber")
	PartBuilder.Piece(
		s,
		"BannerDevice",
		Vector3.new(1.6, 1.6, 0.35),
		cf * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 4),
		GOLD,
		Enum.Material.Fabric,
		"Timber"
	)
end

local function curtainWall(parent: Instance, id: string, name: string, centre: CFrame, length: number)
	local s = structure(parent, id, name)
	local slits: Openings = {}
	local count = math.max(1, math.floor(length / 18))
	for i = 1, count do
		table.insert(slits, PartBuilder.Opening(-length / 2 + (i - 0.5) * length / count, 0.9, 8, 5))
	end
	PartBuilder.Wall(
		s,
		centre,
		length,
		WALL_HEIGHT,
		WALL_THICKNESS,
		STONE,
		Enum.Material.Cobblestone,
		"CastleStone",
		5,
		slits
	)
	-- Projecting wall-walk course, then battlements on the outer edge
	local pieces = math.ceil(length / 7)
	for i = 1, pieces do
		PartBuilder.Piece(
			s,
			"WallWalk",
			Vector3.new(length / pieces, 1, WALL_THICKNESS + 1),
			centre * CFrame.new(-length / 2 + (i - 0.5) * length / pieces, WALL_HEIGHT + 0.5, 0.3),
			STONE_DARK,
			Enum.Material.Slate,
			"CastleStone"
		)
	end
	PartBuilder.Merlons(
		s,
		centre * CFrame.new(0, WALL_HEIGHT + 1, WALL_THICKNESS / 2),
		length,
		1.4,
		STONE,
		Enum.Material.Cobblestone,
		"CastleStone"
	)
	-- Buttresses on the outer face
	for i = 1, count - 1 do
		for level, depth in { 2.2, 1.4 } do
			PartBuilder.Piece(
				s,
				"Buttress",
				Vector3.new(3, 7, depth),
				centre * CFrame.new(-length / 2 + i * length / count, (level - 0.5) * 7, WALL_THICKNESS / 2 + depth / 2),
				STONE_DARK,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
	end
end

local function buildWallsAndTowers(parent: Instance)
	local midX, midZ = (WEST + EAST) / 2, (NORTH + SOUTH) / 2
	local alongX = EAST - WEST - TOWER_APOTHEM * 2
	local alongZ = SOUTH - NORTH - TOWER_APOTHEM * 2
	curtainWall(parent, "castle_wall_north", "North Wall", at(midX, FLOOR, NORTH) * TURNED, alongX)
	curtainWall(parent, "castle_wall_south", "South Wall", at(midX, FLOOR, SOUTH), alongX)
	curtainWall(parent, "castle_wall_east", "East Wall", at(EAST, FLOOR, midZ) * QUARTER, alongZ)
	-- West side, either side of the gatehouse
	local gateEdge = GATE_HALF + 8
	local segments = {
		{ Id = "castle_wall_west_north", From = NORTH + TOWER_APOTHEM, To = GATE_Z - gateEdge },
		{ Id = "castle_wall_west_south", From = GATE_Z + gateEdge, To = SOUTH - TOWER_APOTHEM },
	}
	for _, segment in segments do
		local centre = at(WEST, FLOOR, (segment.From + segment.To) / 2) * QUARTER:Inverse()
		curtainWall(parent, segment.Id, "West Wall", centre, segment.To - segment.From)
	end

	for i, corner in { { WEST, NORTH }, { EAST, NORTH }, { EAST, SOUTH }, { WEST, SOUTH } } do
		PartBuilder.Tower(
			structure(parent, "castle_tower_" .. i, "Castle Tower"),
			at(corner[1], FLOOR, corner[2]),
			TOWER_APOTHEM,
			28,
			STONE,
			STONE_DARK,
			"CastleStone",
			SLATE_BLUE
		)
	end
end

local function buildGatehouse(parent: Instance)
	local s = structure(parent, "castle_gatehouse", "Gatehouse")
	local x0, x1 = 445, 455
	local midX, height = (x0 + x1) / 2, 28

	for _, side in { -1, 1 } do
		local z = GATE_Z + side * (GATE_HALF + 4)
		local function wall(cf: CFrame, length: number, slit: boolean)
			local openings: Openings = {}
			if slit then
				table.insert(openings, PartBuilder.Opening(0, 0.9, 12, 5))
			end
			PartBuilder.Wall(s, cf, length, height, 1.5, STONE, Enum.Material.Cobblestone, "CastleStone", 6, openings)
		end
		wall(at(x0 + 0.75, FLOOR, z) * QUARTER, 8, true)
		wall(at(x1 - 0.75, FLOOR, z) * QUARTER, 8, false)
		wall(at(midX, FLOOR, z - 3.25), 7, false)
		wall(at(midX, FLOOR, z + 3.25), 7, false)
		PartBuilder.Piece(
			s,
			"TowerCap",
			Vector3.new(11, 1.4, 9),
			at(midX, FLOOR + height + 0.7, z),
			STONE_DARK,
			Enum.Material.Slate,
			"CastleStone"
		)
		for _, edge in { x0 + 0.2, x1 - 0.2 } do
			PartBuilder.Merlons(
				s,
				at(edge, FLOOR + height + 1.4, z) * QUARTER,
				9,
				1.4,
				STONE,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
		banner(s, at(x0 - 0.1, FLOOR + 20, z) * QUARTER)
		-- Stepped corbels rounding off the archway
		for step, size in { 1.2, 2.6 } do
			PartBuilder.Piece(
				s,
				"Corbel",
				Vector3.new(10, 1.5, size),
				at(midX, FLOOR + 14 - 1.5 * (2 - step) - 0.75, GATE_Z + side * (GATE_HALF - size / 2)),
				STONE_DARK,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
		PartBuilder.LanternPost(s, at(x0 - 1.5, FLOOR, GATE_Z + side * (GATE_HALF + 1.5)), 8)
	end

	-- Bridge over the passage: 14 studs clear, 11 under the corbels
	PartBuilder.Panel(
		s,
		at(midX, FLOOR + 17, GATE_Z),
		Vector3.new(10, 6, GATE_HALF * 2),
		STONE_WARM,
		Enum.Material.Cobblestone,
		"CastleStone",
		5.5
	)
	PartBuilder.Merlons(
		s,
		at(x0 + 0.7, FLOOR + 20, GATE_Z) * QUARTER,
		GATE_HALF * 2,
		1.4,
		STONE,
		Enum.Material.Cobblestone,
		"CastleStone"
	)
	-- Raised portcullis
	for offset = -6, 6, 2 do
		PartBuilder.Piece(
			s,
			"Portcullis",
			Vector3.new(0.4, 3, 0.4),
			at(x0 + 2, FLOOR + 12.5, GATE_Z + offset),
			Color3.fromRGB(52, 52, 58),
			Enum.Material.Metal,
			"Timber"
		)
	end
end

local function buildKeep(parent: Instance)
	local s = PartBuilder.Structure(parent, "castle_keep", "Keep", ZONE, FLOOR, 90)
	local model = s.Model
	local width, depth, thickness = 40, 32, 3
	local height = 42.6

	local function keepWall(origin: CFrame, length: number, door: boolean)
		local openings: Openings = {}
		if door then
			table.insert(openings, PartBuilder.Opening(0, 7, 0, 11))
		end
		for _, y in { 19, 33 } do
			for _, x in { -length / 4, length / 4 } do
				table.insert(openings, PartBuilder.Opening(x, 2.4, y, 4.5))
			end
		end
		PartBuilder.Wall(
			s,
			origin,
			length,
			height,
			thickness,
			STONE_WARM,
			Enum.Material.Cobblestone,
			"CastleStone",
			6.1,
			openings
		)
		for _, opening in openings do
			if opening.MinY > 0 then
				PartBuilder.Window(s, origin, opening, thickness, STONE_DARK)
			end
		end
		PartBuilder.Merlons(
			s,
			origin * CFrame.new(0, height, 0.7),
			length,
			1.6,
			STONE_WARM,
			Enum.Material.Cobblestone,
			"CastleStone"
		)
	end

	local inset = thickness / 2
	local short = depth - thickness * 2
	keepWall(at(KEEP_X - width / 2 + inset, FLOOR, KEEP_Z) * QUARTER:Inverse(), short, true)
	keepWall(at(KEEP_X + width / 2 - inset, FLOOR, KEEP_Z) * QUARTER, short, false)
	keepWall(at(KEEP_X, FLOOR, KEEP_Z - depth / 2 + inset) * TURNED, width, false)
	keepWall(at(KEEP_X, FLOOR, KEEP_Z + depth / 2 - inset), width, false)

	-- Corner turrets
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local x, z = KEEP_X + dx * (width / 2 - 2), KEEP_Z + dz * (depth / 2 - 2)
			local top = FLOOR + height
			PartBuilder.Piece(
				s,
				"Turret",
				Vector3.new(4.4, 7, 4.4),
				at(x, top + 3.5, z),
				STONE,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
			for i, diameter in { 5.6, 3.8, 2 } do
				PartBuilder.Drum(
					s,
					"TurretRoof",
					diameter,
					1.8,
					at(x, top + 7 + (i - 0.5) * 1.8, z),
					SLATE_BLUE,
					Enum.Material.Slate,
					"Roof"
				)
			end
		end
	end

	-- Piers framing the door
	for _, side in { -1, 1 } do
		PartBuilder.Piece(
			s,
			"DoorPier",
			Vector3.new(2, 8, 2.4),
			at(KEEP_X - width / 2 - 1, FLOOR + 4, KEEP_Z + side * 5),
			STONE_DARK,
			Enum.Material.Cobblestone,
			"CastleStone"
		)
		banner(s, at(KEEP_X - width / 2 - 0.1, FLOOR + 16, KEEP_Z + side * 8) * QUARTER)
	end

	-- Floors, stairs and roof deck are walkable, so they are never destructible.
	-- Coordinates below are relative to the keep centre; the interior is x -17..17, z -13..13.
	local ground = FLOOR + 0.6
	local rise = 14
	local boards = Color3.fromRGB(118, 82, 50)
	local function slab(top: number, x0: number, x1: number, z0: number, z1: number)
		PartBuilder.Solid(
			model,
			"KeepFloor",
			Vector3.new(x1 - x0, 1, z1 - z0),
			at(KEEP_X + (x0 + x1) / 2, top - 0.5, KEEP_Z + (z0 + z1) / 2),
			boards,
			Enum.Material.WoodPlanks
		)
	end
	slab(ground, -17, 17, -13, 13)

	-- Three flights, alternating between the north and south walls, each with a stairwell above it
	for flight = 1, 3 do
		local north = flight ~= 2
		local direction = if north then 1 else -1
		local base = ground + (flight - 1) * rise
		local z = if north then -10.5 else 10.5
		for step = 1, rise do
			PartBuilder.Solid(
				model,
				"Stair",
				Vector3.new(1.5, step, 5),
				at(KEEP_X + direction * (-12 + (step - 0.5) * 1.5), base + step / 2, KEEP_Z + z),
				STONE_DARK,
				Enum.Material.Slate
			)
		end
		local top = base + rise
		if north then
			slab(top, -17, 17, -8, 13)
			slab(top, -17, -13, -13, -8)
			slab(top, 9, 17, -13, -8)
		else
			slab(top, -17, 17, -13, 8)
			slab(top, -17, -9, 8, 13)
			slab(top, 13, 17, 8, 13)
		end
	end

	-- Furnishings rest on solid floors, so they only break when hit
	local function loose(name: string, size: Vector3, x: number, y: number, z: number, color: Color3)
		local cf = at(KEEP_X + x, y + size.Y / 2, KEEP_Z + z)
		PartBuilder.Loose(s, name, size, cf, color, Enum.Material.WoodPlanks, "Timber")
	end
	for _, z in { 7, 10 } do
		loose("Barrel", Vector3.new(2.2, 3, 2.2), 15, ground, z, OAK)
	end
	loose("Table", Vector3.new(10, 2.5, 4), 4, ground, 2, OAK)
	loose("Bed", Vector3.new(7, 1.6, 4), 12, ground + rise, 3, CRIMSON)
	loose("Chest", Vector3.new(3, 2, 2), -13, ground + rise, 3, OAK)
	loose("MapTable", Vector3.new(8, 2.5, 6), 0, ground + rise * 2, -1, OAK)
	loose("Chest", Vector3.new(3, 2, 2), 13, ground + rise * 2, -3, GOLD)

	local deck = ground + rise * 3
	PartBuilder.Solid(
		model,
		"FlagPole",
		Vector3.new(0.6, 16, 0.6),
		at(KEEP_X + 6, deck + 8, KEEP_Z),
		OAK,
		Enum.Material.Wood
	)
	PartBuilder.Loose(
		s,
		"Flag",
		Vector3.new(8, 4.5, 0.3),
		at(KEEP_X + 10.3, deck + 13.5, KEEP_Z),
		CRIMSON,
		Enum.Material.Fabric,
		"Timber"
	)
end

-- Four walls with windows in a chapel or hall. The centre is at floor level.
local function hallWalls(
	s: PartBuilder.Structure,
	centre: CFrame,
	width: number,
	depth: number,
	height: number,
	color: Color3,
	material: Enum.Material,
	north: Openings,
	south: Openings,
	west: Openings,
	east: Openings
)
	local function wall(origin: CFrame, length: number, openings: Openings)
		PartBuilder.Wall(s, origin, length, height, 1.5, color, material, "Stone", 5, openings)
		for _, opening in openings do
			if opening.MinY > 0 then
				PartBuilder.Window(s, origin, opening, 1.5, OAK)
			end
		end
	end
	wall(centre * CFrame.new(0, 0, -depth / 2 + 0.75) * TURNED, width, north)
	wall(centre * CFrame.new(0, 0, depth / 2 - 0.75), width, south)
	wall(centre * CFrame.new(-width / 2 + 0.75, 0, 0) * QUARTER, depth - 3, west)
	wall(centre * CFrame.new(width / 2 - 0.75, 0, 0) * QUARTER, depth - 3, east)
end

local function buildGreatHall(parent: Instance)
	local s = structure(parent, "castle_hall", "Great Hall")
	local x, z, width, depth, height = 478, -55.5, 36, 18, 13
	local function window(offset: number)
		return PartBuilder.Opening(offset, 2.6, 4, 6)
	end
	-- The door faces the courtyard to the north
	hallWalls(
		s,
		at(x, FLOOR, z),
		width,
		depth,
		height,
		STONE_WARM,
		Enum.Material.Brick,
		{ PartBuilder.Opening(0, 6, 0, 9), window(-11), window(11) },
		{},
		{ window(0) },
		{}
	)
	PartBuilder.GableRoof(
		s,
		at(x, FLOOR + height, z),
		width,
		depth,
		8,
		0.8,
		ROOF_RED,
		Enum.Material.Slate,
		STONE_WARM,
		Enum.Material.Brick,
		"Stone",
		6
	)

	PartBuilder.Solid(
		s.Model,
		"HallFloor",
		Vector3.new(width - 3, 0.3, depth - 3),
		at(x, FLOOR + 0.15, z),
		Color3.fromRGB(105, 72, 45),
		Enum.Material.WoodPlanks
	)
	PartBuilder.Solid(
		s.Model,
		"Carpet",
		Vector3.new(24, 0.1, 4),
		at(x + 1, FLOOR + 0.35, z),
		CRIMSON,
		Enum.Material.Fabric
	)
	local function loose(name: string, size: Vector3, px: number, py: number, pz: number, color: Color3)
		PartBuilder.Loose(s, name, size, at(px, py, pz), color, Enum.Material.WoodPlanks, "Timber")
	end
	-- Throne at the east end, facing the length of the hall
	local throneX = x + width / 2 - 4
	PartBuilder.Solid(
		s.Model,
		"Dais",
		Vector3.new(5, 0.8, 8),
		at(throneX, FLOOR + 0.7, z),
		STONE_DARK,
		Enum.Material.Marble
	)
	loose("ThroneSeat", Vector3.new(2.6, 1.6, 2.6), throneX, FLOOR + 1.9, z, GOLD)
	loose("ThroneBack", Vector3.new(0.6, 4.5, 2.6), throneX + 1.6, FLOOR + 3.35, z, GOLD)
	for _, side in { -1, 1 } do
		loose("LongTable", Vector3.new(16, 0.6, 2.6), x - 3, FLOOR + 2.6, z + side * 4.6, OAK)
		loose("TableLeg", Vector3.new(1, 2, 2), x - 10, FLOOR + 1.3, z + side * 4.6, OAK)
		loose("TableLeg", Vector3.new(1, 2, 2), x + 4, FLOOR + 1.3, z + side * 4.6, OAK)
		loose("Bench", Vector3.new(16, 1.4, 1), x - 3, FLOOR + 1, z + side * 2.8, OAK)
	end
	for _, offset in { -10, 0, 10 } do
		banner(s, at(x + offset, FLOOR + 8, z + depth / 2 - 1.6))
	end
	banner(s, at(x + width / 2 - 1.6, FLOOR + 8, z) * QUARTER)
end

local function buildChapel(parent: Instance)
	local s = structure(parent, "castle_chapel", "Castle Chapel")
	local x, z, width, depth, height = 475, -115, 28, 15, 12
	local function lancet(offset: number)
		return PartBuilder.Opening(offset, 2, 3.5, 6.5)
	end
	-- The door faces the courtyard to the south. The north wall is turned, so its offsets mirror.
	hallWalls(
		s,
		at(x, FLOOR, z),
		width,
		depth,
		height,
		STONE,
		Enum.Material.Cobblestone,
		{ lancet(-7), lancet(7) },
		{ PartBuilder.Opening(-7, 5, 0, 8), lancet(2), lancet(9) },
		{},
		{ lancet(0) }
	)
	PartBuilder.GableRoof(
		s,
		at(x, FLOOR + height, z),
		width,
		depth,
		8,
		0.8,
		SLATE_BLUE,
		Enum.Material.Slate,
		STONE,
		Enum.Material.Cobblestone,
		"Stone",
		6
	)
	-- Cross on the ridge
	local ridge = FLOOR + height + 8.9
	PartBuilder.Post(s, at(x - width / 2 + 1, ridge, z), 4, 0.6, GOLD, Enum.Material.Metal)
	PartBuilder.Beam(s, at(x - width / 2 + 1, ridge + 2.8, z) * QUARTER, 2.4, 0.6, 0.6, GOLD, Enum.Material.Metal)

	PartBuilder.Solid(
		s.Model,
		"ChapelFloor",
		Vector3.new(width - 3, 0.3, depth - 3),
		at(x, FLOOR + 0.15, z),
		Color3.fromRGB(150, 140, 125),
		Enum.Material.Marble
	)
	local function loose(name: string, size: Vector3, px: number, pz: number, color: Color3)
		local cf = at(px, FLOOR + 0.3 + size.Y / 2, pz)
		PartBuilder.Loose(s, name, size, cf, color, Enum.Material.WoodPlanks, "Timber")
	end
	loose("Altar", Vector3.new(2.5, 3, 6), x + 11, z, Color3.fromRGB(225, 220, 205))
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			loose("Pew", Vector3.new(1.2, 1.6, 4.5), x - 4 + i * 3.5, z + side * 3.3, OAK)
		end
	end
end

-- Small separate structures, so a player in the courtyard doesn't stop all of it regenerating
local function buildCourtyard(parent: Instance)
	local well = structure(parent, "castle_well", "Castle Well")
	local wellX, wellZ = 478, -95
	for i = 0, 7 do
		PartBuilder.Piece(
			well,
			"WellStone",
			Vector3.new(2.6, 2.6, 1),
			at(wellX, FLOOR, wellZ) * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 1.3, 2.9),
			STONE,
			Enum.Material.Cobblestone,
			"Stone"
		)
	end
	PartBuilder.Deco(
		well.Model,
		Vector3.new(4.6, 0.2, 4.6),
		at(wellX, FLOOR + 1.4, wellZ),
		Color3.fromRGB(50, 110, 160),
		Enum.Material.Glass
	)
	for _, side in { -1, 1 } do
		PartBuilder.Post(well, at(wellX + side * 3, FLOOR, wellZ), 7, 0.6, OAK)
	end
	PartBuilder.GableRoof(
		well,
		at(wellX, FLOOR + 7, wellZ),
		7,
		5,
		2.5,
		0.6,
		ROOF_RED,
		Enum.Material.Slate,
		OAK,
		Enum.Material.WoodPlanks,
		"Timber",
		6
	)

	-- Stables along the north wall
	local stables = structure(parent, "castle_stables", "Stables")
	local x, z = 509, -116
	PartBuilder.Wall(stables, at(x, FLOOR, z - 6.5), 30, 9, 1, OAK, Enum.Material.WoodPlanks, "Timber", 5)
	for _, dx in { -14.5, -5, 5, 14.5 } do
		PartBuilder.Post(stables, at(x + dx, FLOOR, z + 6), 8, 0.9, OAK)
		PartBuilder.Post(stables, at(x + dx, FLOOR, z - 5.6), 9, 0.9, OAK)
	end
	PartBuilder.Panel(
		stables,
		at(x, FLOOR + 9, z - 0.2) * CFrame.Angles(math.rad(5), 0, 0),
		Vector3.new(32, 0.7, 15),
		Color3.fromRGB(176, 142, 72),
		Enum.Material.Grass,
		"Roof",
		6
	)
	for i, dx in { -11, -8, 1, 11 } do
		PartBuilder.Piece(
			stables,
			"HayBale",
			Vector3.new(2.8, 2, 2),
			at(x + dx, FLOOR + 1, z - 4 + (i % 2)),
			Color3.fromRGB(212, 176, 80),
			Enum.Material.Grass,
			"Glass"
		)
	end

	-- Supplies, training dummies and braziers
	local supplies = structure(parent, "castle_supplies", "Supplies")
	for _, spot in { Vector2.new(457, -103), Vector2.new(460, -101) } do
		PartBuilder.Barrel(supplies, at(spot.X, FLOOR, spot.Y))
	end
	local cargo = structure(parent, "castle_cargo", "Cargo")
	for _, spot in { Vector2.new(458, -68), Vector2.new(458, -64.5) } do
		PartBuilder.Crate(cargo, at(spot.X, FLOOR, spot.Y), 3)
	end
	local dummies = structure(parent, "castle_dummies", "Training Dummies")
	for _, dz in { -114, -108 } do
		PartBuilder.Post(dummies, at(455, FLOOR, dz), 5, 0.6, OAK)
		PartBuilder.Piece(
			dummies,
			"DummyBody",
			Vector3.new(1.6, 2.4, 1.6),
			at(455, FLOOR + 6.2, dz),
			Color3.fromRGB(205, 170, 95),
			Enum.Material.Fabric,
			"Glass"
		)
		PartBuilder.Beam(dummies, at(455, FLOOR + 6.4, dz), 4, 0.4, 0.4, OAK)
	end
	for i, spot in { Vector2.new(458, -96), Vector2.new(458, -74), Vector2.new(496, -97), Vector2.new(496, -73) } do
		local lamp = structure(parent, "castle_lantern_" .. i, "Lantern")
		PartBuilder.LanternPost(lamp, at(spot.X, FLOOR, spot.Y), 7)
	end
end

function Castle.Build(parent: Instance)
	PartBuilder.Solid(
		parent,
		"BaileyPaving",
		Vector3.new(EAST - 440, 1.2, SOUTH - NORTH),
		at((440 + EAST) / 2, FLOOR - 0.6, (NORTH + SOUTH) / 2),
		PAVING,
		Enum.Material.Cobblestone
	)
	-- Flagstone floors and paths, just proud of the paving: { x0, x1, z0, z1, top above FLOOR }
	local slabs = {
		{ 445, 455, GATE_Z - GATE_HALF, GATE_Z + GATE_HALF, 0.1 }, -- gate passage
		{ 455, 500, -88, -82, 0.1 }, -- gate to keep
		{ 500, 503, -88.5, -81.5, 0.35 }, -- keep threshold
		{ 475, 481, -82, -64.5, 0.1 }, -- great hall
		{ 465, 471, -107.5, -88, 0.1 }, -- chapel
		{ 489, 495, -109, -88, 0.1 }, -- stables
	}
	for _, slab in slabs do
		PartBuilder.Solid(
			parent,
			"Flagstones",
			Vector3.new(slab[2] - slab[1], 0.5, slab[4] - slab[3]),
			at((slab[1] + slab[2]) / 2, FLOOR + slab[5] - 0.25, (slab[3] + slab[4]) / 2),
			STONE_DARK,
			Enum.Material.Slate
		)
	end
	PartBuilder.Solid(
		parent,
		"StableFloor",
		Vector3.new(30, 0.5, 13.5),
		at(509, FLOOR - 0.1, -115.75),
		OAK,
		Enum.Material.WoodPlanks
	)
	buildWallsAndTowers(parent)
	buildGatehouse(parent)
	buildKeep(parent)
	buildGreatHall(parent)
	buildChapel(parent)
	buildCourtyard(parent)
end

return Castle
