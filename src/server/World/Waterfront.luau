--!strict
-- River dock, lake boathouse, the two arched bridges on the lake path, and the rowboats.
local BoatService = require(script.Parent.BoatService)
local PartBuilder = require(script.Parent.PartBuilder)

local Waterfront = {}

local BANK = 0.5 -- height of the level pads in TerrainGenerator

local PLANK = Color3.fromRGB(128, 92, 58)
local PILE = Color3.fromRGB(72, 50, 34)
local STONE = Color3.fromRGB(142, 136, 124)

-- The boathouse faces the middle of the lake along its local +Z
local BOATHOUSE_YAW = math.atan2(-0.692, 0.722)
local BOATHOUSE = CFrame.new(375, 0, 162) * CFrame.Angles(0, BOATHOUSE_YAW, 0)

local obstacles: { BoatService.Obstacle } = {}

local function bollard(s: PartBuilder.Structure, cf: CFrame)
	PartBuilder.Loose(s, "Bollard", Vector3.new(0.8, 1.8, 0.8), cf, PILE, Enum.Material.Wood, "Timber")
end

-- A plank pier running along cf's Z axis from 0 to length, with its deck top at cf's height
local function pier(model: Instance, cf: CFrame, width: number, length: number)
	PartBuilder.Solid(
		model,
		"PierDeck",
		Vector3.new(width, 0.6, length),
		cf * CFrame.new(0, -0.3, length / 2),
		PLANK,
		Enum.Material.WoodPlanks
	)
	for z = 1, length, 7 do
		for _, side in { -1, 1 } do
			PartBuilder.Solid(
				model,
				"Pile",
				Vector3.new(0.9, 12, 0.9),
				cf * CFrame.new(side * (width / 2 - 0.3), -6.2, z),
				PILE,
				Enum.Material.Wood
			)
		end
	end
	table.insert(obstacles, { CFrame = cf * CFrame.new(0, 0, length / 2), HalfX = width / 2, HalfZ = length / 2 })
end

local function buildDock(parent: Instance)
	local function structure(id: string, name: string): PartBuilder.Structure
		return PartBuilder.Structure(parent, id, name, "Dock", BANK, 40)
	end
	local top = BANK + 0.7

	-- The pier runs west from the bank into the river
	local yard = structure("dock_pier", "River Pier")
	pier(yard.Model, CFrame.new(-243, top, 60) * CFrame.Angles(0, -math.pi / 2, 0), 8, 25)
	for _, spot in { { -252, 1 }, { -260, 1 }, { -267, 1 }, { -252, -1 }, { -260, -1 } } do
		bollard(yard, CFrame.new(spot[1], top + 0.9, 60 + spot[2] * 3.4))
	end

	local cargo = structure("dock_cargo", "Dock Cargo")
	for _, spot in { { -236, 49 }, { -232.5, 49 }, { -236, 45.5 } } do
		PartBuilder.Crate(cargo, CFrame.new(spot[1], BANK, spot[2]), 3.2)
	end
	PartBuilder.Crate(cargo, CFrame.new(-236, BANK + 3.2, 49), 2.4)
	PartBuilder.Crate(cargo, CFrame.new(-229, BANK, 53), 2.4)
	for _, spot in { { -240, 54 }, { -229, 47 }, { -232, 44 }, { -241, 68 } } do
		PartBuilder.Barrel(cargo, CFrame.new(spot[1], BANK, spot[2]))
	end

	-- Crane lifting a crate
	local s = structure("dock_crane", "Dock Crane")
	local crane = CFrame.new(-243, BANK, 50)
	PartBuilder.Piece(
		s,
		"CraneBase",
		Vector3.new(4, 1.5, 4),
		crane * CFrame.new(0, 0.75, 0),
		STONE,
		Enum.Material.Cobblestone,
		"Stone"
	)
	PartBuilder.Post(s, crane, 14, 1.2, PILE)
	PartBuilder.Beam(s, crane * CFrame.new(-4, 14.2, 0), 11, 0.9, 0.9, PILE)
	PartBuilder.Piece(
		s,
		"CraneBrace",
		Vector3.new(6, 0.6, 0.6),
		crane * CFrame.new(-2.2, 11.9, 0) * CFrame.Angles(0, 0, -math.rad(42)),
		PILE,
		Enum.Material.Wood,
		"Timber"
	)
	PartBuilder.Piece(
		s,
		"CraneRope",
		Vector3.new(0.2, 6, 0.2),
		crane * CFrame.new(-8.8, 10.8, 0),
		Color3.fromRGB(180, 156, 110),
		Enum.Material.Fabric,
		"Glass"
	)
	PartBuilder.Piece(
		s,
		"HangingCrate",
		Vector3.new(2.6, 2.6, 2.6),
		crane * CFrame.new(-8.8, 6.5, 0),
		Color3.fromRGB(165, 122, 72),
		Enum.Material.WoodPlanks,
		"Timber"
	)

	PartBuilder.LanternPost(structure("dock_lantern", "Dock Lantern"), CFrame.new(-242, BANK, 65), 8)

	-- Fishing shack facing the river
	local shack = structure("dock_shack", "Fishing Shack")
	local shackCF = CFrame.new(-231, BANK, 74) * CFrame.Angles(0, -math.pi / 2, 0)
	PartBuilder.Solid(
		shack.Model,
		"ShackFloor",
		Vector3.new(11, 0.4, 9),
		shackCF * CFrame.new(0, -0.05, 0),
		PLANK,
		Enum.Material.WoodPlanks
	)
	PartBuilder.House(shack, shackCF, {
		Width = 11,
		Depth = 9,
		Storeys = 1,
		StoreyHeight = 8,
		RoofRise = 4,
		Wall = Color3.fromRGB(126, 150, 154),
		Frame = PILE,
		Roof = Color3.fromRGB(162, 126, 68),
		RoofMaterial = Enum.Material.Grass,
		WallMaterial = Enum.Material.WoodPlanks,
		WallType = "Timber",
		Chimney = true,
	})

	-- Net drying rack
	local rack = structure("dock_nets", "Net Rack")
	for _, x in { -240, -234 } do
		PartBuilder.Post(rack, CFrame.new(x, BANK, 83), 5, 0.4, PILE)
	end
	PartBuilder.Beam(rack, CFrame.new(-237, BANK + 5.2, 83), 6.6, 0.4, 0.4, PILE)
	PartBuilder.Piece(
		rack,
		"FishingNet",
		Vector3.new(5.6, 3.2, 0.2),
		CFrame.new(-237, BANK + 3.4, 83),
		Color3.fromRGB(170, 160, 130),
		Enum.Material.Fabric,
		"Glass"
	).Transparency =
		0.45
end

local function buildBoathouse(parent: Instance)
	local floorTop = BANK + 0.3
	local s = PartBuilder.Structure(parent, "lake_boathouse", "Boathouse", "Lake", floorTop, 45)
	local cf = BOATHOUSE * CFrame.new(0, floorTop, 0)
	-- Deep floor slab, so the lakeward side never floats
	PartBuilder.Solid(
		s.Model,
		"BoathouseFloor",
		Vector3.new(15, 4, 13),
		cf * CFrame.new(0, -2, 0),
		PLANK,
		Enum.Material.WoodPlanks
	)
	local wall = Color3.fromRGB(150, 68, 50)
	local quarter = CFrame.Angles(0, math.pi / 2, 0)
	local window = PartBuilder.Opening(0, 2.5, 3, 3)
	local back = cf * CFrame.new(0, 0, -5.5) * CFrame.Angles(0, math.pi, 0)
	local door = { PartBuilder.Opening(0, 4, 0, 7) }
	PartBuilder.Wall(s, back, 14, 9, 1, wall, Enum.Material.WoodPlanks, "Timber", 5, door)
	for _, side in { -1, 1 } do
		local origin = cf * CFrame.new(side * 6.5, 0, -0.5) * quarter
		PartBuilder.Wall(s, origin, 9, 9, 1, wall, Enum.Material.WoodPlanks, "Timber", 5, { window })
		PartBuilder.Window(s, origin, window, 1, PILE)
		PartBuilder.Post(s, cf * CFrame.new(side * 6.5, 0, 5), 9, 1, PILE)
		PartBuilder.Beam(s, cf * CFrame.new(side * 6.5, 9.3, -0.5) * quarter, 12, 0.6, 1, PILE)
	end
	PartBuilder.Beam(s, cf * CFrame.new(0, 9.3, 5), 12, 0.6, 1, PILE)
	PartBuilder.Beam(s, cf * CFrame.new(0, 9.3, -5.5), 12, 0.6, 1, PILE)
	PartBuilder.GableRoof(
		s,
		cf * CFrame.new(0, 9.6, -0.25),
		14,
		11.5,
		5,
		1,
		Color3.fromRGB(66, 82, 96),
		Enum.Material.Slate,
		wall,
		Enum.Material.WoodPlanks,
		"Timber"
	)
	PartBuilder.Barrel(s, cf * CFrame.new(-4.5, 0, -3.5))
	PartBuilder.Crate(s, cf * CFrame.new(4.5, 0, -3.5), 2.6)

	local deck = BOATHOUSE * CFrame.new(0, floorTop, 6.5)
	pier(s.Model, deck, 6, 30)
	for i, side in { -1, 1 } do
		bollard(s, deck * CFrame.new(side * 2.4, 0.9, 29))
		local lamp = PartBuilder.Structure(parent, "lake_lantern_" .. i, "Lake Lantern", "Lake", floorTop, 40)
		PartBuilder.LanternPost(lamp, deck * CFrame.new(side * 2.4, 0, 5), 7)
	end
end

-- centre is at water level below the middle of the bridge; the deck runs along its X axis
local function buildBridge(parent: Instance, id: string, centre: CFrame)
	local halfSpan, rise, width, segments = 22, 4, 10, 8
	local endTop = BANK + 0.3
	local s = PartBuilder.Structure(parent, id, "Arched Bridge", "Lake", endTop, 40)

	local function deckTop(u: number): number
		return endTop + rise * (1 - (u / halfSpan) ^ 2)
	end

	for i = 1, segments do
		local u0 = -halfSpan + (i - 1) * halfSpan * 2 / segments
		local u1 = u0 + halfSpan * 2 / segments
		local y0, y1 = deckTop(u0), deckTop(u1)
		local length = math.sqrt((u1 - u0) ^ 2 + (y1 - y0) ^ 2)
		local cf = centre
			* CFrame.new((u0 + u1) / 2, (y0 + y1) / 2, 0)
			* CFrame.Angles(0, 0, math.atan2(y1 - y0, u1 - u0))
		PartBuilder.Solid(
			s.Model,
			"BridgeDeck",
			Vector3.new(length + 0.1, 1, width),
			cf * CFrame.new(0, -0.5, 0),
			STONE,
			Enum.Material.Cobblestone
		)
		-- Parapet stones only break when hit
		for _, side in { -1, 1 } do
			for _, half in { -1, 1 } do
				PartBuilder.Loose(
					s,
					"ParapetStone",
					Vector3.new(length / 2, 1.8, 0.8),
					cf * CFrame.new(half * length / 4, 0.9, side * (width / 2 - 0.4)),
					STONE:Lerp(Color3.new(1, 1, 1), if half == side then 0.12 else 0),
					Enum.Material.Slate,
					"Stone"
				)
			end
		end
	end

	for _, u in { -11, 11 } do
		local underside = deckTop(u) - 1
		local height = underside + 9
		PartBuilder.Solid(
			s.Model,
			"BridgePier",
			Vector3.new(3, height, width - 1),
			centre * CFrame.new(u, underside - height / 2, 0),
			STONE:Lerp(Color3.new(0, 0, 0), 0.15),
			Enum.Material.Cobblestone
		)
		table.insert(obstacles, { CFrame = centre * CFrame.new(u, 0, 0), HalfX = 1.6, HalfZ = width / 2 })
	end

	-- Lanterns mark the four ends, just outside the parapets
	for i, u in { -halfSpan, halfSpan } do
		for j, side in { -1, 1 } do
			local cf = centre * CFrame.new(u, BANK, side * (width / 2 + 0.6))
			local lamp = PartBuilder.Structure(
				parent,
				string.format("%s_lantern_%d_%d", id, i, j),
				"Bridge Lantern",
				"Lake",
				BANK,
				40
			)
			PartBuilder.LanternPost(lamp, cf, 6)
		end
	end
end

function Waterfront.Build(parent: Instance)
	obstacles = {}
	buildDock(parent)
	buildBoathouse(parent)
	buildBridge(parent, "bridge_west", CFrame.new(205, 0, 130))
	-- Turned to cross the river's lower reach at right angles
	buildBridge(parent, "bridge_east", CFrame.new(314, 0, 122) * CFrame.Angles(0, -math.atan2(1, 2), 0))

	local boats = Instance.new("Folder")
	boats.Name = "Rowboats"
	boats.Parent = parent
	-- Boathouse boats lie either side of the pier with their bows towards the open lake
	BoatService.Start(boats, {
		{ Position = Vector3.new(-261, 0, 49), Yaw = 0 },
		{ Position = Vector3.new(-261, 0, 71), Yaw = math.pi },
		{ Position = BOATHOUSE * Vector3.new(-6, 0, 26), Yaw = BOATHOUSE_YAW + math.pi },
		{ Position = BOATHOUSE * Vector3.new(6, 0, 26), Yaw = BOATHOUSE_YAW + math.pi },
	}, obstacles)
end

return Waterfront
