--!strict
local Workspace = game:GetService("Workspace")

local DestructionEngine = require(script.Parent.DestructionEngine)
local Village = script.Parent.Village
local Builder = require(Village.Builder)
local Church = require(Village.Church)
local Details = require(Village.Details)
local Farm = require(Village.Farm)
local Houses = require(Village.Houses)
local Scenery = require(Village.Scenery)
local TownHouse = require(Village.TownHouse)
local TownPlan = require(Village.TownPlan)
local Walls = require(Village.Walls)

local VillageGenerator = {}

local SLATE = Enum.Material.Slate
local THATCH = Enum.Material.WoodPlanks

local ROSE = Color3.fromRGB(220, 175, 165)
local SKY = Color3.fromRGB(180, 200, 215)
local WHITEWASH = Color3.fromRGB(242, 240, 232)
local STRAW = Color3.fromRGB(150, 115, 65)
local OLD_STRAW = Color3.fromRGB(125, 100, 60)
local BLUE_SLATE = Color3.fromRGB(70, 80, 95)
local GREEN = Color3.fromRGB(55, 90, 60)
local BLUE = Color3.fromRGB(50, 75, 110)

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

-- The cottages left outside the wall
local COTTAGES: { CottagePlan } = {
	cottage("cottage_hamlet_1", "Brook Cottage", -150, 110, 90, WHITEWASH, OLD_STRAW, THATCH, BLUE),
	cottage("cottage_hamlet_2", "Fern Cottage", -120, 160, 90, ROSE, BLUE_SLATE, SLATE, GREEN),
	cottage("cottage_south_1", "Meadow Cottage", -45, 140, 180, SKY, STRAW, THATCH, BLUE),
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

	-- The woods stay outside the wall
	local bounds = TownPlan.Bounds
	Builder.RegisterFootprint(bounds.MinX - 6, bounds.MaxX + 6, bounds.MinZ - 6, bounds.MaxZ + 6)

	Scenery.TownSquare(folder, CFrame.identity)
	for index, plan in TownPlan.Houses do
		TownHouse.Build(folder, plan, index)
	end
	local church = TownPlan.Church
	Church.Build(folder, CFrame.new(church.X, 0, church.Z) * CFrame.Angles(0, math.pi, 0))
	Walls.Build(folder)
	Details.Build(folder)
	for i, plan in COTTAGES do
		Houses.Cottage(folder, placed(plan.x, plan.z, plan.yaw), plan.id, plan.name, plan.palette, {
			front = true,
			hedge = i % 2 == 0,
			woodSide = if i % 3 == 0 then 1 else -1,
			bench = i % 4 < 2,
			flowers = FLOWERS[(i - 1) % #FLOWERS + 1],
		})
	end
	Farm.Build(folder, CFrame.new(0, 0, -75))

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
