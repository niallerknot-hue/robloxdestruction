--!strict
-- The town wall: stretches, corner towers and the four gatehouses. Each is its own structure, solid to the top.
local Builder = require(script.Parent.Builder)
local TownPlan = require(script.Parent.TownPlan)

local Walls = {}

local WALL_HEIGHT = 12 -- merlons bring it to 14
local THICKNESS = 3
local BRICK = 4.3
local STONE: Builder.Style = {
	color = Color3.fromRGB(128, 122, 112),
	material = Enum.Material.Cobblestone,
	brickType = "Stone",
}
local TRIM = Color3.fromRGB(150, 144, 132)
local SLATE: Builder.Style = { color = Color3.fromRGB(70, 74, 86), material = Enum.Material.Slate, brickType = "Roof" }
local CRIMSON = Color3.fromRGB(150, 32, 38)

local function stone(site: Builder.Site, name: string, size: Vector3, at: CFrame)
	local options: Builder.PartOptions = { brickType = "Stone", structural = true }
	Builder.Part(site, name, size, at, TRIM, Enum.Material.Cobblestone, options)
end

local function stretch(parent: Instance, index: number, run: { number })
	local from = Vector3.new(run[1], 0, run[2])
	local to = Vector3.new(run[3], 0, run[4])
	local length = (to - from).Magnitude
	local turn = CFrame.Angles(0, math.atan2(-(to.Z - from.Z), to.X - from.X), 0)
	local origin = CFrame.new((from + to) / 2) * turn
	local site = Builder.NewSite(parent, origin, "town_wall_" .. index, "Town Wall", 45, 0)
	Builder.Wall(site, CFrame.identity, length, WALL_HEIGHT, THICKNESS, STONE, BRICK)
	local count = math.floor(length / 5)
	for i = 1, count do
		local x = -length / 2 + (i - 0.5) * length / count
		stone(site, "Merlon", Vector3.new(2.6, 2, THICKNESS), CFrame.new(x, WALL_HEIGHT + 1, 0))
	end
end

-- Four walls round a hollow square or oblong, `width` along local X
local function shell(site: Builder.Site, centre: CFrame, width: number, depth: number, height: number)
	local thick = 1.4
	local turned = CFrame.Angles(0, math.rad(90), 0)
	for _, side in { -1, 1 } do
		local face = centre * CFrame.new(0, 0, side * (depth / 2 - thick / 2))
		Builder.Wall(site, face, width, height, thick, STONE, BRICK)
		local flank = centre * CFrame.new(side * (width / 2 - thick / 2), 0, 0) * turned
		Builder.Wall(site, flank, depth - 2 * thick, height, thick, STONE, BRICK)
	end
end

-- A flat slate top, with a pointed roof or four merlons above it
local function cap(site: Builder.Site, centre: CFrame, width: number, depth: number, spire: boolean)
	Builder.Panel(site, centre * CFrame.new(0, 0.5, 0), Vector3.new(width, 1, depth), SLATE, 5)
	if spire then
		local y = 1
		for _, scale in { 0.75, 0.5, 0.25 } do
			local size = Vector3.new(width * scale, 2.4, depth * scale)
			local options: Builder.PartOptions = { brickType = "Roof", structural = true }
			local at = centre * CFrame.new(0, y + 1.2, 0)
			Builder.Part(site, "TowerRoof", size, at, SLATE.color, SLATE.material, options)
			y += 2.4
		end
	else
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local at = centre * CFrame.new(sx * (width / 2 - 1), 1.5, sz * (depth / 2 - 1))
				stone(site, "Merlon", Vector3.new(2, 1, 2), at)
			end
		end
	end
end

local function cornerTower(parent: Instance, id: string, x: number, z: number, height: number)
	local site = Builder.NewSite(parent, CFrame.new(x, 0, z), "town_tower_" .. id, "Town Tower", 45, 0)
	local size = TownPlan.CornerTower
	-- The low tower tops out at the height of the wall's merlons
	local low = height <= WALL_HEIGHT
	shell(site, CFrame.identity, size, size, height)
	cap(site, CFrame.new(0, height, 0), size, size, not low)
end

-- Local X runs along the wall
local function gatehouse(parent: Instance, gate: TownPlan.Gate)
	local turn = if gate.AlongX then CFrame.identity else CFrame.Angles(0, math.rad(90), 0)
	local origin = CFrame.new(gate.X, 0, gate.Z) * turn
	local site = Builder.NewSite(parent, origin, "town_gate_" .. gate.Id, gate.Name, 45, 0)
	local tower, depth = TownPlan.GateTower, TownPlan.GateDepth
	for _, side in { -1, 1 } do
		local centre = CFrame.new(side * (gate.Width / 2 + tower / 2), 0, 0)
		shell(site, centre, tower, depth, gate.Height)
		cap(site, centre * CFrame.new(0, gate.Height, 0), tower, depth, true)
		-- A banner on each face of the tower
		for _, face in { -1, 1 } do
			local at = centre * CFrame.new(0, gate.Height - 5, face * (depth / 2 + 0.15))
			Builder.Part(site, "Banner", Vector3.new(2.4, 5, 0.3), at, CRIMSON, Enum.Material.Fabric, {
				structural = true,
				health = 30,
			})
		end
	end
	-- The room over the arch: a floor, and a wall on each face between the towers
	local floor = CFrame.new(0, gate.Clear + 0.5, 0)
	Builder.Panel(site, floor, Vector3.new(gate.Width, 1, depth), STONE, BRICK)
	local height = gate.Height - gate.Clear - 3
	for _, side in { -1, 1 } do
		local z = side * (depth / 2 - 0.6)
		local wall = CFrame.new(0, gate.Clear + 1, z)
		Builder.Wall(site, wall, gate.Width, height, 1.2, STONE, BRICK, nil, false)
		for i = -1, 1 do
			local at = CFrame.new(i * gate.Width / 3, gate.Clear + 1 + height + 0.8, z)
			stone(site, "Merlon", Vector3.new(2.4, 1.6, 1.2), at)
		end
	end
end

function Walls.Build(parent: Instance)
	for index, run in TownPlan.Walls do
		stretch(parent, index, run)
	end
	for _, tower in TownPlan.Towers do
		cornerTower(parent, tower.Id, tower.X, tower.Z, tower.Height)
	end
	for _, gate in TownPlan.Gates do
		gatehouse(parent, gate)
	end
end

return Walls
