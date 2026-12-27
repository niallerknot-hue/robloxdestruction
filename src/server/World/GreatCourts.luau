--!strict
-- What stands in the courts behind the great walls: paving, the Grand Court's parade ground and workshops,
-- the King's Court's lodgings and braziers, and the Garden Court.
local CastleKit = require(script.Parent.CastleKit)
local PartBuilder = require(script.Parent.PartBuilder)

local GreatCourts = {}

local FLOOR, GROUND = CastleKit.FLOOR, CastleKit.GROUND
local STONE, STONE_DARK, STONE_WARM = CastleKit.STONE, CastleKit.STONE_DARK, CastleKit.STONE_WARM
local SLATE_BLUE, ROOF_RED = CastleKit.SLATE_BLUE, CastleKit.ROOF_RED
local OAK, CRIMSON, GOLD = CastleKit.OAK, CastleKit.CRIMSON, CastleKit.GOLD
local IRON = Color3.fromRGB(52, 52, 58)
local HEDGE = Color3.fromRGB(52, 104, 46)
local WATER = Color3.fromRGB(50, 110, 160)

local at = CastleKit.at
local block = CastleKit.block
local loose = CastleKit.loose
local opening = PartBuilder.Opening

type Room = {
	Id: string,
	Name: string,
	X: number,
	Z: number,
	Width: number,
	Depth: number,
	Height: number,
	Rise: number,
	Color: Color3,
	Material: Enum.Material,
	Roof: Color3,
	Door: number, -- 1: in the south wall, -1: in the north wall
}

-- A gabled stone or brick room with a door, windows and a floor
local function room(parent: Instance, spec: Room): PartBuilder.Structure
	local s = CastleKit.structure(parent, spec.Id, spec.Name)
	local side = spec.Width / 2 - 6
	local function window(offset: number)
		return opening(offset, 2.6, 4, 5)
	end
	local front = { opening(0, 6, 0, 9), window(-side), window(side) }
	local back = { window(-side), window(side) }
	CastleKit.roomWalls(
		s,
		at(spec.X, FLOOR, spec.Z),
		spec.Width,
		spec.Depth,
		spec.Height,
		spec.Color,
		spec.Material,
		if spec.Door < 0 then front else back,
		if spec.Door > 0 then front else back,
		{ window(0) },
		{}
	)
	PartBuilder.GableRoof(
		s,
		at(spec.X, FLOOR + spec.Height, spec.Z),
		spec.Width,
		spec.Depth,
		spec.Rise,
		0.8,
		spec.Roof,
		Enum.Material.Slate,
		spec.Color,
		spec.Material,
		"Stone",
		8
	)
	block(
		s.Model,
		"RoomFloor",
		spec.X - spec.Width / 2 + 1.5,
		spec.X + spec.Width / 2 - 1.5,
		FLOOR,
		FLOOR + 0.3,
		spec.Z - spec.Depth / 2 + 1.5,
		spec.Z + spec.Depth / 2 - 1.5,
		Color3.fromRGB(110, 78, 50),
		Enum.Material.WoodPlanks
	)
	return s
end

local function chimney(s: PartBuilder.Structure, x: number, z: number, height: number)
	for i = 1, 3 do
		PartBuilder.Piece(
			s,
			"Chimney",
			Vector3.new(2.6, height / 3, 2.6),
			at(x, FLOOR + (i - 0.5) * height / 3, z),
			Color3.fromRGB(150, 85, 65),
			Enum.Material.Brick,
			"Stone"
		)
	end
end

local function fountain(parent: Instance)
	local s = CastleKit.structure(parent, "castle_fountain", "Fountain")
	local x, z = 599, -112
	for i = 0, 7 do
		PartBuilder.Piece(
			s,
			"Basin",
			Vector3.new(5.4, 2, 1.2),
			at(x, FLOOR, z) * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 1, 6.5),
			STONE_WARM,
			Enum.Material.Marble,
			"Stone"
		)
	end
	PartBuilder.Deco(s.Model, Vector3.new(11, 0.2, 11), at(x, FLOOR + 1.3, z), WATER, Enum.Material.Glass)
	-- A king in bronze on a column
	PartBuilder.Drum(s, "Column", 3, 8, at(x, FLOOR + 4, z), STONE_WARM, Enum.Material.Marble, "Stone")
	PartBuilder.Drum(s, "Capital", 4.4, 1, at(x, FLOOR + 8.5, z), STONE_WARM, Enum.Material.Marble, "Stone")
	local bronze = Color3.fromRGB(135, 100, 55)
	local function figure(name: string, size: Vector3, y: number)
		PartBuilder.Piece(s, name, size, at(x, FLOOR + y, z), bronze, Enum.Material.Metal, "Stone")
	end
	figure("StatueLegs", Vector3.new(1.2, 2.4, 1.6), 10.2)
	figure("StatueBody", Vector3.new(1.4, 2.6, 2.2), 12.7)
	figure("StatueHead", Vector3.new(1.3, 1.3, 1.3), 14.65)
	figure("StatueCrown", Vector3.new(1.5, 0.5, 1.5), 15.55)
end

local function barracks(parent: Instance)
	local s = room(parent, {
		Id = "castle_barracks",
		Name = "Barracks",
		X = 574,
		Z = -140,
		Width = 34,
		Depth = 16,
		Height = 12,
		Rise = 6,
		Color = STONE,
		Material = Enum.Material.Cobblestone,
		Roof = ROOF_RED,
		Door = 1,
	})
	for _, dx in { -13, -7, 7, 13 } do
		loose(s, "Bunk", Vector3.new(3, 1.6, 7), 574 + dx, FLOOR + 0.3, -143, CRIMSON)
		loose(s, "Chest", Vector3.new(2.4, 1.4, 1.6), 574 + dx, FLOOR + 0.3, -136, OAK)
	end
end

local function armoury(parent: Instance)
	local s = room(parent, {
		Id = "castle_armoury",
		Name = "Armoury",
		X = 620,
		Z = -140,
		Width = 24,
		Depth = 16,
		Height = 12,
		Rise = 6,
		Color = STONE,
		Material = Enum.Material.Cobblestone,
		Roof = SLATE_BLUE,
		Door = 1,
	})
	for _, dx in { -8, -3, 3, 8 } do
		loose(s, "WeaponRack", Vector3.new(3.4, 5, 1), 620 + dx, FLOOR + 0.3, -145.5, OAK)
		loose(s, "Shield", Vector3.new(2, 2.4, 0.4), 620 + dx, FLOOR + 5.3, -145.5, CRIMSON, Enum.Material.Metal)
	end

	-- The forge, under a lean-to beside the armoury
	local forge = CastleKit.structure(parent, "castle_forge", "Forge")
	for _, x in { 633, 642 } do
		for _, z in { -147, -133 } do
			PartBuilder.Post(forge, at(x, FLOOR, z), 9, 0.8, OAK)
		end
	end
	PartBuilder.Panel(
		forge,
		at(637.5, FLOOR + 9.4, -140),
		Vector3.new(10.4, 0.8, 15),
		OAK,
		Enum.Material.WoodPlanks,
		"Roof",
		8
	)
	loose(forge, "Furnace", Vector3.new(4, 4, 4), 638, FLOOR, -144, Color3.fromRGB(140, 80, 62), Enum.Material.Brick)
	loose(
		forge,
		"Embers",
		Vector3.new(2.4, 0.4, 2.4),
		638,
		FLOOR + 4,
		-144,
		Color3.fromRGB(255, 110, 30),
		Enum.Material.Neon
	)
	loose(forge, "AnvilBlock", Vector3.new(1.4, 1.6, 1.4), 636, FLOOR, -137, OAK)
	loose(forge, "Anvil", Vector3.new(2.6, 1, 1.2), 636, FLOOR + 1.6, -137, IRON, Enum.Material.Metal)
	loose(forge, "Trough", Vector3.new(1.6, 1.4, 4), 641, FLOOR, -138, OAK)
end

local function kitchens(parent: Instance)
	local s = room(parent, {
		Id = "castle_kitchens",
		Name = "Kitchens",
		X = 571,
		Z = -32,
		Width = 28,
		Depth = 18,
		Height = 11,
		Rise = 6,
		Color = STONE_WARM,
		Material = Enum.Material.Brick,
		Roof = ROOF_RED,
		Door = -1,
	})
	chimney(s, 586.3, -28, 21)
	loose(s, "Range", Vector3.new(3, 4, 8), 582, FLOOR + 0.3, -30, STONE_DARK, Enum.Material.Cobblestone)
	loose(s, "Table", Vector3.new(12, 2.5, 4), 568, FLOOR + 0.3, -30, OAK)
	for _, x in { 560, 563, 566 } do
		loose(
			s,
			"Sack",
			Vector3.new(2, 2.4, 2),
			x,
			FLOOR + 0.3,
			-26,
			Color3.fromRGB(190, 170, 120),
			Enum.Material.Fabric
		)
	end

	local bakery = room(parent, {
		Id = "castle_bakehouse",
		Name = "Bakehouse",
		X = 602,
		Z = -32,
		Width = 22,
		Depth = 16,
		Height = 11,
		Rise = 6,
		Color = STONE_WARM,
		Material = Enum.Material.Brick,
		Roof = ROOF_RED,
		Door = -1,
	})
	chimney(bakery, 614.3, -28, 21)
	loose(
		bakery,
		"Oven",
		Vector3.new(4, 4.5, 6),
		609,
		FLOOR + 0.3,
		-29,
		Color3.fromRGB(150, 85, 65),
		Enum.Material.Brick
	)
	loose(bakery, "KneadingTable", Vector3.new(8, 2.5, 3), 599, FLOOR + 0.3, -28, OAK)
	for _, x in { 596, 599, 602 } do
		loose(
			bakery,
			"Loaf",
			Vector3.new(1.8, 0.8, 1),
			x,
			FLOOR + 2.8,
			-28,
			Color3.fromRGB(200, 140, 70),
			Enum.Material.Sand
		)
	end
end

local function awnings(parent: Instance)
	local cloths = { CRIMSON, SLATE_BLUE, GOLD, Color3.fromRGB(70, 130, 80) }
	for i, spot in { { 626, -52 }, { 642, -52 }, { 626, -32 }, { 642, -32 } } do
		local s = CastleKit.structure(parent, "castle_stall_" .. i, "Market Stall")
		local x, z = spot[1], spot[2]
		for _, dx in { -4, 4 } do
			for _, dz in { -3, 3 } do
				PartBuilder.Post(s, at(x + dx, FLOOR, z + dz), 7, 0.6, OAK)
			end
		end
		for stripe = 1, 4 do
			PartBuilder.Piece(
				s,
				"Awning",
				Vector3.new(2.2, 0.4, 7.4),
				at(x - 4.4 + (stripe - 0.5) * 2.2, FLOOR + 7.2, z),
				if stripe % 2 == 1 then cloths[i] else Color3.fromRGB(230, 222, 200),
				Enum.Material.Fabric,
				"Timber"
			)
		end
		loose(s, "Counter", Vector3.new(7, 2.6, 2), x, FLOOR, z - 1.5, OAK)
		for _, dx in { -2, 0, 2 } do
			loose(s, "Goods", Vector3.new(1.4, 1, 1.4), x + dx, FLOOR + 2.6, z - 1.5, cloths[i], Enum.Material.Fabric)
		end
	end
end

local function trainingYard(parent: Instance)
	local s = CastleKit.structure(parent, "castle_training", "Training Yard")
	for i, x in { 564, 572, 580 } do
		local z = if i == 2 then -54 else -60
		PartBuilder.Post(s, at(x, FLOOR, z), 5, 0.6, OAK)
		PartBuilder.Piece(
			s,
			"DummyBody",
			Vector3.new(1.6, 2.4, 1.6),
			at(x, FLOOR + 6.2, z),
			Color3.fromRGB(205, 170, 95),
			Enum.Material.Fabric,
			"Glass"
		)
		PartBuilder.Beam(s, at(x, FLOOR + 6.4, z), 4, 0.4, 0.4, OAK)
	end
	-- Archery butts at the east end
	for _, z in { -64, -54 } do
		PartBuilder.Post(s, at(594, FLOOR, z), 3, 0.8, OAK)
		for i, size in { 4.4, 2.8, 1.2 } do
			PartBuilder.Piece(
				s,
				"Target",
				Vector3.new(0.3, size, size),
				at(594.3 - i * 0.3, FLOOR + 5.2, z),
				if i == 2 then CRIMSON else Color3.fromRGB(235, 225, 200),
				Enum.Material.Fabric,
				"Glass"
			)
		end
	end
	for x = 560, 592, 8 do
		PartBuilder.Post(s, at(x, FLOOR, -70), 3.2, 0.6, OAK)
	end
	PartBuilder.Beam(s, at(576, FLOOR + 2.6, -70), 32.6, 0.5, 0.4, OAK)
end

local function grandCourt(parent: Instance)
	fountain(parent)
	barracks(parent)
	armoury(parent)
	kitchens(parent)
	awnings(parent)
	trainingYard(parent)
	for i, x in { 590, 608 } do
		local lamp = CastleKit.structure(parent, "castle_fountain_lantern_" .. i, "Lantern")
		PartBuilder.LanternPost(lamp, at(x, FLOOR, -100), 8)
	end
end

local function kingsCourt(parent: Instance)
	local s = room(parent, {
		Id = "castle_lodgings",
		Name = "Royal Lodgings",
		X = 715,
		Z = -33,
		Width = 40,
		Depth = 18,
		Height = 14,
		Rise = 8,
		Color = STONE_WARM,
		Material = Enum.Material.Brick,
		Roof = SLATE_BLUE,
		Door = -1,
	})
	block(s.Model, "Carpet", 712, 718, FLOOR + 0.3, FLOOR + 0.4, -40.5, -28, CRIMSON, Enum.Material.Fabric)
	for _, x in { 699.5, 729.5 } do
		loose(s, "Bed", Vector3.new(6, 2, 8), x, FLOOR + 0.3, -29.5, CRIMSON, Enum.Material.Fabric)
		loose(s, "Wardrobe", Vector3.new(4, 7, 2), x + 1.5, FLOOR + 0.3, -39.5, OAK)
	end
	loose(s, "Table", Vector3.new(8, 2.5, 4), 723, FLOOR + 0.3, -36, OAK)

	-- Low steps either side of the keep door
	for _, z in { { -99, -94 }, { -76, -71 } } do
		block(parent, "KeepStep", 690, 692, FLOOR, FLOOR + 1, z[1], z[2], STONE_DARK, Enum.Material.Slate)
		block(parent, "KeepStep", 692, 694, FLOOR, FLOOR + 2, z[1], z[2], STONE_DARK, Enum.Material.Slate)
	end
	for i, spot in { { 687, -96.5 }, { 687, -73.5 }, { 668, -108 }, { 668, -62 }, { 668, -44 }, { 684, -115 } } do
		local fire = CastleKit.structure(parent, "castle_brazier_" .. i, "Brazier")
		CastleKit.brazier(fire, spot[1], FLOOR, spot[2])
	end
	-- Standards on poles
	for i, z in { -102, -68 } do
		local standard = CastleKit.structure(parent, "castle_standard_" .. i, "Royal Standard")
		PartBuilder.Post(standard, at(678, FLOOR, z), 15, 0.6, OAK)
		CastleKit.banner(standard, at(678, FLOOR + 11, z + if z < -85 then 0.425 else -0.425))
	end
end

local function hedge(s: PartBuilder.Structure, x0: number, x1: number, z0: number, z1: number)
	local alongX = x1 - x0 > z1 - z0
	local length = if alongX then x1 - x0 else z1 - z0
	local count = math.ceil(length / 5)
	local step = length / count
	for i = 1, count do
		local offset = (i - 0.5) * step
		loose(
			s,
			"Hedge",
			Vector3.new(if alongX then step else x1 - x0, 2.4, if alongX then z1 - z0 else step),
			if alongX then x0 + offset else (x0 + x1) / 2,
			GROUND,
			if alongX then (z0 + z1) / 2 else z0 + offset,
			HEDGE,
			Enum.Material.Grass
		)
	end
end

local function flowerBed(s: PartBuilder.Structure, x: number, z: number, color: Color3)
	loose(s, "Bed", Vector3.new(8, 0.6, 4), x, GROUND, z, Color3.fromRGB(95, 66, 42), Enum.Material.Ground)
	for dx = -3, 3, 1.5 do
		for _, dz in { -1, 1 } do
			PartBuilder.Deco(
				s.Model,
				Vector3.new(0.8, 0.9, 0.8),
				at(x + dx, GROUND + 1.05, z + dz),
				color,
				Enum.Material.Grass
			)
		end
	end
end

-- A walk under a lean-to roof against a wall. posts are its open side; the roof covers { x0, x1, z0, z1 }.
local function arcade(s: PartBuilder.Structure, posts: { Vector3 }, x0: number, x1: number, z0: number, z1: number)
	for _, post in posts do
		PartBuilder.Post(s, CFrame.new(post), 8, 1, STONE_WARM, Enum.Material.Marble)
	end
	PartBuilder.Panel(
		s,
		at((x0 + x1) / 2, GROUND + 8.4, (z0 + z1) / 2),
		Vector3.new(x1 - x0, 0.8, z1 - z0),
		ROOF_RED,
		Enum.Material.Slate,
		"Roof",
		8
	)
end

local function gardenCourt(parent: Instance)
	local gravel = Color3.fromRGB(170, 156, 128)
	block(parent, "GardenPath", 658, 704, GROUND - 0.3, FLOOR, -147, -143, gravel, Enum.Material.Pebble)
	block(parent, "GardenPath", 674, 678, GROUND - 0.3, FLOOR, -143, -126.5, gravel, Enum.Material.Pebble)

	local south = CastleKit.structure(parent, "castle_cloister_south", "Cloister", GROUND)
	local posts: { Vector3 } = {}
	for x = 684, 744, 10 do
		table.insert(posts, Vector3.new(x, GROUND, -132))
	end
	arcade(south, posts, 683, 745, -133, -126.5)
	local east = CastleKit.structure(parent, "castle_cloister_east", "Cloister", GROUND)
	arcade(east, {
		Vector3.new(748, GROUND, -153),
		Vector3.new(748, GROUND, -143),
		Vector3.new(748, GROUND, -133),
	}, 747, 757, -154, -132)

	local pool = CastleKit.structure(parent, "castle_pool", "Garden Pool", GROUND)
	local x, z = 717, -148
	for _, dz in { -5.5, 5.5 } do
		for _, dx in { -4, 4 } do
			loose(pool, "PoolRim", Vector3.new(8, 1.4, 1), x + dx, GROUND, z + dz, STONE_WARM, Enum.Material.Marble)
		end
	end
	for _, dx in { -7.5, 7.5 } do
		loose(pool, "PoolRim", Vector3.new(1, 1.4, 10), x + dx, GROUND, z, STONE_WARM, Enum.Material.Marble)
	end
	PartBuilder.Deco(pool.Model, Vector3.new(14, 0.2, 10), at(x, GROUND + 0.9, z), WATER, Enum.Material.Glass)

	local planting = CastleKit.structure(parent, "castle_garden", "Garden", GROUND)
	hedge(planting, 682, 704, -142, -140.5)
	hedge(planting, 682, 704, -150, -148.5)
	hedge(planting, 728, 742, -156, -154.5)
	flowerBed(planting, 689, -153, Color3.fromRGB(205, 50, 60))
	flowerBed(planting, 700, -154, Color3.fromRGB(235, 200, 60))
	flowerBed(planting, 735, -140, Color3.fromRGB(130, 80, 180))
	flowerBed(planting, 668, -138, Color3.fromRGB(240, 240, 235))

	local trees = CastleKit.structure(parent, "castle_garden_trees", "Garden Trees", GROUND)
	local rng = Random.new(2121)
	for i, spot in { { 668, -134 }, { 722, -156 }, { 737, -141 } } do
		PartBuilder.Tree(trees, if i == 2 then "birch" else "oak", Vector3.new(spot[1], GROUND, spot[2]), rng)
	end
	for i, spot in { { 672, -141 }, { 707, -137 } } do
		local lamp = CastleKit.structure(parent, "castle_garden_lantern_" .. i, "Lantern", GROUND)
		PartBuilder.LanternPost(lamp, at(spot[1], GROUND, spot[2]), 7)
	end
	-- A bench looking over the pool
	loose(planting, "Bench", Vector3.new(6, 1.6, 1.6), 728, GROUND, -137, OAK)
	loose(planting, "BenchBack", Vector3.new(6, 3, 0.6), 728, GROUND, -135.9, OAK)
end

function GreatCourts.Build(parent: Instance)
	-- The Grand and King's Courts are paved; the Garden Court keeps the plateau's grass
	for _, slab in { { 543, 655, -165, -5 }, { 655, 760, -125, -5 } } do
		block(
			parent,
			"CourtPaving",
			slab[1],
			slab[2],
			FLOOR - 1.2,
			FLOOR,
			slab[3],
			slab[4],
			CastleKit.PAVING,
			Enum.Material.Cobblestone
		)
	end
	grandCourt(parent)
	kingsCourt(parent)
	gardenCourt(parent)
end

return GreatCourts
