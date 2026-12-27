--!strict
-- Everyday things standing about the Grand and King's Courts. Each group is its own small structure. All of it
-- stays off the road through the gates, the places engines turn, the doors and the stairs.
local CastleKit = require(script.Parent.CastleKit)
local PartBuilder = require(script.Parent.PartBuilder)

local CourtDressing = {}

local FLOOR = CastleKit.FLOOR
local OAK, CRIMSON, STONE_WARM = CastleKit.OAK, CastleKit.CRIMSON, CastleKit.STONE_WARM
local IRON = Color3.fromRGB(52, 52, 58)
local CANVAS = Color3.fromRGB(222, 212, 188)
local HAY = Color3.fromRGB(212, 176, 80)

local at = CastleKit.at

local function piece(
	s: PartBuilder.Structure,
	name: string,
	size: Vector3,
	x: number,
	y: number,
	z: number,
	color: Color3,
	material: Enum.Material?
): Part
	return PartBuilder.Piece(s, name, size, at(x, FLOOR + y, z), color, material or Enum.Material.WoodPlanks, "Timber")
end

local function wagon(parent: Instance, x: number, z: number)
	local s = CastleKit.structure(parent, "castle_wagon", "Covered Wagon")
	for _, dx in { -3, 3 } do
		for _, dz in { -2.55, 2.55 } do
			PartBuilder.Piece(
				s,
				"Wheel",
				Vector3.new(0.5, 3.2, 3.2),
				at(x + dx, FLOOR + 1.6, z + dz) * CFrame.Angles(0, math.pi / 2, 0),
				OAK,
				Enum.Material.Wood,
				"Timber",
				Enum.PartType.Cylinder
			)
		end
	end
	piece(s, "WagonBed", Vector3.new(9, 0.6, 4.6), x, 2, z, OAK)
	for _, dz in { -2.15, 2.15 } do
		piece(s, "Canvas", Vector3.new(8.6, 3, 0.3), x, 3.8, z + dz, CANVAS, Enum.Material.Fabric)
	end
	piece(s, "CanvasTop", Vector3.new(9, 0.4, 5), x, 5.5, z, CANVAS, Enum.Material.Fabric)
	piece(s, "Shaft", Vector3.new(4, 0.4, 0.5), x - 6.5, 2, z, OAK)
	for _, dx in { -2, 1.5 } do
		PartBuilder.Barrel(s, at(x + dx, FLOOR + 2.3, z))
	end
end

local function hay(parent: Instance, id: string, x: number, z: number)
	local s = CastleKit.structure(parent, id, "Hay Bales")
	for level, offsets in { { -3, 0, 3 }, { -1.5, 1.5 }, { 0 } } do
		for _, dx in offsets do
			piece(s, "HayBale", Vector3.new(2.9, 2, 2.4), x + dx, level * 2 - 1, z, HAY, Enum.Material.Grass)
		end
	end
end

local function barrels(parent: Instance, id: string, x: number, z: number)
	local s = CastleKit.structure(parent, id, "Barrels")
	for _, spot in { { 0, 0 }, { 2.3, 0.2 }, { 4.6, 0 }, { 1.1, 2.2 }, { 3.5, 2.3 } } do
		PartBuilder.Barrel(s, at(x + spot[1], FLOOR, z + spot[2]))
	end
end

local function crates(parent: Instance, id: string, x: number, z: number)
	local s = CastleKit.structure(parent, id, "Stacked Crates")
	for _, dz in { 0, 3.2, 6.4 } do
		PartBuilder.Crate(s, at(x, FLOOR, z + dz), 3)
		PartBuilder.Crate(s, at(x + 3.2, FLOOR, z + dz), 3)
	end
	PartBuilder.Crate(s, at(x, FLOOR + 3, z + 1.6), 2.8)
	PartBuilder.Crate(s, at(x + 3.2, FLOOR + 3, z + 4.8), 2.8)
end

-- count racks of spears in a line running along X from x
local function weaponRacks(parent: Instance, id: string, x: number, z: number, count: number)
	for i = 1, count do
		local s = CastleKit.structure(parent, string.format("%s_%d", id, i), "Weapon Rack")
		local centre = x + (i - 1) * 7
		for _, dx in { -2.5, 2.5 } do
			PartBuilder.Post(s, at(centre + dx, FLOOR, z), 3.6, 0.5, OAK)
		end
		piece(s, "RackBar", Vector3.new(5.5, 0.4, 0.5), centre, 3.8, z, OAK)
		for _, dx in { -1.5, -0.5, 0.5, 1.5 } do
			piece(s, "Spear", Vector3.new(0.25, 6, 0.25), centre + dx, 3, z + 0.375, OAK, Enum.Material.Wood)
			piece(s, "SpearHead", Vector3.new(0.4, 0.8, 0.25), centre + dx, 6.4, z + 0.375, IRON, Enum.Material.Metal)
		end
	end
end

local function noticeBoard(parent: Instance, x: number, z: number)
	local s = CastleKit.structure(parent, "castle_noticeboard", "Notice Board")
	for _, dx in { -2.3, 2.3 } do
		PartBuilder.Post(s, at(x + dx, FLOOR, z), 6, 0.6, OAK)
	end
	piece(s, "Board", Vector3.new(4, 2.8, 0.4), x, 4.2, z, Color3.fromRGB(140, 100, 62))
	for i, dx in { -1.2, 0.1, 1.3 } do
		local y = if i == 2 then 4.5 else 4
		piece(s, "Notice", Vector3.new(0.9, 1.3, 0.1), x + dx, y, z + 0.25, CANVAS, Enum.Material.Fabric)
	end
	piece(s, "BoardRoof", Vector3.new(6, 0.4, 1.4), x, 6.2, z, CRIMSON, Enum.Material.Slate)
end

-- A clipped tree in a square stone planter
local function planter(parent: Instance, id: string, x: number, z: number)
	local s = CastleKit.structure(parent, id, "Planted Tree")
	local marble = Enum.Material.Marble
	for _, dz in { -2, 2 } do
		piece(s, "Planter", Vector3.new(4.6, 1.6, 0.6), x, 0.8, z + dz, STONE_WARM, marble)
	end
	for _, dx in { -2, 2 } do
		piece(s, "Planter", Vector3.new(0.6, 1.6, 3.4), x + dx, 0.8, z, STONE_WARM, marble)
	end
	piece(s, "Soil", Vector3.new(3.4, 1.4, 3.4), x, 0.7, z, Color3.fromRGB(95, 66, 42), Enum.Material.Ground)
	PartBuilder.Post(s, at(x, FLOOR + 1.4, z), 6, 0.8, Color3.fromRGB(95, 66, 42))
	for i, diameter in { 6, 4 } do
		PartBuilder.Piece(
			s,
			"Leaves",
			Vector3.new(diameter, diameter, diameter),
			at(x, FLOOR + 5.6 + i * 2.6, z),
			Color3.fromRGB(62, 118, 48),
			Enum.Material.Grass,
			"Roof",
			Enum.PartType.Ball
		)
	end
end

-- A water trough with a rail to tie horses to behind it
local function horseLine(parent: Instance, id: string, x: number, z: number)
	local s = CastleKit.structure(parent, id, "Horse Trough")
	for _, dx in { -2.4, 2.4 } do
		piece(s, "TroughFoot", Vector3.new(0.6, 0.8, 2), x + dx, 0.4, z, OAK)
	end
	piece(s, "TroughBase", Vector3.new(6, 0.4, 2), x, 1, z, OAK)
	for _, dz in { -0.85, 0.85 } do
		piece(s, "TroughSide", Vector3.new(6, 1.1, 0.3), x, 1.75, z + dz, OAK)
	end
	for _, dx in { -2.85, 2.85 } do
		piece(s, "TroughEnd", Vector3.new(0.3, 1.1, 1.4), x + dx, 1.75, z, OAK)
	end
	PartBuilder.Deco(
		s.Model,
		Vector3.new(5.4, 0.2, 1.4),
		at(x, FLOOR + 2, z),
		Color3.fromRGB(50, 110, 160),
		Enum.Material.Glass
	)
	for _, dx in { -4, 0, 4 } do
		PartBuilder.Post(s, at(x + dx, FLOOR, z + 3), 3.4, 0.6, OAK)
	end
	PartBuilder.Beam(s, at(x, FLOOR + 3.6, z + 3), 9, 0.4, 0.5, OAK)
end

function CourtDressing.Build(parent: Instance)
	-- Grand Court
	wagon(parent, 567, -116)
	hay(parent, "castle_hay_grand", 551, -143)
	barrels(parent, "castle_barrels_grand_1", 548, -108)
	barrels(parent, "castle_barrels_grand_2", 643, -22)
	weaponRacks(parent, "castle_rack_grand", 621, -124, 4)
	crates(parent, "castle_crates_kitchen", 552, -38)
	noticeBoard(parent, 556, -101)
	planter(parent, "castle_planter_1", 584, -112)
	planter(parent, "castle_planter_2", 614, -112)
	horseLine(parent, "castle_trough_grand", 627, -18)

	-- King's Court
	horseLine(parent, "castle_trough_king", 669, -30)
	weaponRacks(parent, "castle_rack_king", 708, -119, 3)
	barrels(parent, "castle_barrels_king", 742, -119)
	hay(parent, "castle_hay_king", 748, -100)
	crates(parent, "castle_crates_king", 744, -18)
end

return CourtDressing
