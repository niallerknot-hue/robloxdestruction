--!strict
-- The north-east hills: a watchtower, a ruined abbey and a stone circle, each on a level spot in the terrain.
local PartBuilder = require(script.Parent.PartBuilder)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)

local Hills = {}

local ZONE = "Hills"
local STONE = Color3.fromRGB(134, 130, 120)
local DARK = Color3.fromRGB(100, 98, 94)
local MOSSY = Color3.fromRGB(122, 132, 102)
local IRON = Color3.fromRGB(45, 45, 50)

local function buildWatchtower(parent: Instance)
	local pad = TerrainGenerator.Pads.Watchtower
	local x, z = pad.X, pad.Z
	local base = TerrainGenerator.GetHeight(x, z) - 0.2
	local s = PartBuilder.Structure(parent, "hills_watchtower", "Watchtower", ZONE, base, 60)
	local size, thickness, height = 13, 1.5, 30
	local edge = size / 2 - thickness / 2
	local short = size - thickness * 2

	-- South (towards the village), north, east, west
	local origins = {
		CFrame.new(x, base, z + edge),
		CFrame.new(x, base, z - edge) * CFrame.Angles(0, math.pi, 0),
		CFrame.new(x + edge, base, z) * CFrame.Angles(0, math.pi / 2, 0),
		CFrame.new(x - edge, base, z) * CFrame.Angles(0, -math.pi / 2, 0),
	}
	for i, origin in origins do
		local length = if i <= 2 then size else short
		local openings = { PartBuilder.Opening(0, 1.2, 13, 4), PartBuilder.Opening(0, 1.2, 22, 4) }
		if i == 1 then
			table.insert(openings, PartBuilder.Opening(0, 4.5, 0, 8))
		end
		PartBuilder.Wall(
			s,
			origin,
			length,
			height,
			thickness,
			if i <= 2 then STONE else STONE:Lerp(DARK, 0.3),
			Enum.Material.Cobblestone,
			"Stone",
			5,
			openings
		)
		PartBuilder.Beam(
			s,
			origin * CFrame.new(0, height + 0.5, 0.4),
			length + (if i <= 2 then 1.6 else 0),
			1,
			thickness + 1,
			DARK,
			Enum.Material.Slate
		)
		PartBuilder.Merlons(
			s,
			origin * CFrame.new(0, height + 1, 0.8),
			length,
			1.2,
			STONE,
			Enum.Material.Cobblestone,
			"Stone"
		)
	end

	PartBuilder.Solid(
		s.Model,
		"TowerFloor",
		Vector3.new(short, 2, short),
		CFrame.new(x, base - 0.5, z),
		Color3.fromRGB(96, 92, 86),
		Enum.Material.Slate
	)

	-- A climbable ladder to a solid lookout floor, with a gap above the ladder
	local inside = short
	local deck = base + height
	local boards = Color3.fromRGB(110, 78, 48)
	local function floor(size_: Vector3, cf: CFrame)
		PartBuilder.Solid(s.Model, "Lookout", size_, cf, boards, Enum.Material.WoodPlanks)
	end
	local hole = 4 -- square opening above the ladder, against the north wall
	floor(Vector3.new(inside, 1, inside - hole), CFrame.new(x, deck - 0.5, z + hole / 2))
	for _, side in { -1, 1 } do
		local width = (inside - hole) / 2
		local offset = side * (hole + width) / 2
		floor(Vector3.new(width, 1, hole), CFrame.new(x + offset, deck - 0.5, z - inside / 2 + hole / 2))
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Size = Vector3.new(2, height, 2)
	ladder.CFrame = CFrame.new(x, base + height / 2, z - inside / 2 + 1)
	ladder.Anchored = true
	ladder.Color = Color3.fromRGB(88, 58, 36)
	ladder.Parent = s.Model

	-- Signal brazier, resting on the solid floor
	local function loose(name: string, size_: Vector3, y: number, color: Color3, material: Enum.Material)
		PartBuilder.Loose(s, name, size_, CFrame.new(x + 2, deck + y, z + 2), color, material, "Timber")
	end
	loose("BrazierStem", Vector3.new(1, 2.5, 1), 1.25, IRON, Enum.Material.Metal)
	loose("BrazierBowl", Vector3.new(3, 0.8, 3), 2.9, IRON, Enum.Material.Metal)
	loose("BeaconLantern", Vector3.new(2, 1.6, 2), 4.1, Color3.fromRGB(255, 140, 40), Enum.Material.Neon)
end

local function buildAbbey(parent: Instance)
	local pad = TerrainGenerator.Pads.Abbey
	local x, z = pad.X, pad.Z
	local floor = TerrainGenerator.GetHeight(x, z) + 0.3
	local s = PartBuilder.Structure(parent, "hills_abbey", "Ruined Abbey", ZONE, floor, 60)
	local quarter = CFrame.Angles(0, math.pi / 2, 0)
	PartBuilder.Solid(
		s.Model,
		"Flagstones",
		Vector3.new(36, 2, 20),
		CFrame.new(x, floor - 1, z),
		Color3.fromRGB(118, 116, 104),
		Enum.Material.Slate
	)

	local function wall(origin: CFrame, length: number, height: number, color: Color3, window: boolean)
		local openings = {}
		if window then
			table.insert(openings, PartBuilder.Opening(0, 2.4, 4, math.min(7, height - 6)))
		end
		PartBuilder.Wall(s, origin, length, height, 1.8, color, Enum.Material.Cobblestone, "Stone", 3.5, openings)
	end

	-- Side walls bay by bay, broken to different heights
	local north = { 15, 13, 8, 4, 10, 14 }
	local south = { 9, 4, 3, 12, 15, 11 }
	for bay = 1, 6 do
		local bx = x - 18 + (bay - 0.5) * 6
		for side, heights in { north, south } do
			local out = if side == 1 then -1 else 1
			local height = heights[bay]
			local color = if bay % 2 == 0 then STONE else MOSSY
			wall(CFrame.new(bx, floor, z + out * 9), 6, height, color, height >= 10)
			if height >= 8 and bay < 6 then
				PartBuilder.Piece(
					s,
					"Buttress",
					Vector3.new(1.6, height * 0.6, 1.8),
					CFrame.new(bx + 3, floor + height * 0.3, z + out * 10.6),
					DARK,
					Enum.Material.Cobblestone,
					"Stone"
				)
			end
		end
	end

	-- East end with a tall window and what is left of its gable
	local east = CFrame.new(x + 17.1, floor, z) * quarter
	PartBuilder.Wall(
		s,
		east,
		16.2,
		16,
		1.8,
		STONE,
		Enum.Material.Cobblestone,
		"Stone",
		3.5,
		{ PartBuilder.Opening(0, 6, 4, 9) }
	)
	for i, width in { 11, 6 } do
		PartBuilder.Piece(
			s,
			"Gable",
			Vector3.new(width, 2.2, 1.8),
			east * CFrame.new(-1, 16 + (i - 0.5) * 2.2, 0),
			MOSSY,
			Enum.Material.Cobblestone,
			"Stone"
		)
	end
	-- What remains either side of the west door
	for _, side in { -1, 1 } do
		wall(CFrame.new(x - 17.1, floor, z + side * 5.6) * quarter, 5, if side == 1 then 10 else 13, STONE, false)
	end

	-- Stumps and columns of the nave arcade
	for i, height in { 9, 5, 2, 7 } do
		for _, side in { -1, 1 } do
			local h = if side == 1 then height else 11 - height
			PartBuilder.Drum(
				s,
				"Column",
				1.8,
				h,
				CFrame.new(x - 11 + (i - 1) * 7, floor + h / 2, z + side * 4),
				STONE:Lerp(Color3.new(1, 1, 1), 0.12),
				Enum.Material.Marble,
				"Stone"
			)
		end
	end
	PartBuilder.Piece(
		s,
		"Altar",
		Vector3.new(2.5, 2.6, 6),
		CFrame.new(x + 13, floor + 1.3, z),
		Color3.fromRGB(176, 170, 150),
		Enum.Material.Marble,
		"Stone"
	)
	for i, spot in { { -5, -2, 30 }, { 3, 1, -50 }, { 8, -3, 70 }, { -13, 2, 10 } } do
		PartBuilder.Loose(
			s,
			"Rubble",
			Vector3.new(2.6, 1.2 + i % 2, 1.8),
			CFrame.new(x + spot[1], floor + 0.6, z + spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0),
			MOSSY,
			Enum.Material.Cobblestone,
			"Stone"
		)
	end
end

local function buildStoneCircle(parent: Instance)
	local pad = TerrainGenerator.Pads.StoneCircle
	local x, z = pad.X, pad.Z
	local base = TerrainGenerator.GetHeight(x, z) - 0.4
	local s = PartBuilder.Structure(parent, "hills_stone_circle", "Stone Circle", ZONE, base, 45)
	local radius, count = 13, 12
	local heights = { 9, 9, 7, 8, 8, 5, 9, 9, 6, 8, 8, 7 }
	local spots: { CFrame } = {}
	for i = 1, count do
		local cf = CFrame.new(x, base, z)
			* CFrame.Angles(0, (i - 1) * math.pi * 2 / count, 0)
			* CFrame.new(0, 0, radius)
		spots[i] = cf
		PartBuilder.Piece(
			s,
			"StandingStone",
			Vector3.new(3, heights[i], 1.8),
			cf * CFrame.new(0, heights[i] / 2, 0),
			if i % 3 == 0 then MOSSY else STONE,
			Enum.Material.Slate,
			"Stone"
		)
	end
	-- Lintels across the pairs of equal height
	for _, i in { 1, 4, 7, 10 } do
		local a, b = spots[i].Position, spots[i + 1].Position
		local middle = (a + b) / 2 + Vector3.new(0, heights[i] + 0.8, 0)
		local along = b - a
		PartBuilder.Piece(
			s,
			"Lintel",
			Vector3.new(along.Magnitude + 2.4, 1.6, 2),
			CFrame.new(middle) * CFrame.Angles(0, math.atan2(-along.Z, along.X), 0),
			DARK,
			Enum.Material.Slate,
			"Stone"
		)
	end
	PartBuilder.Piece(
		s,
		"AltarStone",
		Vector3.new(6, 2, 3.5),
		CFrame.new(x, base + 1, z),
		DARK,
		Enum.Material.Slate,
		"Stone"
	)
end

function Hills.Build(parent: Instance)
	buildWatchtower(parent)
	buildAbbey(parent)
	buildStoneCircle(parent)
end

return Hills
