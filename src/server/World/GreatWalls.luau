--!strict
-- The great walls round the Grand, King's and Garden Courts: curtain walls with walks, square towers the walks
-- pass through, the middle and inner gatehouses, the garden wall and the stairs up from each court.
local CastleKit = require(script.Parent.CastleKit)
local PartBuilder = require(script.Parent.PartBuilder)

local GreatWalls = {}

local FLOOR, GROUND, WALK = CastleKit.FLOOR, CastleKit.GROUND, CastleKit.WALK
local GATE_Z = CastleKit.GATE_Z
local STONE, STONE_DARK, STONE_WARM = CastleKit.STONE, CastleKit.STONE_DARK, CastleKit.STONE_WARM
local SLATE_BLUE, ROOF_RED = CastleKit.SLATE_BLUE, CastleKit.ROOF_RED

local MIDDLE, INNER, EAST = 543, 655, 760 -- wall lines along Z
local NORTH, SOUTH = -165, -5 -- wall lines along X
local THICKNESS = 6
local BODY = WALK - 1 - GROUND -- masonry under the walk
local DOOR = 4.6 -- doorway from a tower onto a walk
local TREAD = 1.15
local OFF = 0.7 -- doorways sit this far in from the wall line, clear of the battlements

local at = CastleKit.at
local block = CastleKit.block

type WallSpec = {
	Id: string,
	Name: string,
	AlongX: boolean, -- runs along X at z = Line, otherwise along Z at x = Line
	Line: number,
	From: number,
	To: number,
	Outward: number, -- which way the battlements face: 1 or -1 along the other axis
	Buttresses: boolean?,
	Gaps: { { number } }?, -- world stretches of the battlements left open for a stair
	Postern: number?, -- world position of a doorway through the wall
	Banners: { { number } }?, -- { world position along the wall, face: 1 or -1 along the other axis }
}

local function wallFrame(alongX: boolean, x: number, z: number, outward: number): CFrame
	local turn = if alongX
		then (if outward > 0 then 0 else math.pi)
		else (if outward > 0 then math.pi / 2 else -math.pi / 2)
	return at(x, GROUND, z) * CFrame.Angles(0, turn, 0)
end

local function curtain(parent: Instance, spec: WallSpec)
	local s = CastleKit.structure(parent, spec.Id, spec.Name, GROUND)
	local length, middle = spec.To - spec.From, (spec.From + spec.To) / 2
	local alongX = spec.AlongX
	local x = if alongX then middle else spec.Line
	local z = if alongX then spec.Line else middle
	local origin = wallFrame(alongX, x, z, spec.Outward)
	local function localX(world: number): number
		local point = if alongX then Vector3.new(world, GROUND, spec.Line) else Vector3.new(spec.Line, GROUND, world)
		return origin:PointToObjectSpace(point).X
	end

	local openings: CastleKit.Openings = {}
	local postern = spec.Postern
	if postern then
		table.insert(openings, PartBuilder.Opening(localX(postern), 7, 0, 10))
	end
	local slits = math.max(1, math.floor(length / 22))
	for i = 1, slits do
		local offset = -length / 2 + (i - 0.5) * length / slits
		if not postern or math.abs(offset - localX(postern)) > 5 then
			table.insert(openings, PartBuilder.Opening(offset, 0.9, 10, 6))
		end
	end
	PartBuilder.Wall(s, origin, length, BODY, THICKNESS, STONE, Enum.Material.Cobblestone, "CastleStone", 7, openings)

	-- The walk is never destructible; the battlements stand on its outer edge
	local half = THICKNESS / 2
	if alongX then
		block(
			s.Model,
			"WallWalk",
			spec.From,
			spec.To,
			WALK - 1,
			WALK,
			spec.Line - half,
			spec.Line + half,
			STONE_DARK,
			Enum.Material.Slate
		)
	else
		block(
			s.Model,
			"WallWalk",
			spec.Line - half,
			spec.Line + half,
			WALK - 1,
			WALK,
			spec.From,
			spec.To,
			STONE_DARK,
			Enum.Material.Slate
		)
	end
	local gaps: { { number } } = {}
	local open = spec.Gaps
	if open then
		for _, gap in open do
			local a, b = localX(gap[1]), localX(gap[2])
			table.insert(gaps, { math.min(a, b), math.max(a, b) })
		end
	end
	CastleKit.parapet(s, origin * CFrame.new(0, WALK - GROUND, half - 0.7), length, STONE, gaps)

	local banners = spec.Banners
	if banners then
		for _, banner in banners do
			local out = banner[2] * (half + 0.125)
			local cf = if alongX
				then at(banner[1], FLOOR + 16, spec.Line + out)
				else at(spec.Line + out, FLOOR + 16, banner[1]) * CFrame.Angles(0, math.pi / 2, 0)
			CastleKit.banner(s, cf)
		end
	end

	if spec.Buttresses then
		local count = math.floor(length / 20)
		for i = 1, count do
			local offset = -length / 2 + i * length / (count + 1)
			for level, depth in { 2.6, 1.6 } do
				PartBuilder.Piece(
					s,
					"Buttress",
					Vector3.new(4, 9, depth),
					origin * CFrame.new(offset, (level - 0.5) * 9, half + depth / 2),
					STONE_DARK,
					Enum.Material.Cobblestone,
					"CastleStone"
				)
			end
		end
	end
end

local function buildWalls(parent: Instance)
	-- North and south walls, and between the towers along them
	for _, outward in { -1, 1 } do
		local side = if outward < 0 then "north" else "south"
		local line = if outward < 0 then NORTH else SOUTH
		for i, span in { { 550, 591 }, { 605, 648 }, { 662, 701 }, { 715, 751 } } do
			curtain(parent, {
				Id = string.format("castle_wall_great_%s_%d", side, i),
				Name = if side == "north" then "Great North Wall" else "Great South Wall",
				AlongX = true,
				Line = line,
				From = span[1],
				To = span[2],
				Outward = outward,
				Buttresses = true,
			})
		end
	end
	for i, span in { { -156, -132 }, { -118, -72 }, { -58, -14 } } do
		curtain(parent, {
			Id = "castle_wall_great_east_" .. i,
			Name = "Great East Wall",
			AlongX = false,
			Line = EAST,
			From = span[1],
			To = span[2],
			Outward = 1,
			Buttresses = true,
		})
	end

	-- The middle wall, between the Lower and Grand Courts. Its battlements open where the two stairs arrive.
	local middle: { { Id: string, From: number, To: number, Gap: { number }?, Banner: number? } } = {
		{ Id = "castle_wall_middle_north", From = -158, To = -134, Banner = -146 },
		{ Id = "castle_wall_east", From = -120, To = -103, Gap = { -108.2, -103.8 } },
		{ Id = "castle_wall_east_south", From = -67, To = -50, Gap = { -66.2, -61.8 } },
		{ Id = "castle_wall_middle_south", From = -36, To = -12, Banner = -18 },
	}
	for _, segment in middle do
		curtain(parent, {
			Id = segment.Id,
			Name = "Middle Wall",
			AlongX = false,
			Line = MIDDLE,
			From = segment.From,
			To = segment.To,
			Outward = -1,
			Gaps = if segment.Gap then { segment.Gap } else nil,
			Banners = if segment.Banner then { { segment.Banner, 1 } } else nil,
		})
	end

	-- The inner wall, with a postern from the Grand Court into the Garden Court
	curtain(parent, {
		Id = "castle_wall_inner_north",
		Name = "Inner Wall",
		AlongX = false,
		Line = INNER,
		From = -158,
		To = -103,
		Outward = -1,
		Postern = -145,
		Banners = { { -127, -1 }, { -112, -1 }, { -120, 1 } },
	})
	curtain(parent, {
		Id = "castle_wall_inner_south",
		Name = "Inner Wall",
		AlongX = false,
		Line = INNER,
		From = -67,
		To = -12,
		Outward = -1,
		Banners = { { -55, -1 }, { -34, -1 }, { -55, 1 }, { -24, 1 } },
	})
end

local function door(side: string, offset: number, width: number?): CastleKit.Door
	return { Side = side, Offset = offset, Width = width or DOOR }
end

local function buildTowers(parent: Instance)
	local function tower(
		id: string,
		x: number,
		z: number,
		side: number,
		height: number,
		roof: Color3?,
		doors: { CastleKit.Door }
	)
		local s = CastleKit.structure(parent, id, "Castle Tower", GROUND)
		CastleKit.tower(s, x, z, { Side = side, Height = height, Color = STONE, Roof = roof, Doors = doors })
	end

	-- Along the middle wall. castle_tower_2 and 3 also take the Lower Court's walks, through their west doors.
	tower("castle_tower_nw", MIDDLE, NORTH, 14, 40, SLATE_BLUE, { door("S", OFF), door("E", OFF) })
	tower("castle_tower_2", MIDDLE, -127, 14, 37, nil, {
		door("N", OFF),
		door("S", OFF),
		door("W", 0.85, 4.3),
	})
	tower("castle_tower_3", MIDDLE, -43, 14, 37, nil, {
		door("N", OFF),
		door("S", OFF),
		door("W", -0.85, 4.3),
	})
	tower("castle_tower_sw", MIDDLE, SOUTH, 14, 40, SLATE_BLUE, { door("N", OFF), door("E", -OFF) })

	for i, x in { 598, INNER, 708 } do
		local north = { door("W", OFF), door("E", OFF) }
		local south = { door("W", -OFF), door("E", -OFF) }
		if x == INNER then
			table.insert(north, door("S", OFF))
			table.insert(south, door("N", OFF))
		end
		tower("castle_tower_north_" .. i, x, NORTH, 14, 37, nil, north)
		tower("castle_tower_south_" .. i, x, SOUTH, 14, 37, nil, south)
	end
	for i, z in { -125, -65 } do
		tower("castle_tower_east_" .. i, EAST, z, 14, 37, nil, { door("N", -OFF), door("S", -OFF) })
	end
	-- The two great eastern towers, the tallest things after the keep
	tower("castle_tower_ne", EAST, NORTH, 18, 50, ROOF_RED, { door("W", OFF), door("S", -OFF) })
	tower("castle_tower_se", EAST, SOUTH, 18, 50, ROOF_RED, { door("W", -OFF), door("N", -OFF) })
end

type GateStyle = {
	Id: string,
	Name: string,
	X: number,
	Height: number,
	Color: Color3,
	Arch: Color3,
	Roof: Color3,
	Cloth: Color3,
	Device: Color3,
	Crest: boolean?, -- a gilded shield over the arch
}

local function gatehouse(parent: Instance, style: GateStyle)
	local s = CastleKit.structure(parent, style.Id, style.Name, GROUND)
	local x = style.X
	for _, side in { -1, 1 } do
		local z = GATE_Z + side * 13
		CastleKit.tower(s, x, z, {
			Side = 10,
			Height = style.Height,
			Color = style.Color,
			Roof = style.Roof,
			Doors = { door("N", OFF), door("S", OFF) },
		})
		CastleKit.banner(s, at(x - 5.15, FLOOR + 15, z) * CFrame.Angles(0, math.pi / 2, 0), style.Cloth, style.Device)
		-- A stone haunch under the arch, clear of the roadway
		PartBuilder.Piece(
			s,
			"Corbel",
			Vector3.new(THICKNESS, 1.4, 1.6),
			at(x, FLOOR + 18.3, GATE_Z + side * 7.2),
			STONE_DARK,
			Enum.Material.Cobblestone,
			"CastleStone"
		)
	end
	-- The arch over the road, 19 clear, carrying the wall walk across
	local under = FLOOR + 19
	PartBuilder.Panel(
		s,
		at(x, (under + WALK - 1) / 2, GATE_Z),
		Vector3.new(THICKNESS, WALK - 1 - under, 16),
		style.Arch,
		Enum.Material.Cobblestone,
		"CastleStone",
		5.4
	)
	block(s.Model, "WallWalk", x - 3, x + 3, WALK - 1, WALK, GATE_Z - 8, GATE_Z + 8, STONE_DARK, Enum.Material.Slate)
	CastleKit.parapet(s, wallFrame(false, x, GATE_Z, -1) * CFrame.new(0, WALK - GROUND, 2.3), 16, style.Color)
	if style.Crest then
		PartBuilder.Piece(
			s,
			"Crest",
			Vector3.new(0.4, 4, 4),
			at(x - 3.2, FLOOR + 22, GATE_Z) * CFrame.Angles(math.pi / 4, 0, 0),
			CastleKit.GOLD,
			Enum.Material.Metal,
			"Stone"
		)
	end
end

local function buildGates(parent: Instance)
	gatehouse(parent, {
		Id = "castle_gate_middle",
		Name = "Middle Gatehouse",
		X = MIDDLE,
		Height = 40,
		Color = STONE,
		Arch = STONE_DARK,
		Roof = ROOF_RED,
		Cloth = CastleKit.CRIMSON,
		Device = CastleKit.GOLD,
	})
	gatehouse(parent, {
		Id = "castle_gate_inner",
		Name = "Inner Gatehouse",
		X = INNER,
		Height = 44,
		Color = STONE_WARM,
		Arch = STONE_WARM,
		Roof = SLATE_BLUE,
		Cloth = SLATE_BLUE,
		Device = CastleKit.GOLD,
		Crest = true,
	})
	for i, spot in { { 535, -95 }, { 535, -75 }, { 647, -95 }, { 647, -75 } } do
		local lamp = CastleKit.structure(parent, "castle_gate_lantern_" .. i, "Lantern")
		PartBuilder.LanternPost(lamp, at(spot[1], FLOOR, spot[2]), 9)
	end
end

local function buildGardenWall(parent: Instance)
	local s = CastleKit.structure(parent, "castle_wall_garden", "Garden Wall", GROUND)
	local from, to = INNER + 3, EAST - 7
	local length, middle = to - from, (from + to) / 2
	PartBuilder.Wall(
		s,
		at(middle, GROUND, -125),
		length,
		12,
		3,
		STONE_WARM,
		Enum.Material.Brick,
		"Stone",
		6,
		{ PartBuilder.Opening(676 - middle, 8, 0, 10) }
	)
	local count = math.ceil(length / 8)
	for i = 1, count do
		PartBuilder.Piece(
			s,
			"Coping",
			Vector3.new(length / count, 0.8, 3.6),
			at(from + (i - 0.5) * length / count, GROUND + 12.4, -125),
			STONE_DARK,
			Enum.Material.Slate,
			"Stone"
		)
	end
end

-- Stone stairs from each of the new courts up to the walk
local function buildStairs(parent: Instance)
	local east, west = Vector3.new(1, 0, 0), Vector3.new(0, 0, -1)
	-- To is the face of the tower beyond (along the way of climbing): each landing runs right up to it, so there
	-- is no hole beside the walk
	local stairs = {
		{ Foot = Vector3.new(556, 0, NORTH + 5), Way = east, Base = FLOOR, To = 591 }, -- Grand Court, north
		{ Foot = Vector3.new(556, 0, SOUTH - 5), Way = east, Base = FLOOR, To = 591 }, -- Grand Court, south
		{ Foot = Vector3.new(666, 0, SOUTH - 5), Way = east, Base = FLOOR, To = 701 }, -- King's Court, south
		{ Foot = Vector3.new(EAST - 5, 0, -20.25), Way = west, Base = FLOOR, To = -58 }, -- King's Court, east
		{ Foot = Vector3.new(665, 0, NORTH + 5), Way = east, Base = GROUND, To = 701 }, -- Garden Court
	}
	for _, stair in stairs do
		local foot = if stair.Way == east then stair.Foot.X else stair.Foot.Z
		local climb = math.floor(WALK - stair.Base + 0.5) - 1 -- treads before the landing
		local landing = math.abs(stair.To - foot) - climb * TREAD
		CastleKit.stair(parent, stair.Foot, stair.Way, stair.Base, WALK, 4, TREAD, landing)
	end
end

function GreatWalls.Build(parent: Instance)
	buildWalls(parent)
	buildTowers(parent)
	buildGates(parent)
	buildGardenWall(parent)
	buildStairs(parent)
end

return GreatWalls
