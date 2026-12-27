--!strict
-- Shared pieces of Castle Greywall: levels, colours, banners, stairs, wall walks, walk-through towers and rooms.
local PartBuilder = require(script.Parent.PartBuilder)

local CastleKit = {}

CastleKit.ZONE = "Castle"
CastleKit.FLOOR = 35.2 -- top of the courtyard paving
CastleKit.GROUND = 35 -- the plateau itself, where the outer walls stand
CastleKit.WALK = 61.2 -- walking surface of the great walls
CastleKit.GATE_Z = -85 -- every gate and the keep door stand on this line

CastleKit.STONE = Color3.fromRGB(148, 142, 132)
CastleKit.STONE_DARK = Color3.fromRGB(108, 104, 100)
CastleKit.STONE_WARM = Color3.fromRGB(166, 150, 128)
CastleKit.SLATE_BLUE = Color3.fromRGB(62, 78, 112)
CastleKit.ROOF_RED = Color3.fromRGB(128, 58, 48)
CastleKit.OAK = Color3.fromRGB(88, 58, 36)
CastleKit.CRIMSON = Color3.fromRGB(160, 30, 38)
CastleKit.GOLD = Color3.fromRGB(214, 170, 60)
CastleKit.PAVING = Color3.fromRGB(122, 116, 106)

local FLOOR, GROUND, WALK = CastleKit.FLOOR, CastleKit.GROUND, CastleKit.WALK
local STONE_DARK, OAK = CastleKit.STONE_DARK, CastleKit.OAK
local IRON = Color3.fromRGB(45, 45, 50)

local QUARTER = CFrame.Angles(0, math.pi / 2, 0)
local TURNED = CFrame.Angles(0, math.pi, 0)

export type Openings = { { MinX: number, MaxX: number, MinY: number, MaxY: number } }
-- A doorway onto a wall walk. Side is the face ("N", "S", "E" or "W"), Offset how far its centre is from the
-- tower's centre along that face (+X on north and south faces, +Z on east and west ones).
export type Door = { Side: string, Offset: number, Width: number }
export type TowerStyle = {
	Side: number, -- width of the square
	Height: number, -- above the ground
	Color: Color3,
	Roof: Color3?, -- a stepped pointed roof; without one the top is flat
	Doors: { Door },
}

function CastleKit.at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local at = CastleKit.at

function CastleKit.structure(
	parent: Instance,
	id: string,
	name: string,
	baseY: number?,
	respawn: number?
): PartBuilder.Structure
	return PartBuilder.Structure(parent, id, name, CastleKit.ZONE, baseY or FLOOR, respawn or 60)
end

-- Never destructible box given by its edges
function CastleKit.block(
	parent: Instance,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3,
	material: Enum.Material
): Part
	return PartBuilder.Solid(
		parent,
		name,
		Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		at((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color,
		material
	)
end

-- A banner hanging on a wall; cf is its centre, facing local Z
function CastleKit.banner(s: PartBuilder.Structure, cf: CFrame, cloth: Color3?, device: Color3?)
	PartBuilder.Piece(
		s,
		"Banner",
		Vector3.new(3, 7, 0.25),
		cf,
		cloth or CastleKit.CRIMSON,
		Enum.Material.Fabric,
		"Timber"
	)
	PartBuilder.Piece(
		s,
		"BannerDevice",
		Vector3.new(1.6, 1.6, 0.35),
		cf * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 4),
		device or CastleKit.GOLD,
		Enum.Material.Fabric,
		"Timber"
	)
end

-- A fire basket on a stone foot standing at (x, y, z). "Lantern" in the name makes the client light it.
function CastleKit.brazier(s: PartBuilder.Structure, x: number, y: number, z: number)
	PartBuilder.Drum(s, "BrazierFoot", 1.4, 3, at(x, y + 1.5, z), STONE_DARK, Enum.Material.Slate, "Stone")
	PartBuilder.Drum(s, "BrazierBowl", 2.4, 0.8, at(x, y + 3.4, z), IRON, Enum.Material.Metal, "Timber")
	PartBuilder.Piece(
		s,
		"BrazierLantern",
		Vector3.new(1.4, 1.2, 1.4),
		at(x, y + 4.4, z),
		Color3.fromRGB(255, 150, 60),
		Enum.Material.Neon,
		"Glass"
	)
end

-- Solid stone steps one stud high. They climb from bottom towards direction (a unit X or Z vector), standing on
-- baseY, and end in a level landing. Returns the far end of the landing.
function CastleKit.stair(
	parent: Instance,
	bottom: Vector3,
	direction: Vector3,
	baseY: number,
	topY: number,
	width: number,
	tread: number,
	landing: number
)
	local steps = math.floor(topY - baseY + 0.5)
	local travelled = 0
	for i = 1, steps do
		local run = if i == steps then math.max(landing, tread) else tread
		local top = if i == steps then topY else baseY + i * (topY - baseY) / steps
		local middle = travelled + run / 2
		local size = if math.abs(direction.X) > 0.5
			then Vector3.new(run, top - baseY, width)
			else Vector3.new(width, top - baseY, run)
		PartBuilder.Solid(
			parent,
			"Stair",
			size,
			at(bottom.X + direction.X * middle, (baseY + top) / 2, bottom.Z + direction.Z * middle),
			STONE_DARK,
			Enum.Material.Slate
		)
		travelled += run
	end
end

-- Battlements along cf's X axis. They stand on never-destructible walks, so they only break when hit.
-- gaps are { from, to } stretches of local X left open.
function CastleKit.parapet(s: PartBuilder.Structure, cf: CFrame, length: number, color: Color3, gaps: { { number } }?)
	local count = math.max(2, math.floor((length + 2.5) / 5))
	local gap = (length - 2.4) / (count - 1)
	for i = 1, count do
		local x = -length / 2 + 1.2 + (i - 1) * gap
		local open = false
		if gaps then
			for _, span in gaps do
				if x + 1.2 > span[1] and x - 1.2 < span[2] then
					open = true
				end
			end
		end
		if not open then
			PartBuilder.Loose(
				s,
				"Merlon",
				Vector3.new(2.4, 2.8, 1.4),
				cf * CFrame.new(x, 1.4, 0),
				color,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
	end
end

local FACES: { [string]: { X: number, Z: number, Turn: CFrame } } = {
	N = { X = 0, Z = -1, Turn = TURNED },
	S = { X = 0, Z = 1, Turn = CFrame.identity },
	E = { X = 1, Z = 0, Turn = QUARTER },
	W = { X = -1, Z = 0, Turn = QUARTER:Inverse() },
}

local SHELL = 1.5 -- thickness of a tower's walls
local DOOR_HEIGHT = 9

-- A square hollow tower centred on (x, z) that the wall walk passes through: a floor at walk height and a
-- doorway on every side that has a wall. model receives the floors, which are never destructible.
function CastleKit.tower(s: PartBuilder.Structure, x: number, z: number, style: TowerStyle)
	local half = style.Side / 2
	local inner = half - SHELL
	local height = style.Height
	local sill = WALK - 1 - GROUND

	for _, side in { "N", "S", "E", "W" } do
		local face = FACES[side]
		local alongX = face.X == 0
		local length = if alongX then style.Side else style.Side - SHELL * 2
		local origin = at(x + face.X * (half - SHELL / 2), GROUND, z + face.Z * (half - SHELL / 2)) * face.Turn
		local openings: Openings = {}
		local door: Door? = nil
		for _, candidate in style.Doors do
			if candidate.Side == side then
				door = candidate
			end
		end
		if door then
			local world = origin.Position
				+ Vector3.new(if alongX then door.Offset else 0, 0, if alongX then 0 else door.Offset)
			local centre = origin:PointToObjectSpace(world).X
			table.insert(openings, PartBuilder.Opening(centre, door.Width, sill, DOOR_HEIGHT + 1))
			-- The floor carried through the doorway
			local px = x + face.X * (half - SHELL / 2) + (if alongX then door.Offset else 0)
			local pz = z + face.Z * (half - SHELL / 2) + (if alongX then 0 else door.Offset)
			local wx = if alongX then door.Width else SHELL
			local wz = if alongX then SHELL else door.Width
			CastleKit.block(
				s.Model,
				"TowerSill",
				px - wx / 2,
				px + wx / 2,
				WALK - 1,
				WALK,
				pz - wz / 2,
				pz + wz / 2,
				STONE_DARK,
				Enum.Material.Slate
			)
		else
			-- A slit looking out, above head height on the walk
			table.insert(openings, PartBuilder.Opening(0, 0.9, height * 0.4, 5))
		end
		PartBuilder.Wall(
			s,
			origin,
			length,
			height,
			SHELL,
			style.Color,
			Enum.Material.Cobblestone,
			"CastleStone",
			8,
			openings
		)
	end

	CastleKit.block(
		s.Model,
		"TowerFloor",
		x - inner,
		x + inner,
		WALK - 1,
		WALK,
		z - inner,
		z + inner,
		STONE_DARK,
		Enum.Material.Slate
	)

	local top = GROUND + height
	PartBuilder.Panel(
		s,
		at(x, top + 0.6, z),
		Vector3.new(style.Side + 1, 1.2, style.Side + 1),
		STONE_DARK,
		Enum.Material.Slate,
		"CastleStone",
		(style.Side + 1) / 2
	)
	for _, side in { "N", "S", "E", "W" } do
		local face = FACES[side]
		local edge = at(x + face.X * (half - 0.2), top + 1.2, z + face.Z * (half - 0.2)) * face.Turn
		local count = if style.Side >= 16 then 3 else 2
		local spread = style.Side - 4
		for i = 1, count do
			local offset = -spread / 2 + (i - 1) * spread / (count - 1)
			PartBuilder.Piece(
				s,
				"Merlon",
				Vector3.new(2.6, 2.8, 1.2),
				edge * CFrame.new(offset, 1.4, 0),
				style.Color,
				Enum.Material.Cobblestone,
				"CastleStone"
			)
		end
	end

	local roof = style.Roof
	if not roof then
		return
	end
	local y = top + 1.2
	for i, share in { 0.74, 0.54, 0.36, 0.18 } do
		local tier = 3
		PartBuilder.Piece(
			s,
			"TowerRoof",
			Vector3.new(style.Side * share, tier, style.Side * share),
			at(x, y + tier / 2, z),
			roof:Lerp(Color3.new(1, 1, 1), (i - 1) * 0.04),
			Enum.Material.Slate,
			"Roof"
		)
		y += tier
	end
	PartBuilder.Post(s, at(x, y, z), 6, 0.35, Color3.fromRGB(60, 50, 40))
	PartBuilder.Piece(
		s,
		"Pennant",
		Vector3.new(3.4, 1.8, 0.2),
		at(x + 1.875, y + 5, z),
		CastleKit.CRIMSON,
		Enum.Material.Fabric,
		"Timber"
	)
end

-- Four walls with windows round a room. The centre is at floor level.
function CastleKit.roomWalls(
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
		PartBuilder.Wall(s, origin, length, height, 1.5, color, material, "Stone", 6, openings)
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

-- A furnishing resting on a solid floor, so it only breaks when hit. y is the floor it stands on.
function CastleKit.loose(
	s: PartBuilder.Structure,
	name: string,
	size: Vector3,
	x: number,
	y: number,
	z: number,
	color: Color3,
	material: Enum.Material?
): Part
	return PartBuilder.Loose(
		s,
		name,
		size,
		at(x, y + size.Y / 2, z),
		color,
		material or Enum.Material.WoodPlanks,
		"Timber"
	)
end

return CastleKit
