--!strict
-- The small things that make the lanes look lived in: stalls, carts, barrels, washing and lamps.
local Builder = require(script.Parent.Builder)
local PartBuilder = require(script.Parent.Parent.World.PartBuilder)

local Details = {}

local WOOD = Color3.fromRGB(96, 62, 36)
local DARK = Color3.fromRGB(56, 38, 24)
local LINEN = Color3.fromRGB(232, 226, 210)
local CLOTHS = {
	Color3.fromRGB(170, 52, 48),
	Color3.fromRGB(62, 100, 150),
	Color3.fromRGB(214, 168, 60),
	Color3.fromRGB(80, 130, 78),
}
local GOODS = {
	Color3.fromRGB(190, 60, 45),
	Color3.fromRGB(215, 150, 50),
	Color3.fromRGB(110, 150, 60),
}

-- { x, z, yaw, height of the ground there }. The west of the square's north side stays open: the leaderboard is there.
local STALLS = {
	{ -20, -5, 90, 1 },
	{ -19, 10, 90, 1 },
	{ 15, 12, -60, 1 },
	{ -33, 93, 0, 0 },
	{ -45, 3, 10, 0 },
	{ -33, 4, -8, 0 },
}
local CARTS = { { -63, 3, 70, 0 }, { 16, -15, 15, 1 }, { -33, 101, 95, 0 } }
-- { x, z, height of the ground there }
local BARRELS = {
	{ -71, -2, 0 },
	{ -69, -0.5, 0 },
	{ -59, 9, 0 },
	{ 74.5, -29, 0 },
	{ -38.8, 62, 0 },
	{ -26, 90, 0 },
	{ 109, 30, 0 },
	{ 109, 33, 0 },
	{ 22, -22, 1 },
}
-- Posts stand against walls and in corners, so lanes keep their width
local LAMPS = { { -71.5, 43 }, { 12.5, 42 }, { 26.5, 27 }, { -40, 74 }, { 109, 63 }, { 109, -18 }, { 11.5, 100 } }
-- Washing across the yards: { x1, z1, x2, z2 }
local LINES = { { -40, 101, -28, 101 }, { -39, 89, -28, 89 }, { -70, 1, -58, 1 } }
local function piece(
	site: Builder.Site,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
)
	local options: Builder.PartOptions = { health = 35, reward = 5, structural = true }
	Builder.Part(site, name, size, cf, color, material, options)
end

local function stall(site: Builder.Site, at: CFrame, cloth: Color3)
	local planks = Enum.Material.WoodPlanks
	for _, x in { -3, 3 } do
		for _, z in { -1.6, 1.6 } do
			piece(site, "StallPost", Vector3.new(0.4, 6, 0.4), at * CFrame.new(x, 3, z), DARK, Enum.Material.Wood)
		end
	end
	piece(site, "StallCounter", Vector3.new(6, 0.4, 2.8), at * CFrame.new(0, 3, 0), WOOD, planks)
	-- The counter rests on the end posts' sides
	for _, x in { -3, 3 } do
		piece(site, "StallRail", Vector3.new(0.3, 0.3, 3.2), at * CFrame.new(x, 3, 0), DARK, Enum.Material.Wood)
	end
	piece(site, "StallAwning", Vector3.new(7, 0.3, 4.4), at * CFrame.new(0, 6.15, 0), cloth, Enum.Material.Fabric)
	for i = -1, 1 do
		local goods = GOODS[i + 2]
		piece(site, "Goods", Vector3.new(1.4, 0.8, 1.6), at * CFrame.new(i * 1.7, 3.6, 0), goods, Enum.Material.Sand)
	end
end

local function cart(site: Builder.Site, at: CFrame)
	local planks = Enum.Material.WoodPlanks
	piece(site, "CartBed", Vector3.new(3.6, 0.5, 6), at * CFrame.new(0, 2, 0), WOOD, planks)
	for _, side in { -1, 1 } do
		piece(site, "CartSide", Vector3.new(0.3, 1.4, 6), at * CFrame.new(side * 1.65, 2.95, 0), WOOD, planks)
		for _, z in { -1.8, 1.8 } do
			local wheel = at * CFrame.new(side * 2.05, 1.2, z)
			local options = { health = 30, reward = 8, structural = true, shape = Enum.PartType.Cylinder }
			Builder.Part(site, "CartWheel", Vector3.new(0.5, 2.4, 2.4), wheel, DARK, Enum.Material.Wood, options)
		end
		local shaft = at * CFrame.new(side * 1.5, 1.9, 4.6)
		piece(site, "CartShaft", Vector3.new(0.3, 0.3, 3.4), shaft, DARK, Enum.Material.Wood)
	end
	local hay = Color3.fromRGB(214, 180, 82)
	piece(site, "Hay", Vector3.new(2.9, 1.6, 4.4), at * CFrame.new(0, 3.05, -0.4), hay, Enum.Material.Fabric)
end

local function washing(site: Builder.Site, run: { number }, offset: number)
	local from, to = Vector3.new(run[1], 0, run[2]), Vector3.new(run[3], 0, run[4])
	local along = to - from
	local turn = CFrame.Angles(0, math.atan2(-along.Z, along.X), 0)
	for _, spot in { from, to } do
		piece(
			site,
			"LinePost",
			Vector3.new(0.4, 8, 0.4),
			CFrame.new(spot) * CFrame.new(0, 4, 0),
			WOOD,
			Enum.Material.Wood
		)
	end
	local middle = CFrame.new((from + to) / 2) * turn
	local line = middle * CFrame.new(0, 7.8, 0)
	piece(site, "Line", Vector3.new(along.Magnitude, 0.15, 0.15), line, LINEN, Enum.Material.Fabric)
	for i = -1, 1 do
		local color = if i == 0 then LINEN else CLOTHS[(offset + i) % #CLOTHS + 1]
		local cloth = middle * CFrame.new(i * along.Magnitude / 4, 6.8, 0)
		piece(site, "Washing", Vector3.new(2, 2, 0.15), cloth, color, Enum.Material.Fabric)
	end
end

function Details.Build(parent: Instance)
	local function group(id: string, name: string): Builder.Site
		return Builder.NewSite(parent, CFrame.identity, id, name, 30, 0)
	end
	local function at(x: number, y: number, z: number, yaw: number): CFrame
		return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw), 0)
	end

	-- Each stall on the raised square is its own structure, so its posts have ground to stand on
	for i, spot in STALLS do
		local origin = CFrame.new(0, spot[4], 0)
		local site = Builder.NewSite(parent, origin, "town_stall_" .. i, "Market Stall", 30, 0)
		stall(site, at(spot[1], 0, spot[2], spot[3]), CLOTHS[(i - 1) % #CLOTHS + 1])
	end
	for i, spot in CARTS do
		local site = Builder.NewSite(parent, CFrame.new(0, spot[4], 0), "town_cart_" .. i, "Cart", 30, 0)
		cart(site, at(spot[1], 0, spot[2], spot[3]))
	end
	local clutter = group("town_barrels", "Barrels")
	for _, spot in BARRELS do
		Builder.Barrel(clutter, "Barrel", Vector3.new(spot[1], spot[3] + 1.3, spot[2]), 2, 2.6, WOOD)
	end
	local lines = group("town_washing", "Washing Lines")
	for i, run in LINES do
		washing(lines, run, i)
	end
	local lamps = group("town_lamps", "Lamp Posts")
	for _, spot in LAMPS do
		PartBuilder.LanternPost({ Model = lamps.model, Id = lamps.id }, CFrame.new(spot[1], 0, spot[2]), 8)
	end
end

return Details
