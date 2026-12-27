--!strict
-- Castle Greywall on the eastern plateau. The Lower Court is built here: curtain walls, towers, gatehouse, great
-- hall, chapel and courtyard. The great walls, the courts behind it and the keep have modules of their own.
local CastleKit = require(script.Parent.CastleKit)
local CourtDressing = require(script.Parent.CourtDressing)
local GreatCourts = require(script.Parent.GreatCourts)
local GreatKeep = require(script.Parent.GreatKeep)
local GreatWalls = require(script.Parent.GreatWalls)
local PartBuilder = require(script.Parent.PartBuilder)

local Castle = {}

local FLOOR = CastleKit.FLOOR
local WEST, EAST = 447, 543 -- curtain wall centre lines
local NORTH, SOUTH = -127, -43
local WALL_HEIGHT = 20
local WALL_THICKNESS = 4
local TOWER_APOTHEM = 6
local GATE_Z = CastleKit.GATE_Z
local GATE_HALF = 8

local STONE = CastleKit.STONE
local STONE_DARK = CastleKit.STONE_DARK
local STONE_WARM = CastleKit.STONE_WARM
local SLATE_BLUE = CastleKit.SLATE_BLUE
local ROOF_RED = CastleKit.ROOF_RED
local OAK = CastleKit.OAK
local CRIMSON = CastleKit.CRIMSON
local GOLD = CastleKit.GOLD

local QUARTER = CFrame.Angles(0, math.pi / 2, 0)
local TURNED = CFrame.Angles(0, math.pi, 0)

type Openings = CastleKit.Openings

local at = CastleKit.at
local banner = CastleKit.banner
local hallWalls = CastleKit.roomWalls
local structure = CastleKit.structure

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
	-- The walk is never destructible; the battlements stand on its outer edge
	PartBuilder.Solid(
		s.Model,
		"WallWalk",
		Vector3.new(length, 1, 5.8),
		centre * CFrame.new(0, WALL_HEIGHT + 0.5, -0.1),
		STONE_DARK,
		Enum.Material.Slate
	)
	CastleKit.parapet(s, centre * CFrame.new(0, WALL_HEIGHT + 1, WALL_THICKNESS / 2), length, STONE)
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

-- A ledge round the inner corner of an octagonal tower, so the walk carries on past it. z is its two edges.
local function balcony(parent: Instance, z0: number, z1: number)
	CastleKit.block(
		parent,
		"TowerBalcony",
		450,
		458,
		FLOOR + WALL_HEIGHT,
		FLOOR + WALL_HEIGHT + 1,
		z0,
		z1,
		STONE_DARK,
		Enum.Material.Slate
	)
end

-- Five steps from a lower wall walk up into one of the middle wall's towers
local function towerSteps(parent: Instance, z: number)
	local foot = Vector3.new(531, 0, z)
	CastleKit.stair(parent, foot, Vector3.new(1, 0, 0), FLOOR + WALL_HEIGHT + 1, CastleKit.WALK, 4.3, 1, 1)
end

local function buildWallsAndTowers(parent: Instance)
	-- The north and south walls run into the square towers of the great middle wall, which GreatWalls builds
	local west, east = WEST + TOWER_APOTHEM, EAST - 7
	curtainWall(parent, "castle_wall_north", "North Wall", at((west + east) / 2, FLOOR, NORTH) * TURNED, east - west)
	curtainWall(parent, "castle_wall_south", "South Wall", at((west + east) / 2, FLOOR, SOUTH), east - west)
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

	for _, corner in { { Id = 1, Z = NORTH }, { Id = 4, Z = SOUTH } } do
		PartBuilder.Tower(
			structure(parent, "castle_tower_" .. corner.Id, "Castle Tower"),
			at(WEST, FLOOR, corner.Z),
			TOWER_APOTHEM,
			28,
			STONE,
			STONE_DARK,
			"CastleStone",
			SLATE_BLUE
		)
	end
	balcony(parent, NORTH + 3, NORTH + 11)
	balcony(parent, SOUTH - 11, SOUTH - 3)
	towerSteps(parent, NORTH + 0.85)
	towerSteps(parent, SOUTH - 0.85)

	-- Up from the yard to the middle wall walk, either side of the gate
	for _, z in { -106, -64 } do
		CastleKit.stair(parent, Vector3.new(506.25, 0, z), Vector3.new(1, 0, 0), FLOOR, CastleKit.WALK, 4, 1.15, 5)
	end
end

local function buildGatehouse(parent: Instance)
	local s = structure(parent, "castle_gatehouse", "Gatehouse")
	local x0, x1 = 445, 455
	local midX, height = (x0 + x1) / 2, 36

	for _, side in { -1, 1 } do
		local z = GATE_Z + side * (GATE_HALF + 4)
		local function wall(cf: CFrame, length: number, slit: boolean)
			local openings: Openings = {}
			if slit then
				table.insert(openings, PartBuilder.Opening(0, 0.9, 14, 5))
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
		banner(s, at(x0 - 0.1, FLOOR + 27, z) * QUARTER)
		-- Stepped corbels rounding off the archway
		for step, size in { 1.2, 2.6 } do
			PartBuilder.Piece(
				s,
				"Corbel",
				Vector3.new(10, 1.5, size),
				at(midX, FLOOR + 21 - 1.5 * (2 - step) - 0.75, GATE_Z + side * (GATE_HALF - size / 2)),
				STONE_DARK,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
		PartBuilder.LanternPost(s, at(x0 - 1.5, FLOOR, GATE_Z + side * (GATE_HALF + 1.5)), 8)
	end

	-- Bridge over the passage: 21 studs up, so there are 19 clear beneath the portcullis
	PartBuilder.Panel(
		s,
		at(midX, FLOOR + 24, GATE_Z),
		Vector3.new(10, 6, GATE_HALF * 2),
		STONE_WARM,
		Enum.Material.Cobblestone,
		"CastleStone",
		5.5
	)
	PartBuilder.Merlons(
		s,
		at(x0 + 0.7, FLOOR + 27, GATE_Z) * QUARTER,
		GATE_HALF * 2,
		1.4,
		STONE,
		Enum.Material.Cobblestone,
		"CastleStone"
	)
	-- Raised portcullis: an iron lattice in a frame, drawn up under the arch. 19 studs clear beneath its points.
	local iron = Color3.fromRGB(52, 52, 58)
	local function bar(name: string, size: Vector3, y: number, z: number)
		local cf = at(x0 + 2, FLOOR + y, GATE_Z + z)
		PartBuilder.Piece(s, name, size, cf, iron, Enum.Material.Metal, "Timber")
	end
	for offset = -4.5, 4.5, 1.5 do
		bar("Portcullis", Vector3.new(0.4, 1.6, 0.4), 20.2, offset)
		bar("PortcullisPoint", Vector3.new(0.25, 0.4, 0.25), 19.2, offset)
	end
	for _, y in { 19.6, 20.6 } do
		bar("PortcullisCrossBar", Vector3.new(0.55, 0.4, 10), y, 0)
	end
	for _, side in { -1, 1 } do
		bar("PortcullisFrame", Vector3.new(0.8, 1.8, 0.45), 20.1, side * 5.2)
	end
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
		-- The north table is short and stands to the west, leaving the way in from the door open
		local centre, length = x - 3, 16
		if side < 0 then
			centre, length = x - 10, 12
		end
		loose("LongTable", Vector3.new(length, 0.6, 2.6), centre, FLOOR + 2.6, z + side * 4.6, OAK)
		for _, dx in { 1 - length / 2, length / 2 - 1 } do
			loose("TableLeg", Vector3.new(1, 2, 2), centre + dx, FLOOR + 1.3, z + side * 4.6, OAK)
		end
		loose("Bench", Vector3.new(length, 1.4, 1), centre, FLOOR + 1, z + side * 2.8, OAK)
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

	-- The yard where the old keep stood: a cart, a woodpile and stores
	local cart = structure(parent, "castle_cart", "Cart")
	for _, dz in { -1.9, 1.9 } do
		PartBuilder.Piece(
			cart,
			"Wheel",
			Vector3.new(0.5, 3, 3),
			at(522, FLOOR + 1.5, -99 + dz) * QUARTER,
			OAK,
			Enum.Material.Wood,
			"Timber",
			Enum.PartType.Cylinder
		)
	end
	PartBuilder.Piece(
		cart,
		"CartBed",
		Vector3.new(6, 0.6, 3.3),
		at(522, FLOOR + 2, -99),
		OAK,
		Enum.Material.Wood,
		"Timber"
	)
	PartBuilder.Crate(cart, at(521, FLOOR + 2.3, -99), 2)
	local yard = structure(parent, "castle_yard_stores", "Yard Stores")
	for _, logZ in { -74, -72.4, -70.8 } do
		PartBuilder.Piece(
			yard,
			"Log",
			Vector3.new(6, 1.5, 1.5),
			at(524, FLOOR + 0.75, logZ),
			OAK,
			Enum.Material.Wood,
			"Timber"
		)
	end
	PartBuilder.Barrel(yard, at(532, FLOOR, -73))
	PartBuilder.Crate(yard, at(532, FLOOR, -97), 3)
end

function Castle.Build(parent: Instance)
	PartBuilder.Solid(
		parent,
		"BaileyPaving",
		Vector3.new(EAST - 440, 1.2, SOUTH - NORTH),
		at((440 + EAST) / 2, FLOOR - 0.6, (NORTH + SOUTH) / 2),
		CastleKit.PAVING,
		Enum.Material.Cobblestone
	)
	-- Flagstone floors and paths, just proud of the paving: { x0, x1, z0, z1, top above FLOOR }
	local slabs = {
		{ 445, 455, GATE_Z - GATE_HALF, GATE_Z + GATE_HALF, 0.1 }, -- gate passage
		{ 455, 691, -88, -82, 0.1 }, -- the way from the gate through every court to the keep
		{ 691, 694, -90, -80, 0.35 }, -- keep threshold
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
	buildGreatHall(parent)
	buildChapel(parent)
	buildCourtyard(parent)
	GreatWalls.Build(parent)
	GreatCourts.Build(parent)
	GreatKeep.Build(parent)
	CourtDressing.Build(parent)
end

return Castle
