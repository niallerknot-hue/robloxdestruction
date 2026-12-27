--!strict
-- The Siege Yard beside the castle road: a palisade with a wide gate, a smith's workshop, ammunition, banners and
-- practice targets. The middle of the yard is left clear for siege engines.
local PartBuilder = require(script.Parent.PartBuilder)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)

local SiegeYard = {}

local ZONE = "Village" -- the yard lies between the zones, so it counts with the village it serves
local LOG_SPACING = 2.5
local LOG_WIDTH = 2.3
local LOG_HEIGHT = 7
local LOG_SINK = 1.5 -- how far each log is driven into the ground
local TARGET_X = -24 -- practice targets line the downhill end, about 50 studs from the far end of the yard

local LOG = Color3.fromRGB(112, 78, 48)
local TIMBER = Color3.fromRGB(86, 58, 36)
local PLANK = Color3.fromRGB(148, 108, 66)
local IRON = Color3.fromRGB(52, 52, 58)
local STONE = Color3.fromRGB(128, 122, 112)
local CRIMSON = Color3.fromRGB(160, 30, 38)
local GOLD = Color3.fromRGB(214, 170, 60)

local QUARTER = CFrame.Angles(0, math.pi / 2, 0)

local yard = TerrainGenerator.Yard
-- Local X runs uphill along the road, local +Z away from it, and y = 0 is the levelled ground
local BASE = CFrame.new(yard.X, yard.Height, yard.Z) * CFrame.Angles(0, yard.Yaw, 0)

local function at(x: number, y: number, z: number): CFrame
	return BASE * CFrame.new(x, y, z)
end

local function structure(parent: Instance, id: string, name: string, respawnTime: number?): PartBuilder.Structure
	return PartBuilder.Structure(parent, "yard_" .. id, name, ZONE, yard.Height, respawnTime or 40)
end

-- A run of sharpened logs from one yard position to another
local function palisade(parent: Instance, id: string, from: Vector2, to: Vector2)
	local s = structure(parent, id, "Palisade")
	local along = to - from
	local count = math.max(1, math.floor(along.Magnitude / LOG_SPACING + 0.5))
	for i = 1, count do
		local spot = from + along * ((i - 0.5) / count)
		local height = LOG_HEIGHT + (i % 2) * 0.7
		-- The ground eases towards the road at two corners, so each log stands on its own patch of it
		local position = at(spot.X, 0, spot.Y).Position
		local ground = TerrainGenerator.GetHeight(position.X, position.Z) - yard.Height
		PartBuilder.Rooted(
			s,
			"PalisadeLog",
			Vector3.new(height + LOG_SINK, LOG_WIDTH, LOG_WIDTH),
			at(spot.X, ground + (height - LOG_SINK) / 2, spot.Y) * CFrame.Angles(0, 0, math.pi / 2),
			LOG:Lerp(TIMBER, (i % 3) / 3),
			Enum.Material.Wood,
			"Timber",
			Enum.PartType.Cylinder
		)
	end
end

local function banner(s: PartBuilder.Structure, cf: CFrame)
	PartBuilder.Piece(s, "Banner", Vector3.new(2.6, 5, 0.25), cf, CRIMSON, Enum.Material.Fabric, "Timber")
	PartBuilder.Piece(
		s,
		"BannerDevice",
		Vector3.new(1.3, 1.3, 0.35),
		cf * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.pi / 4),
		GOLD,
		Enum.Material.Fabric,
		"Timber"
	)
end

local function buildEnclosure(parent: Instance)
	local x, z, gate = yard.HalfX, yard.HalfZ, yard.GateHalf
	palisade(parent, "fence_road_west", Vector2.new(-x, -z), Vector2.new(-gate - 2, -z))
	palisade(parent, "fence_road_east", Vector2.new(gate + 2, -z), Vector2.new(x, -z))
	palisade(parent, "fence_back", Vector2.new(-x, z), Vector2.new(x, z))
	palisade(parent, "fence_west", Vector2.new(-x, -z + 1.2), Vector2.new(-x, z - 1.2))
	palisade(parent, "fence_east", Vector2.new(x, -z + 1.2), Vector2.new(x, z - 1.2))

	-- The gateway has no lintel, so the tallest engine can pass
	for i, side in { -1, 1 } do
		local s = structure(parent, "gate_" .. i, "Yard Gate")
		local postX = side * (gate + 1)
		PartBuilder.Post(s, at(postX, 0, -z), 12, 2, TIMBER)
		PartBuilder.Piece(
			s,
			"PostCap",
			Vector3.new(2.6, 0.8, 2.6),
			at(postX, 12.4, -z),
			IRON,
			Enum.Material.Metal,
			"Stone"
		)
		banner(s, at(postX, 8.5, -z - 1.15))
		-- The gate leaf, swung right back into the yard
		PartBuilder.Wall(
			s,
			at(side * (gate + 0.6), 0, -z + 6.5) * QUARTER,
			10,
			6.5,
			0.6,
			PLANK,
			Enum.Material.WoodPlanks,
			"Timber",
			3.5
		)
		PartBuilder.LanternPost(structure(parent, "lantern_" .. i, "Yard Lantern"), at(side * (gate + 4), 0, -z + 3), 7)
	end

	for i, side in { -1, 1 } do
		local s = structure(parent, "banner_" .. i, "Yard Banner")
		PartBuilder.Post(s, at(side * (x - 3), 0, z - 3), 14, 0.6, TIMBER)
		banner(s, at(side * (x - 3) - side * 1.6, 11, z - 3))
	end
end

-- The sign stands outside the palisade, between it and the road, on whatever height the verge has there
local function buildSign(parent: Instance)
	local spot = at(20, 0, -yard.HalfZ - 3.5)
	local ground = TerrainGenerator.GetHeight(spot.Position.X, spot.Position.Z)
	local cf = spot + Vector3.new(0, ground - yard.Height, 0)
	local s = PartBuilder.Structure(parent, "yard_sign", "Yard Sign", ZONE, ground, 40)
	for _, x in { -3.2, 3.2 } do
		PartBuilder.Post(s, cf * CFrame.new(x, 0, 0), 6.4, 0.6, TIMBER)
	end
	local board = PartBuilder.Piece(
		s,
		"SignBoard",
		Vector3.new(7.4, 2.8, 0.5),
		cf * CFrame.new(0, 4.6, -0.45),
		PLANK,
		Enum.Material.WoodPlanks,
		"Timber"
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.Antique
	label.Text = "SIEGE YARD"
	label.TextColor3 = Color3.fromRGB(40, 24, 14)
	label.TextScaled = true
	label.Parent = gui
end

local function buildWorkshop(parent: Instance)
	local s = structure(parent, "workshop", "Siege Workshop", 50)
	local x, z = 2, yard.HalfZ - 6
	for _, dx in { -7, 0, 7 } do
		PartBuilder.Post(s, at(x + dx, 0, z - 4), 8, 0.9, TIMBER)
	end
	PartBuilder.Wall(s, at(x, 0, z + 3.5), 15, 8.8, 0.8, PLANK, Enum.Material.WoodPlanks, "Timber", 4)
	for _, dz in { -4, 3.5 } do
		PartBuilder.Beam(s, at(x, if dz < 0 then 8.3 else 9.1, z + dz), 15, 0.6, 0.9, TIMBER)
	end
	PartBuilder.Panel(
		s,
		at(x, 9.5, z - 0.4) * CFrame.Angles(-math.rad(6), 0, 0),
		Vector3.new(16, 0.6, 10),
		Color3.fromRGB(96, 62, 48),
		Enum.Material.Slate,
		"Roof",
		5.5
	)

	-- Forge, with its chimney up through the roof
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, kind: string)
		PartBuilder.Loose(s, name, size, cf, color, material, kind)
	end
	local brick = Color3.fromRGB(140, 70, 58)
	piece("ForgeHearth", Vector3.new(3.6, 2.6, 3.2), at(x + 4.8, 1.3, z + 1.3), brick, Enum.Material.Brick, "Stone")
	piece(
		"ForgeEmbers",
		Vector3.new(2.6, 0.4, 2.2),
		at(x + 4.8, 2.8, z + 1.1),
		Color3.fromRGB(255, 120, 30),
		Enum.Material.Neon,
		"Glass"
	)
	for i = 0, 2 do
		PartBuilder.Piece(
			s,
			"ForgeChimney",
			Vector3.new(1.6, 3.8, 1.4),
			at(x + 4.8, 1.9 + i * 3.8, z + 2.4),
			brick,
			Enum.Material.Brick,
			"Stone"
		)
	end
	piece("AnvilBase", Vector3.new(1.2, 1.6, 1.4), at(x + 0.8, 0.8, z - 0.5), IRON, Enum.Material.Metal, "Stone")
	piece("Anvil", Vector3.new(2.8, 0.9, 1.2), at(x + 0.8, 2.05, z - 0.5), IRON, Enum.Material.Metal, "Stone")
	piece("Workbench", Vector3.new(5, 2.4, 1.8), at(x - 4, 1.2, z + 2), PLANK, Enum.Material.WoodPlanks, "Timber")
	piece("Toolbox", Vector3.new(1.8, 0.8, 1), at(x - 5, 2.8, z + 2), TIMBER, Enum.Material.Wood, "Timber")
	piece("SpareWheel", Vector3.new(0.6, 3.4, 3.4), at(x - 6.6, 1.7, z - 0.5), TIMBER, Enum.Material.Wood, "Timber")
	PartBuilder.Barrel(s, at(x + 2.6, 0, z - 2.4))
end

local function buildAmmunition(parent: Instance)
	-- A pyramid of boulders
	local boulders = structure(parent, "boulders", "Boulder Stack")
	local size = 2.6
	local x, z = 19, yard.HalfZ - 6
	for level = 0, 2 do
		local side = 3 - level
		for i = 1, side do
			for j = 1, side do
				local offset = Vector3.new(i - (side + 1) / 2, 0, j - (side + 1) / 2) * size
				PartBuilder.Piece(
					boulders,
					"Boulder",
					Vector3.new(size, size, size),
					at(x + offset.X, size / 2 + level * size * 0.75, z + offset.Z),
					STONE:Lerp(IRON, ((i + j + level) % 3) * 0.12),
					Enum.Material.Slate,
					"Stone",
					Enum.PartType.Ball
				)
			end
		end
	end

	-- A rack of ballista bolts, points towards the yard
	local rack = structure(parent, "bolts", "Bolt Rack")
	local rackX, rackZ = -11, yard.HalfZ - 4
	for _, dx in { -2.8, 2.8 } do
		PartBuilder.Post(rack, at(rackX + dx, 0, rackZ), 2.4, 0.6, TIMBER)
	end
	PartBuilder.Beam(rack, at(rackX, 2.7, rackZ), 6.6, 0.6, 0.8, TIMBER)
	for i = -2, 2 do
		local bx = rackX + i * 1.2
		PartBuilder.Piece(
			rack,
			"Bolt",
			Vector3.new(0.35, 0.35, 5),
			at(bx, 3.2, rackZ),
			PLANK,
			Enum.Material.Wood,
			"Timber"
		)
		PartBuilder.Piece(
			rack,
			"BoltHead",
			Vector3.new(0.6, 0.6, 1),
			at(bx, 3.3, rackZ - 3),
			IRON,
			Enum.Material.Metal,
			"Timber"
		)
	end
end

local function buildTargets(parent: Instance)
	local walls = {
		{ Z = -16, Name = "Timber Target", Color = PLANK, Material = Enum.Material.WoodPlanks, Type = "Timber" },
		{
			Z = -3,
			Name = "Brick Target",
			Color = Color3.fromRGB(150, 82, 66),
			Material = Enum.Material.Brick,
			Type = "Stone",
		},
		{ Z = 10, Name = "Stone Target", Color = STONE, Material = Enum.Material.Cobblestone, Type = "CastleStone" },
	}
	for i, wall in walls do
		local s = structure(parent, "target_" .. i, wall.Name, 20)
		local origin = at(TARGET_X, -0.4, wall.Z) * QUARTER
		PartBuilder.Wall(s, origin, 11, 9, 2, wall.Color, wall.Material, wall.Type, 3)
		-- A painted mark to aim at, on the face towards the yard
		PartBuilder.Piece(
			s,
			"TargetMark",
			Vector3.new(3, 3, 0.2),
			origin * CFrame.new(0, 5, 1.1),
			CRIMSON,
			Enum.Material.Fabric,
			"Glass"
		)
	end

	-- A wooden tower: two stages of posts, plank decks, braces and a roof
	local s = structure(parent, "tower", "Practice Tower", 30)
	local x, z, half = TARGET_X, yard.HalfZ - 5, 2.6
	for stage = 0, 1 do
		local y = stage * 8
		for _, dx in { -half, half } do
			for _, dz in { -half, half } do
				PartBuilder.Post(s, at(x + dx, y, z + dz), 7.4, 0.9, TIMBER)
			end
		end
		PartBuilder.Panel(
			s,
			at(x, y + 7.7, z),
			Vector3.new(half * 2 + 1.4, 0.6, half * 2 + 1.4),
			PLANK,
			Enum.Material.WoodPlanks,
			"Timber",
			3.5
		)
		-- Cross braces on the face towards the yard
		for _, lean in { -1, 1 } do
			PartBuilder.Piece(
				s,
				"Brace",
				Vector3.new(0.35, 8.4, 0.35),
				at(x + half + 0.3, y + 3.7, z) * CFrame.Angles(lean * math.rad(34), 0, 0),
				TIMBER,
				Enum.Material.Wood,
				"Timber"
			)
		end
	end
	for _, side in { -1, 1 } do
		PartBuilder.Beam(s, at(x, 17.6, z + side * half), half * 2 + 1, 0.5, 0.5, TIMBER)
		PartBuilder.Beam(s, at(x + side * half, 17.6, z) * QUARTER, half * 2 - 0.6, 0.5, 0.5, TIMBER)
		for _, dz in { -half, half } do
			PartBuilder.Post(s, at(x + side * half, 16, z + dz), 5, 0.5, TIMBER)
		end
	end
	for i, width in { 7.4, 5, 2.6 } do
		PartBuilder.Piece(
			s,
			"TowerRoof",
			Vector3.new(width, 1.2, width),
			at(x, 21 + (i - 0.5) * 1.2, z),
			CRIMSON:Lerp(TIMBER, 0.4),
			Enum.Material.WoodPlanks,
			"Roof"
		)
	end
end

function SiegeYard.Build(parent: Instance)
	buildEnclosure(parent)
	buildSign(parent)
	buildWorkshop(parent)
	buildAmmunition(parent)
	buildTargets(parent)
end

return SiegeYard
