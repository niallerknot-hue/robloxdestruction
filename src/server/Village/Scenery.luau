--!strict
-- Town square, parked vehicles and the woods
local Builder = require(script.Parent.Builder)
local PartBuilder = require(script.Parent.Parent.World.PartBuilder)
local RailLayout = require(script.Parent.Parent.World.RailLayout)

local Scenery = {}

local TREE_COUNT = 20
-- Rough lines of the streets west of the square (to the hamlet and the dock), kept free of trunks
local STREETS = {
	{ Vector2.new(-30, 0), Vector2.new(-220, 60) },
	{ Vector2.new(-30, 0), Vector2.new(-100, 135) },
}

local function createPart(
	site: Builder.Site,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	name: string,
	hp: number,
	reward: number,
	structural: boolean?,
	shape: Enum.PartType?
)
	local options = { health = hp, reward = reward, structural = structural, shape = shape }
	Builder.Part(site, name, size, site.origin:ToObjectSpace(cf), color, material, options)
end

-- Distance from a point to the segment a-b on the ground plane
local function distanceToSegment(point: Vector2, a: Vector2, b: Vector2): number
	local along = b - a
	local t = math.clamp((point - a):Dot(along) / along:Dot(along), 0, 1)
	return (point - a - along * t).Magnitude
end

-- The woods, built with the same trees as the countryside, and a few boulders
function Scenery.Forest(parent: Instance, forestOrigin: CFrame): (number, number)
	local site = Builder.NewSite(parent, forestOrigin, "village_woods", "Ancient Woods", 30, 0)
	local structure = { Model = site.model, Id = site.id }
	local rng = Random.new(1215)
	local kinds = { "oak", "oak", "pine", "birch" }
	local placed: { Vector2 } = {}
	local treesSkipped, bouldersSkipped = 0, 0

	local function isClear(spot: Vector2): boolean
		if Builder.OverlapsFootprint(spot.X, spot.Y, 8) then
			return false
		end
		for _, street in STREETS do
			if distanceToSegment(spot, street[1], street[2]) < 10 then
				return false
			end
		end
		for _, other in placed do
			if (spot - other).Magnitude < 11 then
				return false
			end
		end
		return true
	end

	for _ = 1, 200 do
		if #placed >= TREE_COUNT then
			break
		end
		local position = forestOrigin * Vector3.new(rng:NextInteger(-75, 75), 0, rng:NextInteger(-75, 75))
		local spot = Vector2.new(position.X, position.Z)
		if not isClear(spot) then
			treesSkipped += 1
			continue
		end
		table.insert(placed, spot)
		if RailLayout.Blocks(spot.X, spot.Y, 6) then
			-- Give way to the railway and balloon, drawing what the tree would have, so the other trees stay put
			local _, _, _, _ = rng:NextInteger(1, #kinds), rng:NextNumber(), rng:NextNumber(), rng:NextInteger(1, 4)
			treesSkipped += 1
			continue
		end
		PartBuilder.Tree(structure, kinds[rng:NextInteger(1, #kinds)], position, rng)
	end

	for b = 1, 8 do
		local bx = rng:NextInteger(-70, 70)
		local bz = rng:NextInteger(-70, 70)
		local bSize = rng:NextInteger(5, 10)
		local boulderCF = forestOrigin * CFrame.new(bx, bSize * 0.3, bz)

		if
			Builder.OverlapsFootprint(boulderCF.Position.X, boulderCF.Position.Z, bSize / 2)
			or RailLayout.Blocks(boulderCF.Position.X, boulderCF.Position.Z, bSize / 2)
		then
			bouldersSkipped += 1
			continue
		end

		local size = Vector3.new(bSize, bSize * 0.6, bSize * 0.8)
		local grey = Color3.fromRGB(95, 95, 100)
		createPart(site, size, boulderCF, grey, Enum.Material.Slate, "ForestBoulder_" .. b, 150, 40)
	end

	return treesSkipped, bouldersSkipped
end

function Scenery.TownSquare(parent: Instance, squareOrigin: CFrame)
	local site = Builder.NewSite(parent, squareOrigin, "town_square", "Town Square", 30, 0)
	Builder.RegisterOrientedFootprint(squareOrigin, 30, 30)

	local paving = Color3.fromRGB(130, 130, 135)
	local floor = CFrame.new(0, 0.5, 0)
	Builder.Ground(site, "TownSquareFloor", Vector3.new(60, 1, 60), floor, paving, Enum.Material.Cobblestone)
	-- A half-height kerb, so the edge of the plaza is two easy steps
	for _, side in { -1, 1 } do
		local alongZ = CFrame.new(side * 30.5, 0.25, 0)
		Builder.Ground(site, "Kerb", Vector3.new(1, 0.5, 62), alongZ, paving, Enum.Material.Cobblestone)
		local alongX = CFrame.new(0, 0.25, side * 30.5)
		Builder.Ground(site, "Kerb", Vector3.new(60, 0.5, 1), alongX, paving, Enum.Material.Cobblestone)
	end

	local timber = Color3.fromRGB(90, 55, 30)
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local cylinder = Enum.PartType.Cylinder
	createPart(
		site,
		Vector3.new(3.5, 8, 8),
		squareOrigin * CFrame.new(0, 2.75, 0) * upright,
		Color3.fromRGB(110, 110, 115),
		Enum.Material.Cobblestone,
		"VillageWellBasin",
		160,
		45,
		false,
		cylinder
	)
	createPart(
		site,
		Vector3.new(0.3, 6.4, 6.4),
		squareOrigin * CFrame.new(0, 4.6, 0) * upright,
		Color3.fromRGB(60, 120, 170),
		Enum.Material.Glass,
		"WellWater",
		30,
		5,
		false,
		cylinder
	)
	for _, x in { -4.6, 4.6 } do
		local post = squareOrigin * CFrame.new(x, 4, 0)
		createPart(site, Vector3.new(0.8, 8, 0.8), post, timber, Enum.Material.Wood, "WellPost", 60, 12, true)
	end
	local canopy = squareOrigin * CFrame.new(0, 8.4, 0)
	createPart(site, Vector3.new(10.4, 0.8, 7), canopy, timber, Enum.Material.WoodPlanks, "WellCanopy", 60, 20, true)

	-- The same capped iron lanterns as the castle and bridges, placed clear of every door path
	local structure = { Model = site.model, Id = site.id }
	for _, spot in { Vector2.new(10, 27), Vector2.new(-10, 27), Vector2.new(18, -24), Vector2.new(-18, -24) } do
		PartBuilder.LanternPost(structure, squareOrigin * CFrame.new(spot.X, 0, spot.Y), 9)
	end
end

function Scenery.Vehicles(parent: Instance, origin: CFrame)
	local site = Builder.NewSite(parent, origin, "village_vehicles", "Village Vehicles", 35, 0)

	-- Vintage Delivery Van
	local vanCF = origin * CFrame.new(4, 0, -18) * CFrame.Angles(0, math.rad(-25), 0)
	Builder.RegisterOrientedFootprint(vanCF, 4, 8)
	-- Van Chassis & Body
	createPart(
		site,
		Vector3.new(7, 3, 14),
		vanCF * CFrame.new(0, 2.5, 0),
		Color3.fromRGB(45, 75, 120),
		Enum.Material.Metal,
		"VanChassis",
		160,
		50
	)
	createPart(
		site,
		Vector3.new(6.8, 3.5, 9),
		vanCF * CFrame.new(0, 5.5, -2),
		Color3.fromRGB(230, 225, 210),
		Enum.Material.Metal,
		"VanCargoBox",
		120,
		35
	)
	-- Windshield
	createPart(
		site,
		Vector3.new(6.4, 2.8, 0.4),
		vanCF * CFrame.new(0, 5, 3.2),
		Color3.fromRGB(180, 220, 240),
		Enum.Material.Glass,
		"VanWindshield",
		25,
		10
	)
	-- 4 Wheels
	for _, xOff in { -3.6, 3.6 } do
		for _, zOff in { -4.5, 4.5 } do
			createPart(
				site,
				Vector3.new(0.8, 2.8, 2.8),
				vanCF * CFrame.new(xOff, 1.4, zOff),
				Color3.fromRGB(25, 25, 25),
				Enum.Material.Rubber,
				"VanWheel",
				40,
				12,
				false,
				Enum.PartType.Cylinder
			)
		end
	end

	-- Wooden Farm Wagon
	local wagonCF = origin * CFrame.new(-18, 0, 16) * CFrame.Angles(0, math.rad(40), 0)
	Builder.RegisterOrientedFootprint(wagonCF, 4, 6)
	createPart(
		site,
		Vector3.new(6, 2.5, 10),
		wagonCF * CFrame.new(0, 2, 0),
		Color3.fromRGB(90, 55, 30),
		Enum.Material.WoodPlanks,
		"WagonBody",
		70,
		20
	)
	for _, xOff in { -3.2, 3.2 } do
		for _, zOff in { -3.5, 3.5 } do
			createPart(
				site,
				Vector3.new(0.5, 3, 3),
				wagonCF * CFrame.new(xOff, 1.5, zOff),
				Color3.fromRGB(60, 40, 20),
				Enum.Material.Wood,
				"WagonWheel",
				30,
				10,
				false,
				Enum.PartType.Cylinder
			)
		end
	end
end

return Scenery
