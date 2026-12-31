--!strict
-- The timber-framed cottages outside the town wall. The ridge runs front to back, the front faces local +Z.
local Builder = require(script.Parent.Builder)
local Garden = require(script.Parent.Garden)

local Houses = {}

local BASE_Y = 2 -- top of the foundation
local WALL_HEIGHT = 12
local BRICK_SIZE = 4.2
local WALL_THICKNESS = 1
local ROOF_BRICK_SIZE = 4.3

local BEAM_COLOR = Color3.fromRGB(75, 45, 25)
local WOOD_COLOR = Color3.fromRGB(95, 60, 35)
local STONE_COLOR = Color3.fromRGB(115, 115, 118)
local CHIMNEY_COLOR = Color3.fromRGB(140, 70, 60)
local LINEN_COLOR = Color3.fromRGB(225, 220, 205)

type Rect = Builder.Rect
type Site = Builder.Site

local function rect(minX: number, maxX: number, minY: number, maxY: number): Rect
	return { MinX = minX, MaxX = maxX, MinY = minY, MaxY = maxY }
end

-- Window sills and lintels sit on the same two heights, so walls split into three even rows
local function window(minX: number, maxX: number): Rect
	return rect(minX, maxX, 4.2, 8.4)
end

-- Two walkable steps from the ground (y = 0) up to the foundation (y = 2). `face` is the foundation's front.
local function doorSteps(site: Site, x: number, face: number)
	for i, top in { 1.35, 0.7 } do
		local centre = CFrame.new(x, top / 2, face + i - 0.5)
		Builder.Ground(site, "DoorStep", Vector3.new(5, top, 1), centre, STONE_COLOR, Enum.Material.Cobblestone)
	end
end

local function wallWithWindows(
	site: Site,
	offset: CFrame,
	length: number,
	style: Builder.Style,
	outward: number,
	windows: { Rect },
	doors: { Rect }?
)
	local openings = table.clone(windows)
	if doors then
		table.move(doors, 1, #doors, #openings + 1, openings)
	end
	Builder.Wall(site, offset, length, WALL_HEIGHT, WALL_THICKNESS, style, BRICK_SIZE, openings)
	for _, opening in windows do
		Builder.Window(site, offset, WALL_THICKNESS, outward, opening, BEAM_COLOR)
	end
end

local function chimney(site: Site, x: number, z: number, height: number)
	local segment = height / 3
	for i = 0, 2 do
		Builder.Part(
			site,
			"BrickChimney",
			Vector3.new(2.4, segment, 2.4),
			CFrame.new(x, BASE_Y + segment * (i + 0.5), z),
			CHIMNEY_COLOR,
			Enum.Material.Brick,
			{ brickType = "Stone", structural = true }
		)
	end
	Builder.Part(
		site,
		"ChimneyCap",
		Vector3.new(3, 0.6, 3),
		CFrame.new(x, BASE_Y + height + 0.3, z),
		STONE_COLOR,
		Enum.Material.Cobblestone,
		{ brickType = "Stone", structural = true }
	)
end

-- Timber tie beam across the foot of a gable, in three pieces
local function tieBeam(site: Site, halfSpan: number, z: number)
	local segment = halfSpan * 2 / 3
	for i = -1, 1 do
		Builder.Part(
			site,
			"TieBeam",
			Vector3.new(segment, 0.7, 0.3),
			CFrame.new(i * segment, BASE_Y + WALL_HEIGHT - 0.35, z),
			BEAM_COLOR,
			Enum.Material.Wood,
			{ structural = true }
		)
	end
end

local function cottageFurniture(site: Site, blanketColor: Color3)
	local function piece(name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material)
		Builder.Part(site, name, size, CFrame.new(position), color, material, { health = 35, reward = 10 })
	end
	piece("BedFrame", Vector3.new(4, 1, 7), Vector3.new(-6, 2.75, -6.5), WOOD_COLOR, Enum.Material.Wood)
	piece("BedBlanket", Vector3.new(4.2, 0.4, 4.8), Vector3.new(-6, 3.45, -5.5), blanketColor, Enum.Material.Fabric)
	piece("BedPillow", Vector3.new(3, 0.5, 1.4), Vector3.new(-6, 3.5, -9), LINEN_COLOR, Enum.Material.Fabric)
	piece("TableTop", Vector3.new(4, 0.5, 3), Vector3.new(-3, 5, 3), WOOD_COLOR, Enum.Material.WoodPlanks)
	piece("TableLeg", Vector3.new(1, 2.5, 1), Vector3.new(-3, 3.5, 3), BEAM_COLOR, Enum.Material.Wood)
	piece("Stool", Vector3.new(1.4, 1.6, 1.4), Vector3.new(-6, 3.05, 3), BEAM_COLOR, Enum.Material.Wood)
	piece("Stool", Vector3.new(1.4, 1.6, 1.4), Vector3.new(0, 3.05, 3), BEAM_COLOR, Enum.Material.Wood)
	piece("Bookshelf", Vector3.new(1.2, 6, 4), Vector3.new(7.6, 5.25, 1), WOOD_COLOR, Enum.Material.WoodPlanks)
	piece("ShelfBooks", Vector3.new(0.9, 1, 3), Vector3.new(7.6, 8.75, 1), blanketColor, Enum.Material.Fabric)
	Builder.Barrel(site, "Barrel", Vector3.new(6, 3.75, 8), 2.4, 3, WOOD_COLOR)
end

export type CottagePalette = { wall: Color3, roof: Color3, roofMaterial: Enum.Material, door: Color3 }

function Houses.Cottage(
	parent: Instance,
	origin: CFrame,
	id: string,
	name: string,
	palette: CottagePalette,
	garden: Garden.Options
)
	local w, l = 18, 22
	local site = Builder.NewSite(parent, origin, id, name, 35, BASE_Y)
	Builder.RegisterOrientedFootprint(origin, 13, 16.5) -- house and garden

	Builder.Ground(
		site,
		"Foundation",
		Vector3.new(w + 1, BASE_Y, l + 1),
		CFrame.new(0, BASE_Y / 2, 0),
		STONE_COLOR,
		Enum.Material.Cobblestone
	)
	Builder.Ground(
		site,
		"WoodFloor",
		Vector3.new(w - 1, 0.25, l - 1),
		CFrame.new(0, BASE_Y + 0.125, 0),
		BEAM_COLOR,
		Enum.Material.WoodPlanks
	)
	doorSteps(site, 0, l / 2 + 0.5)

	local plaster = { color = palette.wall, material = Enum.Material.Concrete, brickType = "Plaster" }
	local frontLength, sideLength = w - 1.2, l - 1.2
	local front = CFrame.new(0, BASE_Y, l / 2)
	local back = CFrame.new(0, BASE_Y, -l / 2)
	local right = CFrame.new(w / 2, BASE_Y, 0) * CFrame.Angles(0, math.rad(90), 0)
	local left = CFrame.new(-w / 2, BASE_Y, 0) * CFrame.Angles(0, math.rad(90), 0)

	wallWithWindows(
		site,
		front,
		frontLength,
		plaster,
		1,
		{ window(-7, -4.2), window(4.2, 7) },
		{ rect(-2.1, 2.1, 0, 8.4) }
	)
	wallWithWindows(site, back, frontLength, plaster, -1, { window(-1.5, 1.5) })
	-- Side walls are turned 90 degrees: their local X is the cottage's -Z
	wallWithWindows(site, left, sideLength, plaster, -1, { window(-1.5, 1.5) })
	wallWithWindows(site, right, sideLength, plaster, 1, { window(-6.2, -3.2) })
	Builder.CornerPosts(site, w / 2, l / 2, BASE_Y, WALL_HEIGHT, BRICK_SIZE, BEAM_COLOR)

	Builder.Part(
		site,
		"OakDoor",
		Vector3.new(4.1, 8.35, 0.35),
		CFrame.new(0, BASE_Y + 4.175, l / 2),
		palette.door,
		Enum.Material.WoodPlanks,
		{ health = 60, reward = 15, structural = true }
	)
	Builder.Part(
		site,
		"DoorStrap",
		Vector3.new(3.4, 0.4, 0.2),
		CFrame.new(-0.2, BASE_Y + 6, l / 2 + 0.275),
		Color3.fromRGB(40, 40, 45),
		Enum.Material.Metal,
		{ health = 40, reward = 3, structural = true }
	)

	local angle = math.rad(38)
	local wallTop = BASE_Y + WALL_HEIGHT
	local rise = (w / 2) * math.tan(angle)
	for _, side in { -1, 1 } do
		local z = side * l / 2
		local proud = z + side * (WALL_THICKNESS / 2 + 0.15)
		Builder.Gable(site, CFrame.identity, z, w / 2, wallTop, rise, WALL_THICKNESS, plaster)
		tieBeam(site, frontLength / 2, proud)
		Builder.Part(
			site,
			"KingPost",
			Vector3.new(0.6, rise - 0.8, 0.3),
			CFrame.new(0, wallTop + (rise - 0.8) / 2, proud),
			BEAM_COLOR,
			Enum.Material.Wood,
			{ structural = true }
		)
	end
	Builder.Roof(
		site,
		CFrame.identity,
		{ Builder.Pitch(w / 2, wallTop, angle, 1.5) },
		l + 3,
		{ color = palette.roof, material = palette.roofMaterial, brickType = "Roof" },
		BEAM_COLOR,
		ROOF_BRICK_SIZE
	)

	chimney(site, w / 2 - 2, -5.5, 18.6)
	cottageFurniture(site, palette.door)
	Garden.Build(site, garden)
end

return Houses
