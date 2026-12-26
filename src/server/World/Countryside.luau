--!strict
-- Trees, rocks, hedges and flowers on open land. Seeded, so every server gets the same landscape.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local PartBuilder = require(script.Parent.PartBuilder)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)

local Countryside = {}

local SEED = 1066
local GROVES = 11
local TREES_PER_GROVE = 10
local GROVE_RADIUS = 24
local MIN_X, MAX_X, MIN_Z, MAX_Z = -295, 630, -332, 352
local KINDS = { "oak", "pine", "birch" }
-- Trunks are marked as ground-supported, so base heights sit below any part and ground nothing else
local NO_BASE = -100

local function zoneAt(x: number, z: number): string
	-- The first zone containing the point, or else the nearest one
	local best, bestDistance = "Village", math.huge
	for _, zone in Constants.Zones do
		local dx = math.max(zone.MinX - x, 0, x - zone.MaxX)
		local dz = math.max(zone.MinZ - z, 0, z - zone.MaxZ)
		local distance = dx * dx + dz * dz
		if distance < bestDistance then
			best, bestDistance = zone.Id, distance
		end
	end
	return best
end

local function onGround(x: number, z: number, lift: number): Vector3
	return Vector3.new(x, TerrainGenerator.GetHeight(x, z) + lift, z)
end

-- Random open spots at least spacing apart
local function scatter(rng: Random, count: number, radius: number, spacing: number): { Vector2 }
	local spots: { Vector2 } = {}
	for _ = 1, count * 200 do
		if #spots >= count then
			break
		end
		local spot = Vector2.new(rng:NextNumber(MIN_X, MAX_X), rng:NextNumber(MIN_Z, MAX_Z))
		local clear = TerrainGenerator.IsOpenLand(spot.X, spot.Y, radius)
		for _, other in spots do
			clear = clear and (spot - other).Magnitude >= spacing
		end
		if clear then
			table.insert(spots, spot)
		end
	end
	return spots
end

local function buildGroves(parent: Instance, rng: Random): { Vector2 }
	local trees: { Vector2 } = {}
	for g, centre in scatter(rng, GROVES, 12, 75) do
		local zone = zoneAt(centre.X, centre.Y)
		local s = PartBuilder.Structure(parent, "grove_" .. g, "Grove", zone, NO_BASE, 40)
		-- Each grove leans towards one kind of tree
		local main = KINDS[(g - 1) % #KINDS + 1]
		local planted = 0
		for _ = 1, 400 do
			if planted >= TREES_PER_GROVE then
				break
			end
			local angle = rng:NextNumber(0, math.pi * 2)
			local reach = GROVE_RADIUS * math.sqrt(rng:NextNumber())
			local spot = centre + Vector2.new(math.cos(angle), math.sin(angle)) * reach
			local clear = TerrainGenerator.IsOpenLand(spot.X, spot.Y, 5)
			for _, other in trees do
				clear = clear and (spot - other).Magnitude >= 8
			end
			if clear then
				local kind = if rng:NextNumber() < 0.7 then main else KINDS[rng:NextInteger(1, #KINDS)]
				PartBuilder.Tree(s, kind, onGround(spot.X, spot.Y, 0), rng)
				table.insert(trees, spot)
				planted += 1
			end
		end
	end
	return trees
end

local function buildRocks(parent: Instance, rng: Random)
	for i, spot in scatter(rng, 16, 6, 40) do
		local s = PartBuilder.Structure(parent, "rocks_" .. i, "Rocks", zoneAt(spot.X, spot.Y), NO_BASE, 40)
		for j = 1, 2 do
			local size = rng:NextNumber(2.5, 6) / j
			local x, z = spot.X + (j - 1) * 3.5, spot.Y + (j - 1) * 2
			local tilt = CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3))
			PartBuilder.Loose(
				s,
				"Rock",
				Vector3.new(size, size * 0.7, size * 0.85),
				CFrame.new(onGround(x, z, size * 0.2)) * tilt,
				Color3.fromRGB(128, 126, 120):Lerp(Color3.fromRGB(98, 108, 86), rng:NextNumber()),
				Enum.Material.Slate,
				"Stone"
			)
		end
	end
end

local function buildHedges(parent: Instance, rng: Random, trees: { Vector2 })
	for h, spot in scatter(rng, 10, 18, 55) do
		local s = PartBuilder.Structure(parent, "hedge_" .. h, "Hedgerow", zoneAt(spot.X, spot.Y), NO_BASE, 30)
		local heading = rng:NextNumber(0, math.pi)
		local along = Vector2.new(math.cos(heading), math.sin(heading))
		for i = -3, 3 do
			local point = spot + along * (i * 5)
			local clear = TerrainGenerator.IsOpenLand(point.X, point.Y, 3)
			for _, tree in trees do
				clear = clear and (point - tree).Magnitude >= 5
			end
			if clear then
				PartBuilder.Loose(
					s,
					"Hedge",
					Vector3.new(5.4, rng:NextNumber(2.8, 3.6), 2.4),
					CFrame.new(onGround(point.X, point.Y, 1.1)) * CFrame.Angles(0, -heading, 0),
					Color3.fromRGB(58, 100, 42):Lerp(Color3.fromRGB(88, 124, 48), rng:NextNumber()),
					Enum.Material.LeafyGrass,
					"Glass"
				)
			end
		end
	end
end

local function buildFlowers(parent: Instance, rng: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Wildflowers"
	folder.Parent = parent
	local colors = {
		Color3.fromRGB(232, 72, 72),
		Color3.fromRGB(245, 208, 66),
		Color3.fromRGB(150, 110, 210),
		Color3.fromRGB(244, 244, 236),
		Color3.fromRGB(240, 140, 180),
	}
	for _, spot in scatter(rng, 28, 5, 20) do
		local color = colors[rng:NextInteger(1, #colors)]
		for _ = 1, 4 do
			local x, z = spot.X + rng:NextNumber(-3, 3), spot.Y + rng:NextNumber(-3, 3)
			PartBuilder.Deco(
				folder,
				Vector3.new(0.7, 0.5, 0.7),
				CFrame.new(onGround(x, z, 0.3)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
				color,
				Enum.Material.SmoothPlastic
			)
		end
	end
end

function Countryside.Build(parent: Instance)
	local rng = Random.new(SEED)
	local trees = buildGroves(parent, rng)
	buildRocks(parent, rng)
	buildHedges(parent, rng, trees)
	buildFlowers(parent, rng)
end

return Countryside
