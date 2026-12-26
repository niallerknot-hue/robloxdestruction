--!strict
local Workspace = game:GetService("Workspace")

local DestructionEngine = require(script.Parent.DestructionEngine)
local Village = script.Parent.Village
local Builder = require(Village.Builder)
local Church = require(Village.Church)
local Farm = require(Village.Farm)
local Houses = require(Village.Houses)
local Scenery = require(Village.Scenery)

local VillageGenerator = {}

local SLATE = Enum.Material.Slate
local THATCH = Enum.Material.WoodPlanks

local CREAM = Color3.fromRGB(235, 230, 215)
local OCHRE = Color3.fromRGB(222, 188, 120)
local ROSE = Color3.fromRGB(220, 175, 165)
local SAGE = Color3.fromRGB(185, 200, 165)
local SKY = Color3.fromRGB(180, 200, 215)
local WHITEWASH = Color3.fromRGB(242, 240, 232)
local STRAW = Color3.fromRGB(150, 115, 65)
local OLD_STRAW = Color3.fromRGB(125, 100, 60)
local CLAY = Color3.fromRGB(150, 75, 55)
local BLUE_SLATE = Color3.fromRGB(70, 80, 95)
local OAK = Color3.fromRGB(90, 50, 30)
local GREEN = Color3.fromRGB(55, 90, 60)
local BLUE = Color3.fromRGB(50, 75, 110)
local RED = Color3.fromRGB(135, 40, 35)

local FLOWERS = {
	Color3.fromRGB(205, 60, 70),
	Color3.fromRGB(235, 200, 60),
	Color3.fromRGB(150, 95, 185),
	Color3.fromRGB(240, 140, 170),
	Color3.fromRGB(245, 245, 235),
}

type CottagePlan = {
	id: string,
	name: string,
	x: number,
	z: number,
	yaw: number,
	palette: Houses.CottagePalette,
}

local function cottage(
	id: string,
	name: string,
	x: number,
	z: number,
	yaw: number,
	wall: Color3,
	roof: Color3,
	roofMaterial: Enum.Material,
	door: Color3
): CottagePlan
	local palette = { wall = wall, roof = roof, roofMaterial = roofMaterial, door = door }
	return { id = id, name = name, x = x, z = z, yaw = yaw, palette = palette }
end

local COTTAGES: { CottagePlan } = {
	cottage("cottage_1", "Rose Cottage", -38, 28, 90, ROSE, STRAW, THATCH, GREEN),
	cottage("cottage_2", "Weaver Cottage", -16, 55, 0, CREAM, CLAY, SLATE, BLUE),
	cottage("cottage_3", "Thatcher Cottage", 20, 55, 0, OCHRE, STRAW, THATCH, OAK),
	cottage("cottage_east_1", "Millers Cottage", 100, -60, -90, WHITEWASH, BLUE_SLATE, SLATE, RED),
	cottage("cottage_east_2", "Carpenters Cottage", 100, 10, -90, SAGE, OLD_STRAW, THATCH, OAK),
	cottage("cottage_east_3", "Bakers Cottage", 100, 80, -90, OCHRE, CLAY, SLATE, GREEN),
	cottage("cottage_south_1", "Meadow Cottage", -40, 125, 180, SKY, STRAW, THATCH, BLUE),
	cottage("cottage_south_2", "Orchard Cottage", 0, 125, 180, CREAM, BLUE_SLATE, SLATE, RED),
	cottage("cottage_south_3", "Willow Cottage", 40, 125, 180, SAGE, CLAY, SLATE, OAK),
	cottage("cottage_hamlet_1", "Brook Cottage", -150, 110, 90, WHITEWASH, OLD_STRAW, THATCH, BLUE),
	cottage("cottage_hamlet_2", "Fern Cottage", -120, 160, 90, ROSE, BLUE_SLATE, SLATE, GREEN),
}

type ShopPlan = {
	id: string,
	name: string,
	kind: Houses.ShopKind,
	x: number,
	z: number,
	yaw: number,
	palette: Houses.ShopPalette,
}

local function shop(
	id: string,
	name: string,
	kind: Houses.ShopKind,
	x: number,
	z: number,
	yaw: number,
	palette: Houses.ShopPalette
): ShopPlan
	return { id = id, name = name, kind = kind, x = x, z = z, yaw = yaw, palette = palette }
end

local function colours(wall: Color3, material: Enum.Material, brickType: string, roof: Color3, awning: Color3)
	return { wall = { color = wall, material = material, brickType = brickType }, roof = roof, awning = awning }
end

local SHOPS: { ShopPlan } = {
	shop(
		"shop_blacksmith",
		"Blacksmith Forge",
		"blacksmith",
		38,
		-10,
		-90,
		colours(
			Color3.fromRGB(105, 105, 110),
			Enum.Material.Cobblestone,
			"Stone",
			Color3.fromRGB(65, 65, 70),
			Color3.fromRGB(45, 45, 50)
		)
	),
	shop(
		"shop_tavern",
		"The Red Lion Tavern",
		"tavern",
		38,
		26,
		-90,
		colours(CREAM, Enum.Material.Concrete, "Plaster", CLAY, Color3.fromRGB(180, 30, 30))
	),
	shop(
		"shop_bakery",
		"Village Bakery",
		"bakery",
		-38,
		-10,
		90,
		colours(OCHRE, Enum.Material.Concrete, "Plaster", BLUE_SLATE, Color3.fromRGB(220, 180, 60))
	),
	shop(
		"shop_hamlet",
		"Hamlet General Store",
		"general",
		-80,
		150,
		-90,
		colours(
			Color3.fromRGB(140, 100, 65),
			Enum.Material.WoodPlanks,
			"Timber",
			Color3.fromRGB(75, 75, 70),
			Color3.fromRGB(50, 100, 60)
		)
	),
}

local function placed(x: number, z: number, yaw: number): CFrame
	return CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)
end

function VillageGenerator.Generate()
	local startTime = os.clock()
	Builder.ResetFootprints()
	-- Keep the castle road and the lake path clear
	Builder.RegisterFootprint(128, 200, -12, 12)
	Builder.RegisterFootprint(128, 200, 100, 120)

	local existing = Workspace:FindFirstChild("OldEnglishVillage")
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "OldEnglishVillage"
	folder.Parent = Workspace
	DestructionEngine.AddRoot(folder)

	print("[VillageGenerator] Generating Old English Village...")

	Scenery.TownSquare(folder, CFrame.identity)
	for _, plan in SHOPS do
		Houses.Shop(folder, placed(plan.x, plan.z, plan.yaw), plan.id, plan.name, plan.kind, plan.palette)
	end
	for i, plan in COTTAGES do
		Houses.Cottage(folder, placed(plan.x, plan.z, plan.yaw), plan.id, plan.name, plan.palette, {
			front = plan.id ~= "cottage_1",
			hedge = i % 2 == 0,
			woodSide = if i % 3 == 0 then 1 else -1,
			bench = i % 4 < 2,
			flowers = FLOWERS[(i - 1) % #FLOWERS + 1],
		})
	end
	Church.Build(folder, CFrame.new(30, 0, -125))
	Farm.Build(folder, CFrame.new(0, 0, -75))
	Scenery.Vehicles(folder, CFrame.identity)

	-- Last, so trees and boulders skip every footprint registered above
	local treesSkipped, bouldersSkipped = Scenery.Forest(folder, CFrame.new(-95, 0, 0))

	local partCount = 0
	for _, desc in folder:GetDescendants() do
		if desc:IsA("BasePart") then
			partCount += 1
		end
	end

	print(
		string.format(
			"[VillageGenerator] Generated %d parts in %.3f seconds (%d trees skipped, %d boulders skipped).",
			partCount,
			os.clock() - startTime,
			treesSkipped,
			bouldersSkipped
		)
	)
end

return VillageGenerator
