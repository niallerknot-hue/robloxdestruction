--!strict
-- The keep in the King's Court: five floors joined by stairs, its door facing west down the line of gates.
local CastleKit = require(script.Parent.CastleKit)
local PartBuilder = require(script.Parent.PartBuilder)

local GreatKeep = {}

local FLOOR = CastleKit.FLOOR
local STONE, STONE_DARK, STONE_WARM = CastleKit.STONE, CastleKit.STONE_DARK, CastleKit.STONE_WARM
local OAK, CRIMSON, GOLD = CastleKit.OAK, CastleKit.CRIMSON, CastleKit.GOLD

local KEEP_X, KEEP_Z = 718, CastleKit.GATE_Z
local WIDTH, DEPTH, THICKNESS = 48, 44, 3
local RISE, FLIGHTS = 14, 4
local HEIGHT = 0.6 + RISE * FLIGHTS -- the walls stop level with the roof deck

local at = CastleKit.at

local function buildWalls(s: PartBuilder.Structure)
	local function wall(origin: CFrame, length: number, door: boolean)
		local openings: CastleKit.Openings = {}
		if door then
			table.insert(openings, PartBuilder.Opening(0, 8, 0, 13))
		end
		for _, y in { 19, 33, 47 } do
			for _, x in { -length / 4, length / 4 } do
				table.insert(openings, PartBuilder.Opening(x, 2.4, y, 4.5))
			end
		end
		PartBuilder.Wall(
			s,
			origin,
			length,
			HEIGHT,
			THICKNESS,
			STONE_WARM,
			Enum.Material.Cobblestone,
			"CastleStone",
			8,
			openings
		)
		for _, opening in openings do
			if opening.MinY > 0 then
				PartBuilder.Window(s, origin, opening, THICKNESS, STONE_DARK)
			end
		end
		PartBuilder.Merlons(
			s,
			origin * CFrame.new(0, HEIGHT, 0.7),
			length - (if length > 40 then 12 else 6), -- stop short of the corner turrets
			1.6,
			STONE_WARM,
			Enum.Material.Cobblestone,
			"CastleStone"
		)
	end

	local inset = THICKNESS / 2
	local short = DEPTH - THICKNESS * 2
	wall(at(KEEP_X - WIDTH / 2 + inset, FLOOR, KEEP_Z) * CFrame.Angles(0, -math.pi / 2, 0), short, true)
	wall(at(KEEP_X + WIDTH / 2 - inset, FLOOR, KEEP_Z) * CFrame.Angles(0, math.pi / 2, 0), short, false)
	wall(at(KEEP_X, FLOOR, KEEP_Z - DEPTH / 2 + inset) * CFrame.Angles(0, math.pi, 0), WIDTH, false)
	wall(at(KEEP_X, FLOOR, KEEP_Z + DEPTH / 2 - inset), WIDTH, false)
end

local function buildOutside(s: PartBuilder.Structure)
	-- Corner turrets
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local x, z = KEEP_X + dx * (WIDTH / 2 - 2.5), KEEP_Z + dz * (DEPTH / 2 - 2.5)
			local top = FLOOR + HEIGHT
			PartBuilder.Piece(
				s,
				"Turret",
				Vector3.new(5.4, 9, 5.4),
				at(x, top + 4.5, z),
				STONE,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
			for i, diameter in { 7, 5, 3, 1.4 } do
				PartBuilder.Drum(
					s,
					"TurretRoof",
					diameter,
					2.2,
					at(x, top + 9 + (i - 0.5) * 2.2, z),
					CastleKit.SLATE_BLUE,
					Enum.Material.Slate,
					"Roof"
				)
			end
		end
	end

	-- Piers and banners framing the door, clear of the road up to it
	local face = KEEP_X - WIDTH / 2
	for _, side in { -1, 1 } do
		PartBuilder.Piece(
			s,
			"DoorPier",
			Vector3.new(2, 12, 2.4),
			at(face - 1, FLOOR + 6, KEEP_Z + side * 7.4),
			STONE_DARK,
			Enum.Material.Cobblestone,
			"CastleStone"
		)
		for _, z in { 8.6, 17 } do
			CastleKit.banner(s, at(face - 0.15, FLOOR + 20, KEEP_Z + side * z) * CFrame.Angles(0, math.pi / 2, 0))
		end
	end
end

-- Floors, stairs and the roof deck are walkable, so they are never destructible.
-- Coordinates are relative to the keep centre; the interior is x -21..21, z -19..19.
local function buildInside(s: PartBuilder.Structure)
	local ground = FLOOR + 0.6
	local boards = Color3.fromRGB(118, 82, 50)
	local function slab(top: number, x0: number, x1: number, z0: number, z1: number)
		CastleKit.block(
			s.Model,
			"KeepFloor",
			KEEP_X + x0,
			KEEP_X + x1,
			top - 1,
			top,
			KEEP_Z + z0,
			KEEP_Z + z1,
			boards,
			Enum.Material.WoodPlanks
		)
	end
	slab(ground, -21, 21, -19, 19)

	-- Flights alternate between the north and south walls, each with a stairwell above it
	for flight = 1, FLIGHTS do
		local north = flight % 2 == 1
		local direction = if north then 1 else -1
		local base = ground + (flight - 1) * RISE
		local z = if north then -16.5 else 16.5
		for step = 1, RISE do
			PartBuilder.Solid(
				s.Model,
				"Stair",
				Vector3.new(1.5, step, 5),
				at(KEEP_X + direction * (-15 + (step - 0.5) * 1.5), base + step / 2, KEEP_Z + z),
				STONE_DARK,
				Enum.Material.Slate
			)
		end
		local top = base + RISE
		if north then
			slab(top, -21, 21, -14, 19)
			slab(top, -21, -16, -19, -14)
			slab(top, 6, 21, -19, -14)
		else
			slab(top, -21, 21, -19, 14)
			slab(top, -21, -6, 14, 19)
			slab(top, 16, 21, 14, 19)
		end
	end

	local function loose(name: string, size: Vector3, x: number, y: number, z: number, color: Color3)
		CastleKit.loose(s, name, size, KEEP_X + x, y, KEEP_Z + z, color)
	end
	for _, z in { 11, 14, 17 } do
		loose("Barrel", Vector3.new(2.2, 3, 2.2), 19, ground, z, OAK)
	end
	for _, z in { -7, 7 } do
		loose("Table", Vector3.new(16, 2.5, 4), 4, ground, z, OAK)
		loose("Bench", Vector3.new(16, 1.4, 1), 4, ground, z + 3, OAK)
	end
	loose("Bed", Vector3.new(8, 1.6, 5), 14, ground + RISE, 6, CRIMSON)
	loose("Chest", Vector3.new(3, 2, 2), -16, ground + RISE, 5, OAK)
	loose("MapTable", Vector3.new(10, 2.5, 7), 0, ground + RISE * 2, 0, OAK)
	loose("ThroneSeat", Vector3.new(3, 1.6, 3), 15, ground + RISE * 3, 0, GOLD)
	loose("ThroneBack", Vector3.new(0.6, 6, 3), 17, ground + RISE * 3, 0, GOLD)
	loose("Chest", Vector3.new(3, 2, 2), 16, ground + RISE * 3, -8, GOLD)

	local deck = ground + RISE * FLIGHTS
	PartBuilder.Solid(
		s.Model,
		"FlagPole",
		Vector3.new(0.7, 20, 0.7),
		at(KEEP_X + 6, deck + 10, KEEP_Z),
		OAK,
		Enum.Material.Wood
	)
	PartBuilder.Loose(
		s,
		"Flag",
		Vector3.new(10, 6, 0.3),
		at(KEEP_X + 11.35, deck + 16.5, KEEP_Z),
		CRIMSON,
		Enum.Material.Fabric,
		"Timber"
	)
end

function GreatKeep.Build(parent: Instance)
	local s = CastleKit.structure(parent, "castle_keep", "Keep", FLOOR, 90)
	buildWalls(s)
	buildOutside(s)
	buildInside(s)
end

return GreatKeep
