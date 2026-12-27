--!strict
-- Kingsgate Market: the square, its stalls and cross, the guildhall and timber-framed houses on the plateau.
local PartBuilder = require(script.Parent.PartBuilder)

local MarketTown = {}

local ZONE = "Market"
local PAVING_TOP = 35.2 -- the plateau ground is at 35
local PLINTH_TOP = 35.3
local SQUARE_X, SQUARE_Z = 405, -4

local OAK = Color3.fromRGB(82, 54, 34)
local STONE = Color3.fromRGB(150, 144, 134)
local GOLD = Color3.fromRGB(214, 170, 60)

local PLASTERS = {
	Color3.fromRGB(238, 230, 208),
	Color3.fromRGB(226, 190, 140),
	Color3.fromRGB(206, 158, 140),
	Color3.fromRGB(186, 200, 176),
	Color3.fromRGB(230, 208, 150),
	Color3.fromRGB(198, 208, 218),
}
local ROOF_COLORS = {
	Color3.fromRGB(140, 66, 50),
	Color3.fromRGB(70, 74, 88),
	Color3.fromRGB(162, 126, 68),
	Color3.fromRGB(108, 72, 52),
}
local ROOF_MATERIALS = { Enum.Material.Slate, Enum.Material.Slate, Enum.Material.Grass, Enum.Material.WoodPlanks }

-- x, z and the yaw (degrees) that turns the front door towards the square or street
local HOUSES = {
	{ 374, -31, 90 },
	{ 373, -13, 90 },
	{ 400, 24, 180 },
	{ 416, 24, 180 },
	{ 437, -15, -90 },
	{ 437, 4, -90 },
	{ 398, -101, 0 },
	{ 416, -103, 0 },
	{ 433, -106, 0 },
}

local function plinth(model: Instance, cf: CFrame, width: number, depth: number)
	PartBuilder.Solid(
		model,
		"Plinth",
		Vector3.new(width, 0.6, depth),
		cf * CFrame.new(0, -0.3, 0),
		Color3.fromRGB(112, 106, 98),
		Enum.Material.Cobblestone
	)
end

local FLOOR_LIFT = 0.25 -- plank floor above the plinth

local function plankFloor(model: Instance, cf: CFrame, width: number, depth: number)
	PartBuilder.Solid(
		model,
		"PlankFloor",
		Vector3.new(width, 0.4, depth),
		cf * CFrame.new(0, FLOOR_LIFT - 0.2, 0),
		Color3.fromRGB(128, 92, 58),
		Enum.Material.WoodPlanks
	)
end

-- A piece of furniture standing on a plank floor. It only breaks when hit.
local function furnish(s: PartBuilder.Structure, cf: CFrame, name: string, size: Vector3, at: Vector2, color: Color3)
	PartBuilder.Loose(
		s,
		name,
		size,
		cf * CFrame.new(at.X, FLOOR_LIFT + size.Y / 2, at.Y),
		color,
		Enum.Material.WoodPlanks,
		"Timber"
	)
end

local BLANKETS = { Color3.fromRGB(160, 48, 44), Color3.fromRGB(56, 90, 150), Color3.fromRGB(78, 128, 70) }
local CHEST = Color3.fromRGB(150, 105, 55)

local function buildHouses(parent: Instance)
	for i, spot in HOUSES do
		local s = PartBuilder.Structure(parent, "market_house_" .. i, "Market House", ZONE, PLINTH_TOP, 45)
		local cf = CFrame.new(spot[1], PLINTH_TOP, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0)
		local roofIndex = (i - 1) % #ROOF_COLORS + 1
		local roof = ROOF_COLORS[roofIndex]
		plinth(s.Model, cf, 14, 11)
		PartBuilder.House(s, cf, {
			Width = 13,
			Depth = 10,
			Storeys = 2,
			StoreyHeight = 8,
			RoofRise = 5 + (i % 3) * 0.8,
			Wall = PLASTERS[(i - 1) % #PLASTERS + 1],
			Frame = OAK,
			Roof = roof,
			RoofMaterial = ROOF_MATERIALS[roofIndex],
			Chimney = i % 3 ~= 0,
		})
		plankFloor(s.Model, cf, 11, 8)
		furnish(s, cf, "Bed", Vector3.new(3, 1.4, 4.4), Vector2.new(-3.8, -1.6), BLANKETS[(i - 1) % #BLANKETS + 1])
		furnish(s, cf, "Table", Vector3.new(3, 2.2, 2), Vector2.new(2.6, -1), OAK)
		furnish(s, cf, "Stool", Vector3.new(1.2, 1.4, 1.2), Vector2.new(2.6, 1.2), OAK)
		furnish(s, cf, "Shelf", Vector3.new(3, 4, 0.9), Vector2.new(2, -3.5), Color3.fromRGB(120, 82, 48))
		furnish(s, cf, "Chest", Vector3.new(2.4, 1.6, 1.4), Vector2.new(-4, 3), CHEST)
		-- A hanging shop sign on every other house
		if i % 2 == 1 then
			PartBuilder.Beam(s, cf * CFrame.new(4, 7.4, 5.8), 0.3, 0.3, 1.8, OAK)
			PartBuilder.Piece(
				s,
				"ShopSign",
				Vector3.new(0.25, 1.8, 1.6),
				cf * CFrame.new(4, 6.35, 5.9),
				roof,
				Enum.Material.WoodPlanks,
				"Timber"
			)
		end
	end
end

local function buildGuildhall(parent: Instance)
	local s = PartBuilder.Structure(parent, "market_guildhall", "Guildhall", ZONE, PLINTH_TOP, 60)
	local cf = CFrame.new(405, PLINTH_TOP, -43)
	local roof = Color3.fromRGB(56, 82, 84)
	plinth(s.Model, cf, 26, 13)
	PartBuilder.House(s, cf, {
		Width = 24,
		Depth = 12,
		Storeys = 2,
		StoreyHeight = 10,
		RoofRise = 8,
		Wall = Color3.fromRGB(232, 218, 182),
		Frame = Color3.fromRGB(62, 38, 26),
		Roof = roof,
		RoofMaterial = Enum.Material.Slate,
		Chimney = true,
	})
	plankFloor(s.Model, cf, 22, 10)
	furnish(s, cf, "CouncilTable", Vector3.new(10, 2.4, 3), Vector2.new(0, -1), OAK)
	for _, side in { -1, 1 } do
		furnish(s, cf, "Bench", Vector3.new(9, 1.4, 1.1), Vector2.new(0, -1 + side * 2.4), OAK)
	end
	furnish(s, cf, "Chest", Vector3.new(3, 2, 1.8), Vector2.new(-9, -3.6), CHEST)
	-- Bell turret astride the ridge (two storeys, two timber rings, then the roof rise)
	local top = CFrame.new(405, PLINTH_TOP + 21.2 + 8, -43)
	for _, dx in { -1.6, 1.6 } do
		for _, dz in { -0.6, 0.6 } do
			PartBuilder.Post(s, top * CFrame.new(dx, 0, dz), 4.4, 0.5, OAK)
		end
	end
	PartBuilder.Beam(s, top * CFrame.new(0, 4.5, 0), 3.8, 0.4, 2, OAK)
	PartBuilder.Piece(
		s,
		"Bell",
		Vector3.new(1.6, 2, 1.6),
		top * CFrame.new(0, 3.3, 0),
		GOLD,
		Enum.Material.Metal,
		"Stone"
	)
	for i, width in { 5, 3.4, 1.8 } do
		PartBuilder.Piece(
			s,
			"TurretRoof",
			Vector3.new(width, 1.3, width),
			top * CFrame.new(0, 4.7 + (i - 0.5) * 1.3, 0),
			roof,
			Enum.Material.Slate,
			"Roof"
		)
	end
end

local AWNINGS = {
	Color3.fromRGB(178, 40, 40),
	Color3.fromRGB(42, 82, 158),
	Color3.fromRGB(46, 122, 66),
	Color3.fromRGB(218, 172, 40),
	Color3.fromRGB(122, 58, 138),
	Color3.fromRGB(212, 104, 36),
	Color3.fromRGB(32, 128, 132),
}
local GOODS_COLORS = {
	Color3.fromRGB(190, 45, 35),
	Color3.fromRGB(205, 140, 70),
	Color3.fromRGB(96, 150, 52),
	Color3.fromRGB(150, 90, 60),
	Color3.fromRGB(235, 200, 70),
}
local GOODS_SHAPES =
	{ Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Block }

local function buildStall(s: PartBuilder.Structure, cf: CFrame, index: number)
	local colour = AWNINGS[(index - 1) % #AWNINGS + 1]
	for _, x in { -2.8, 2.8 } do
		PartBuilder.Post(s, cf * CFrame.new(x, 0, 1.6), 6.2, 0.45, OAK)
		PartBuilder.Post(s, cf * CFrame.new(x, 0, -1.6), 7.2, 0.45, OAK)
	end
	PartBuilder.Piece(
		s,
		"Counter",
		Vector3.new(6, 0.5, 2.4),
		cf * CFrame.new(0, 2.8, 0.9),
		Color3.fromRGB(140, 98, 60),
		Enum.Material.WoodPlanks,
		"Timber"
	)
	-- Sloping down towards the customer
	local roof = cf * CFrame.new(0, 6.75, 0) * CFrame.Angles(math.atan(1 / 3.2), 0, 0)
	for i = -1, 1 do
		PartBuilder.Piece(
			s,
			"Awning",
			Vector3.new(2.3, 0.3, 4.6),
			roof * CFrame.new(i * 2.3, 0, 0),
			if i == 0 then Color3.fromRGB(235, 228, 208) else colour,
			Enum.Material.Fabric,
			"Glass"
		)
	end
	for i = -1, 1 do
		local goods = (index + i) % #GOODS_COLORS + 1
		PartBuilder.Piece(
			s,
			"Goods",
			Vector3.new(1.3, 1.2, 1.3),
			cf * CFrame.new(i * 1.8, 3.6, 0.9),
			GOODS_COLORS[goods],
			Enum.Material.SmoothPlastic,
			"Glass",
			GOODS_SHAPES[goods]
		)
	end
end

local function buildCart(s: PartBuilder.Structure, cf: CFrame, load: Color3)
	local wood = Color3.fromRGB(128, 86, 48)
	for _, x in { -1.9, 1.9 } do
		for _, z in { -1.5, 1.5 } do
			PartBuilder.Piece(
				s,
				"CartWheel",
				Vector3.new(0.45, 2.2, 2.2),
				cf * CFrame.new(x, 1.1, z),
				OAK,
				Enum.Material.Wood,
				"Timber",
				Enum.PartType.Cylinder
			)
		end
		PartBuilder.Piece(
			s,
			"CartSide",
			Vector3.new(0.3, 1.2, 5),
			cf * CFrame.new(x * 0.85, 2.6, 0),
			wood,
			Enum.Material.WoodPlanks,
			"Timber"
		)
	end
	PartBuilder.Piece(
		s,
		"CartBed",
		Vector3.new(3.4, 0.5, 5),
		cf * CFrame.new(0, 1.75, 0),
		wood,
		Enum.Material.WoodPlanks,
		"Timber"
	)
	PartBuilder.Piece(
		s,
		"CartLoad",
		Vector3.new(2.6, 1.6, 3.4),
		cf * CFrame.new(0, 2.8, 0),
		load,
		Enum.Material.Grass,
		"Glass"
	)
end

local function buildSquare(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "MarketSquare"
	folder.Parent = parent
	PartBuilder.Solid(
		folder,
		"Paving",
		Vector3.new(44, 1.2, 40),
		CFrame.new(SQUARE_X, PAVING_TOP - 0.6, SQUARE_Z),
		Color3.fromRGB(138, 128, 112),
		Enum.Material.Cobblestone
	)

	-- Each stall, lantern and cart regenerates on its own, so shoppers don't block them all
	local function structure(id: string, name: string): PartBuilder.Structure
		return PartBuilder.Structure(folder, id, name, ZONE, PAVING_TOP, 30)
	end

	-- The north-east of the square is left open, so siege engines can drive in from the castle road
	local spots = {
		{ 388.5, -18 },
		{ 395.7, -19 },
		{ 402.9, -19 },
		{ 388, 4 },
		{ 390, 10 },
		{ 400, 10.5 },
		{ 410, 10.5 },
		{ 420, 10 },
		{ 388, -4 },
		{ 422, -4 },
	}
	for i, spot in spots do
		-- Each stall's counter faces the market cross
		local yaw = 0
		if math.abs(spot[2] - SQUARE_Z) <= 8 then
			yaw = if spot[1] < SQUARE_X then 90 else -90
		elseif spot[2] > SQUARE_Z then
			yaw = 180
		end
		local cf = CFrame.new(spot[1], PAVING_TOP, spot[2]) * CFrame.Angles(0, math.rad(yaw), 0)
		buildStall(structure("market_stall_" .. i, "Market Stall"), cf, i)
	end

	-- Market cross on three solid steps
	for i, size in { 7, 5, 3 } do
		PartBuilder.Solid(
			folder,
			"CrossStep",
			Vector3.new(size, 0.8, size),
			CFrame.new(SQUARE_X, PAVING_TOP + (i - 0.5) * 0.8, SQUARE_Z),
			STONE,
			Enum.Material.Slate
		)
	end
	local top = PAVING_TOP + 2.4
	local cross = PartBuilder.Structure(folder, "market_cross", "Market Cross", ZONE, top, 30)
	local centre = CFrame.new(SQUARE_X, top, SQUARE_Z)
	PartBuilder.Post(cross, centre, 11, 1.1, STONE, Enum.Material.Marble)
	PartBuilder.Beam(cross, centre * CFrame.new(0, 9.4, 0), 4.2, 0.9, 0.9, STONE, Enum.Material.Marble)
	PartBuilder.Piece(
		cross,
		"CrossCrown",
		Vector3.new(1.8, 1.8, 1.8),
		centre * CFrame.new(0, 11.8, 0),
		GOLD,
		Enum.Material.Metal,
		"Stone",
		Enum.PartType.Ball
	)

	for i, x in { 384.5, 425.5 } do
		for j, z in { -22, -8.5, 14 } do
			local lamp = structure(string.format("market_lantern_%d_%d", i, j), "Market Lantern")
			PartBuilder.LanternPost(lamp, CFrame.new(x, PAVING_TOP, z), 8)
		end
	end
	for i, spot in { { 395, -11, 95 }, { 414, 3, -15 }, { 398, 3, 95 } } do
		local cf = CFrame.new(spot[1], PAVING_TOP, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0)
		local load = if i == 2 then Color3.fromRGB(180, 160, 120) else Color3.fromRGB(212, 176, 80)
		buildCart(structure("market_cart_" .. i, "Market Cart"), cf, load)
	end
end

function MarketTown.Build(parent: Instance)
	buildSquare(parent)
	buildGuildhall(parent)
	buildHouses(parent)
end

return MarketTown
