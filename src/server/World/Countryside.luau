--!strict
-- Trees, rocks, hedges and flowers on open land. Seeded, so every server gets the same landscape.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local PartBuilder = require(script.Parent.PartBuilder)
local RailLayout = require(script.Parent.RailLayout)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)

local Countryside = {}

local SEED = 1066
local GROVES = 11
local TREES_PER_GROVE = 10
local GROVE_RADIUS = 24
local MIN_X, MAX_X, MIN_Z, MAX_Z = -295, 630, -332, 352
-- The land east of x 630, round the great castle. It has a seed of its own, so nothing west of it moves.
local EAST_MAX_X = 830
local EAST_SEED = 2121
local EAST_GROVES = 4
local EAST_TREES_PER_GROVE = 7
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

-- Random open spots at least spacing apart, between minX and maxX
local function scatter(
	rng: Random,
	count: number,
	radius: number,
	spacing: number,
	minX: number?,
	maxX: number?
): { Vector2 }
	local spots: { Vector2 } = {}
	for _ = 1, count * 200 do
		if #spots >= count then
			break
		end
		local spot = Vector2.new(rng:NextNumber(minX or MIN_X, maxX or MAX_X), rng:NextNumber(MIN_Z, MAX_Z))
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

local function buildGroves(
	parent: Instance,
	rng: Random,
	centres: { Vector2 },
	perGrove: number,
	prefix: string
): { Vector2 }
	local trees: { Vector2 } = {}
	for g, centre in centres do
		local zone = zoneAt(centre.X, centre.Y)
		local s = PartBuilder.Structure(parent, prefix .. g, "Grove", zone, NO_BASE, 40)
		-- Each grove leans towards one kind of tree
		local main = KINDS[(g - 1) % #KINDS + 1]
		local planted = 0
		for _ = 1, 400 do
			if planted >= perGrove then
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
				if RailLayout.Blocks(spot.X, spot.Y, 6) then
					-- Give way to the railway: draw what the tree would have, so the rest of the land stays put
					local _, _, _ = rng:NextNumber(), rng:NextNumber(), rng:NextInteger(1, 4)
				else
					PartBuilder.Tree(s, kind, onGround(spot.X, spot.Y, 0), rng)
				end
				table.insert(trees, spot)
				planted += 1
			end
		end
	end
	return trees
end

local function buildRocks(parent: Instance, rng: Random, spots: { Vector2 }, prefix: string)
	for i, spot in spots do
		local s = PartBuilder.Structure(parent, prefix .. i, "Rocks", zoneAt(spot.X, spot.Y), NO_BASE, 40)
		for j = 1, 2 do
			local size = rng:NextNumber(2.5, 6) / j
			local x, z = spot.X + (j - 1) * 3.5, spot.Y + (j - 1) * 2
			local tilt = CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3))
			local color = Color3.fromRGB(128, 126, 120):Lerp(Color3.fromRGB(98, 108, 86), rng:NextNumber())
			if not RailLayout.Blocks(x, z, size / 2) then
				PartBuilder.Loose(
					s,
					"Rock",
					Vector3.new(size, size * 0.7, size * 0.85),
					CFrame.new(onGround(x, z, size * 0.2)) * tilt,
					color,
					Enum.Material.Slate,
					"Stone"
				)
			end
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
				local height = rng:NextNumber(2.8, 3.6)
				local color = Color3.fromRGB(58, 100, 42):Lerp(Color3.fromRGB(88, 124, 48), rng:NextNumber())
				if not RailLayout.Blocks(point.X, point.Y, 3) then
					PartBuilder.Loose(
						s,
						"Hedge",
						Vector3.new(5.4, height, 2.4),
						CFrame.new(onGround(point.X, point.Y, 1.1)) * CFrame.Angles(0, -heading, 0),
						color,
						Enum.Material.LeafyGrass,
						"Glass"
					)
				end
			end
		end
	end
end

local function buildFlowers(parent: Instance, rng: Random, spots: { Vector2 }, name: string)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	local colors = {
		Color3.fromRGB(232, 72, 72),
		Color3.fromRGB(245, 208, 66),
		Color3.fromRGB(150, 110, 210),
		Color3.fromRGB(244, 244, 236),
		Color3.fromRGB(240, 140, 180),
	}
	for _, spot in spots do
		local color = colors[rng:NextInteger(1, #colors)]
		for _ = 1, 4 do
			local x, z = spot.X + rng:NextNumber(-3, 3), spot.Y + rng:NextNumber(-3, 3)
			local turn = rng:NextNumber(0, 3)
			if not RailLayout.Blocks(x, z, 1) then
				PartBuilder.Deco(
					folder,
					Vector3.new(0.7, 0.5, 0.7),
					CFrame.new(onGround(x, z, 0.3)) * CFrame.Angles(0, turn, 0),
					color,
					Enum.Material.SmoothPlastic
				)
			end
		end
	end
end

local function buildEast(parent: Instance, rng: Random)
	local groves = scatter(rng, EAST_GROVES, 12, 75, MAX_X, EAST_MAX_X)
	buildGroves(parent, rng, groves, EAST_TREES_PER_GROVE, "grove_east_")
	buildRocks(parent, rng, scatter(rng, 5, 6, 40, MAX_X, EAST_MAX_X), "rocks_east_")
	buildFlowers(parent, rng, scatter(rng, 9, 5, 20, MAX_X + 3, EAST_MAX_X), "EastWildflowers")
end

function Countryside.Build(parent: Instance)
	local rng = Random.new(SEED)
	local trees = buildGroves(parent, rng, scatter(rng, GROVES, 12, 75), TREES_PER_GROVE, "grove_")
	buildRocks(parent, rng, scatter(rng, 16, 6, 40), "rocks_")
	buildHedges(parent, rng, trees)
	buildFlowers(parent, rng, scatter(rng, 28, 5, 20), "Wildflowers")
	buildEast(parent, Random.new(EAST_SEED))
end

return Countryside
