--!strict
-- Grand Central: the station hall north of the square, with the track through its north side under an arch of glass
-- and iron, a clock tower over the doors and the counter where rail carts are handed out
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RailData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailData"))
local RailTrack = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailTrack"))
local PartBuilder = require(script.Parent.PartBuilder)
local RailKit = require(script.Parent.RailKit)
local RailLayout = require(script.Parent.RailLayout)

local GrandCentral = {}

local BRICK = Color3.fromRGB(158, 84, 66)
local STONE = Color3.fromRGB(206, 196, 172)
local IRON = Color3.fromRGB(48, 62, 58)
local GLASS = Color3.fromRGB(170, 215, 225)
local SLATE = Color3.fromRGB(70, 74, 86)
local OAK = Color3.fromRGB(112, 76, 46)
local GOLD = Color3.fromRGB(212, 175, 85)

local HALL = RailLayout.Hall
local CENTRE_X = (HALL.MinX + HALL.MaxX) / 2
local FLOOR = 2.5 -- platform and ticket hall: one studs above the rail head
local EAVES = 18.5 -- top of every outside wall
local ARCH_Z, ARCH_HALF, ARCH_RISE = -135.25, 14.25, 8
local ARCH_SOUTH = ARCH_Z + ARCH_HALF
local DOOR_X = { -24, 0, 24 }

local function solid(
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
		CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color,
		material
	)
end

local function buildFloor(folder: Instance)
	local floor = Color3.fromRGB(190, 182, 164)
	-- The platform edge stays 3.4 or more from the track, which bends south towards the hall's west end
	solid(folder, "HallFloor", -135, HALL.MaxX, -0.5, FLOOR, -133, HALL.MaxZ, floor, Enum.Material.Marble)
	solid(folder, "HallFloor", HALL.MinX, -135, -0.5, FLOOR, -130.5, HALL.MaxZ, floor, Enum.Material.Marble)
	-- A warning stripe along the platform's edge
	solid(
		folder,
		"PlatformEdge",
		-135,
		HALL.MaxX - 1,
		FLOOR,
		FLOOR + 0.1,
		-133,
		-132.2,
		GOLD,
		Enum.Material.SmoothPlastic
	)
	-- Two steps up to the doors from the square
	for i, height in { 1.7, 0.85 } do
		local z = HALL.MaxZ + (i - 1) * 1.6
		solid(
			folder,
			"DoorStep",
			HALL.MinX + 6,
			HALL.MaxX - 6,
			-0.5,
			height,
			z,
			z + 1.6,
			STONE,
			Enum.Material.Cobblestone
		)
	end
end

local function buildWalls(s: PartBuilder.Structure)
	local function wall(origin: CFrame, length: number, height: number, openings: any)
		PartBuilder.Wall(s, origin, length, height, 1, BRICK, Enum.Material.Brick, "Stone", 6, openings)
	end

	-- South front: three wide doors with tall windows between them
	local south = CFrame.new(CENTRE_X, FLOOR, HALL.MaxZ - 0.5)
	local front = {}
	for _, x in DOOR_X do
		table.insert(front, PartBuilder.Opening(x, 10, 0, 11))
	end
	local lights = {}
	for _, x in { -35, -12, 12, 35 } do
		local light = PartBuilder.Opening(x, 5, 3.5, 8.5)
		table.insert(front, light)
		table.insert(lights, light)
	end
	wall(south, 80, EAVES - FLOOR, front)
	for _, light in lights do
		PartBuilder.Window(s, south, light, 1, STONE)
	end

	-- North wall, behind the track
	local north = CFrame.new(CENTRE_X, 0, HALL.MinZ + 0.5) * CFrame.Angles(0, math.pi, 0)
	local back = {}
	for _, x in { -30, -15, 15, 30 } do
		table.insert(back, PartBuilder.Opening(x, 6, 10, 6))
	end
	wall(north, 80, EAVES, back)
	for _, opening in back do
		PartBuilder.Window(s, north, opening, 1, STONE)
	end

	-- End walls, each with an opening the carts and their riders pass through
	for _, x in { HALL.MinX + 0.5, HALL.MaxX - 0.5 } do
		local z = (HALL.MinZ + HALL.MaxZ) / 2
		local along = RailTrack.Nearest(Vector3.new(x, 1.5, -137))
		local nearest = RailTrack.PositionAt(along).Z
		-- Turned a quarter, so the wall's own X runs towards north
		local origin = CFrame.new(x, 0, z) * CFrame.Angles(0, math.pi / 2, 0)
		wall(origin, 53, EAVES, { PartBuilder.Opening(z - nearest, 12.5, 0, 14) })
	end

	-- Stone coping round the top of the two long walls
	for _, z in { HALL.MaxZ - 0.5, HALL.MinZ + 0.5 } do
		PartBuilder.Beam(s, CFrame.new(CENTRE_X, EAVES + 0.3, z), 80, 0.6, 1.4, STONE, Enum.Material.Limestone)
	end
end

local function buildArch(s: PartBuilder.Structure)
	local segments = 6
	local function point(i: number): (number, number)
		local angle = math.pi * i / segments
		return ARCH_Z - math.cos(angle) * ARCH_HALF, EAVES + 0.6 + math.sin(angle) * ARCH_RISE
	end

	-- Iron columns and a girder carry the arch's south side; its north side stands on the wall
	for i = 0, 5 do
		local x = HALL.MinX + 1 + i * (78 / 5)
		PartBuilder.Post(s, CFrame.new(x, FLOOR, ARCH_SOUTH), EAVES - FLOOR, 0.9, IRON, Enum.Material.Metal)
		for j = 1, segments do
			local z0, y0 = point(j - 1)
			local z1, y1 = point(j)
			local a, b = Vector3.new(x, y0, z0), Vector3.new(x, y1, z1)
			PartBuilder.Piece(
				s,
				"ArchRib",
				Vector3.new(0.8, 0.8, (b - a).Magnitude + 0.3),
				CFrame.lookAt((a + b) / 2, b),
				IRON,
				Enum.Material.Metal,
				"Stone"
			)
		end
	end
	PartBuilder.Beam(s, CFrame.new(CENTRE_X, EAVES + 0.3, ARCH_SOUTH), 80, 0.6, 1, IRON, Enum.Material.Metal)

	for bay = 0, 4 do
		local x = HALL.MinX + 1 + (bay + 0.5) * (78 / 5)
		for j = 1, segments do
			local z0, y0 = point(j - 1)
			local z1, y1 = point(j)
			local a, b = Vector3.new(x, y0, z0), Vector3.new(x, y1, z1)
			PartBuilder.Piece(
				s,
				"RoofGlass",
				Vector3.new(78 / 5 - 0.6, 0.25, (b - a).Magnitude),
				CFrame.lookAt((a + b) / 2, b),
				GLASS,
				Enum.Material.Glass,
				"Glass"
			).Transparency =
				0.55
		end
	end
end

local function buildTower(s: PartBuilder.Structure)
	local z = HALL.MaxZ - 5
	local base, height = EAVES + 0.6, 15
	local faces = {
		CFrame.new(CENTRE_X, base, z + 4.5),
		CFrame.new(CENTRE_X, base, z - 4.5) * CFrame.Angles(0, math.pi, 0),
		CFrame.new(CENTRE_X + 4.5, base, z) * CFrame.Angles(0, math.pi / 2, 0),
		CFrame.new(CENTRE_X - 4.5, base, z) * CFrame.Angles(0, -math.pi / 2, 0),
	}
	for i, face in faces do
		local length = if i <= 2 then 10 else 8
		PartBuilder.Wall(s, face, length, height, 1, BRICK, Enum.Material.Brick, "Stone", 5, nil, false)
		local clock = face * CFrame.new(0, 9, 0.7)
		PartBuilder.Piece(
			s,
			"ClockFace",
			Vector3.new(0.4, 6.4, 6.4),
			clock * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(245, 240, 225),
			Enum.Material.SmoothPlastic,
			"Glass",
			Enum.PartType.Cylinder
		)
		-- Ten past ten
		for _, hand in { { angle = 60, length = 2 }, { angle = -60, length = 2.8 } } do
			PartBuilder.Piece(
				s,
				"ClockHand",
				Vector3.new(0.3, hand.length, 0.15),
				clock
					* CFrame.new(0, 0, 0.27)
					* CFrame.Angles(0, 0, math.rad(hand.angle))
					* CFrame.new(0, hand.length / 2, 0),
				IRON,
				Enum.Material.Metal,
				"Timber"
			)
		end
	end
	local y = base + height
	for i, width in { 11.4, 8.6, 6, 3.4 } do
		PartBuilder.Piece(
			s,
			"TowerRoof",
			Vector3.new(width, 1.8, width),
			CFrame.new(CENTRE_X, y + 0.9 + (i - 1) * 1.8, z),
			SLATE,
			Enum.Material.Slate,
			"Roof"
		)
	end
	PartBuilder.Post(s, CFrame.new(CENTRE_X, y + 7.2, z), 5, 0.35, GOLD, Enum.Material.Metal)
end

local function buildFurniture(folder: Instance, s: PartBuilder.Structure)
	-- The station's name over the doors, facing the square
	RailKit.Board(
		s,
		CFrame.lookAlong(Vector3.new(CENTRE_X, FLOOR + 13.6, HALL.MaxZ + 0.2), Vector3.zAxis),
		30,
		3.6,
		"GRAND CENTRAL"
	)
	-- And on the wall across the track, for riders coming in
	RailKit.Board(
		s,
		CFrame.lookAlong(Vector3.new(CENTRE_X, 7, HALL.MinZ + 1.2), Vector3.zAxis),
		22,
		3.6,
		"Grand Central"
	)

	-- Ticket office at the west end: the counter faces east into the hall
	local counter =
		solid(folder, "TicketCounter", -124, -122.2, FLOOR, FLOOR + 3.4, -110, -106, OAK, Enum.Material.WoodPlanks)
	CollectionService:AddTag(counter, RailData.CounterTag)
	solid(folder, "CounterTop", -124.3, -121.9, FLOOR + 3.4, FLOOR + 3.7, -110.3, -105.7, GOLD, Enum.Material.Metal)
	for _, z in { -113.5, -102.5 } do
		PartBuilder.Panel(
			s,
			CFrame.new(-127.5, FLOOR + 4.5, z),
			Vector3.new(10, 9, 0.8),
			OAK,
			Enum.Material.WoodPlanks,
			"Timber",
			5
		)
	end
	PartBuilder.Panel(
		s,
		CFrame.new(-132.1, FLOOR + 4.5, -108),
		Vector3.new(0.8, 9, 11.8),
		OAK,
		Enum.Material.WoodPlanks,
		"Timber",
		5
	)
	for _, z in { -113.5, -102.5 } do
		PartBuilder.Post(s, CFrame.new(-122.8, FLOOR, z), 9, 0.8, OAK)
	end
	RailKit.Board(s, CFrame.lookAlong(Vector3.new(-122.8, FLOOR + 8, -108), Vector3.xAxis), 11.8, 2.2, "RAIL CARTS")

	-- The route board, listing the line in the order a cart going forwards meets it
	local lines = { "THE LINE" }
	local here = 0
	for i, station in RailTrack.Stations do
		if station.Id == "central" then
			here = i
		end
	end
	for i = 0, #RailTrack.Stations - 1 do
		local station = RailTrack.Stations[(here - 1 + i) % #RailTrack.Stations + 1]
		table.insert(lines, station.Name)
	end
	for _, x in { -94, -82 } do
		PartBuilder.Post(s, CFrame.new(x, FLOOR, -112), 4, 0.6, IRON, Enum.Material.Metal)
	end
	RailKit.Board(
		s,
		CFrame.lookAlong(Vector3.new(-88, FLOOR + 8.5, -112), Vector3.zAxis),
		13,
		9,
		table.concat(lines, "\n")
	)

	for _, spot in { Vector2.new(-112, -124), Vector2.new(-98, -124), Vector2.new(-84, -124), Vector2.new(-72, -106) } do
		RailKit.Bench(s, CFrame.new(spot.X, FLOOR, spot.Y), OAK)
	end
	PartBuilder.LanternPost(s, CFrame.new(-96, FLOOR, -101), 8)
	RailKit.Lamp(s, CFrame.new(-74, FLOOR, -127), 8)
	for _, x in { -75, -71 } do
		PartBuilder.Crate(s, CFrame.new(x, FLOOR, -98), 2.6)
	end
end

function GrandCentral.Build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Grand Central"
	folder.Parent = parent
	buildFloor(folder)
	local s = PartBuilder.Structure(folder, "rail_station_central", "Grand Central", "Village", FLOOR, 60)
	buildWalls(s)
	-- South roof over the ticket hall, from the arch's girder to the front wall
	PartBuilder.GableRoof(
		s,
		CFrame.new(CENTRE_X, EAVES + 0.6, (ARCH_SOUTH + HALL.MaxZ) / 2),
		80,
		HALL.MaxZ - ARCH_SOUTH,
		5,
		0,
		SLATE,
		Enum.Material.Slate,
		BRICK,
		Enum.Material.Brick,
		"Stone",
		9
	)
	buildArch(s)
	buildTower(s)
	buildFurniture(folder, s)
end

return GrandCentral
