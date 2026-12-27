--!strict
-- The areas beyond the village: castle, market town, waterfront, hills, countryside, the railway and the balloon field.
local Workspace = game:GetService("Workspace")

local DestructionEngine = require(script.Parent.DestructionEngine)
local TerrainGenerator = require(script.Parent.TerrainGenerator)
local BalloonField = require(script.BalloonField)
local Castle = require(script.Castle)
local Countryside = require(script.Countryside)
local GrandCentral = require(script.GrandCentral)
local Hills = require(script.Hills)
local MarketTown = require(script.MarketTown)
local Railway = require(script.Railway)
local SiegeYard = require(script.SiegeYard)
local Waterfront = require(script.Waterfront)

local World = {}

local AREAS: { { Name: string, Build: (Instance) -> () } } = {
	{ Name = "Castle", Build = Castle.Build },
	{ Name = "MarketTown", Build = MarketTown.Build },
	{ Name = "Waterfront", Build = Waterfront.Build },
	{ Name = "SiegeYard", Build = SiegeYard.Build },
	{ Name = "Hills", Build = Hills.Build },
	{ Name = "Countryside", Build = Countryside.Build },
	{ Name = "Railway", Build = Railway.Build },
	{ Name = "GrandCentral", Build = GrandCentral.Build },
	{ Name = "BalloonField", Build = BalloonField.Build },
}

local function countParts(root: Instance): number
	local count = 0
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

-- Invisible walls at the edge of the terrain, far taller than anyone can jump
local function buildBoundary(parent: Instance)
	local bounds = TerrainGenerator.Bounds
	local bottom, top, thickness = -32, 220, 4
	local height, midY = top - bottom, (top + bottom) / 2
	local width, depth = bounds.MaxX - bounds.MinX, bounds.MaxZ - bounds.MinZ
	local midX, midZ = (bounds.MinX + bounds.MaxX) / 2, (bounds.MinZ + bounds.MaxZ) / 2
	local acrossX = Vector3.new(width + thickness * 2, height, thickness)
	local acrossZ = Vector3.new(thickness, height, depth)
	local walls = {
		{ Size = acrossX, Position = Vector3.new(midX, midY, bounds.MinZ - thickness / 2) },
		{ Size = acrossX, Position = Vector3.new(midX, midY, bounds.MaxZ + thickness / 2) },
		{ Size = acrossZ, Position = Vector3.new(bounds.MinX - thickness / 2, midY, midZ) },
		{ Size = acrossZ, Position = Vector3.new(bounds.MaxX + thickness / 2, midY, midZ) },
	}
	for _, spec in walls do
		local wall = Instance.new("Part")
		wall.Name = "BoundaryWall"
		wall.Size = spec.Size
		wall.CFrame = CFrame.new(spec.Position)
		wall.Anchored = true
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Transparency = 1
		wall.Parent = parent
	end
end

function World.Generate()
	local existing = Workspace:FindFirstChild("ExpandedWorld")
	if existing then
		existing:Destroy()
	end
	local world = Instance.new("Folder")
	world.Name = "ExpandedWorld"
	world.Parent = Workspace

	buildBoundary(world)

	local total = 0
	for _, area in AREAS do
		local folder = Instance.new("Folder")
		folder.Name = area.Name
		folder.Parent = world
		-- One broken area must not stop the others
		local ok, err = xpcall(function()
			area.Build(folder)
		end, debug.traceback)
		if not ok then
			warn(string.format("[World] %s failed: %s", area.Name, tostring(err)))
		end
		local count = countParts(folder)
		total += count
		print(string.format("[World] %s: %d parts", area.Name, count))
		task.wait()
	end

	DestructionEngine.AddRoot(world)
	print(string.format("[World] %d parts in total", total))
end

return World
