--!strict
-- Builds the Tool for each weapon from parts. ShopServer names, tags and parents the result.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local WOOD = Color3.fromRGB(110, 70, 40)
local LEATHER = Color3.fromRGB(60, 40, 28)
local STEEL = Color3.fromRGB(125, 128, 135)
local DARK = Color3.fromRGB(45, 45, 50)
local BRASS = Color3.fromRGB(184, 142, 66)

type Paint = { Color: Color3, Material: Enum.Material }
type Builder = (tool: Tool, handle: Part, paint: Paint) -> ()

local WeaponModels = {}

local function setup(part: BasePart, color: Color3, material: Enum.Material)
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function weld(tool: Tool, handle: Part, part: BasePart, offset: CFrame)
	part.CFrame = handle.CFrame * offset
	part.Parent = tool
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = handle
	constraint.Part1 = part
	constraint.Parent = handle
end

local function block(
	tool: Tool,
	handle: Part,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local part = Instance.new("Part")
	part.Size = size
	if shape then
		part.Shape = shape
	end
	setup(part, color, material)
	weld(tool, handle, part, offset)
end

local function wedge(tool: Tool, handle: Part, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material)
	local part = Instance.new("WedgePart")
	part.Size = size
	setup(part, color, material)
	weld(tool, handle, part, offset)
end

-- A cylinder whose axis runs along the given local axis
local function rod(
	tool: Tool,
	handle: Part,
	length: number,
	diameter: number,
	axis: "X" | "Y" | "Z",
	position: Vector3,
	color: Color3,
	material: Enum.Material
)
	local turn = CFrame.identity
	if axis == "Y" then
		turn = CFrame.Angles(0, 0, math.rad(90))
	elseif axis == "Z" then
		turn = CFrame.Angles(0, math.rad(90), 0)
	end
	local size = Vector3.new(length, diameter, diameter)
	block(tool, handle, size, CFrame.new(position) * turn, color, material, Enum.PartType.Cylinder)
end

-- Upright hafted weapons: the Handle is the shaft, the head sits at the top, forward is -X
local function shaft(tool: Tool, handle: Part, thickness: number)
	handle.Size = Vector3.new(thickness, 3.8, thickness)
	handle.Color = WOOD
	handle.Material = Enum.Material.Wood
	tool.Grip = CFrame.new(0, -1.2, 0) * CFrame.Angles(0, math.rad(90), 0)
	block(
		tool,
		handle,
		Vector3.new(thickness + 0.1, 0.9, thickness + 0.1),
		CFrame.new(0, -1.2, 0),
		LEATHER,
		Enum.Material.Fabric
	)
	block(
		tool,
		handle,
		Vector3.new(thickness + 0.2, 0.2, thickness + 0.2),
		CFrame.new(0, -1.9, 0),
		BRASS,
		Enum.Material.Metal
	)
end

-- Gun-like weapons: the Handle is a pistol grip and forward is -Z
local function pistolGrip(tool: Tool, handle: Part)
	handle.Size = Vector3.new(0.45, 1.1, 0.55)
	handle.Color = LEATHER
	handle.Material = Enum.Material.Wood
	tool.Grip = CFrame.new(0, -0.1, 0)
end

local function muzzle(handle: Part, position: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = "Muzzle"
	attachment.Position = position
	attachment.Parent = handle
end

local builders: { [string]: Builder } = {}

builders.sledgehammer = function(tool, handle, paint)
	shaft(tool, handle, 0.45)
	block(tool, handle, Vector3.new(2, 1, 1), CFrame.new(0, 1.7, 0), paint.Color, paint.Material)
	for _, x in { -1.08, 1.08 } do
		block(tool, handle, Vector3.new(0.18, 1.12, 1.12), CFrame.new(x, 1.7, 0), DARK, Enum.Material.Metal)
	end
end

builders.spiked_sledge = function(tool, handle, paint)
	shaft(tool, handle, 0.5)
	block(tool, handle, Vector3.new(2, 1.2, 1.2), CFrame.new(0, 1.7, 0), paint.Color, paint.Material)
	local tilt = CFrame.Angles(math.rad(45), 0, math.rad(45))
	for _, x in { -1.1, 1.1 } do
		for _, y in { -0.3, 0.3 } do
			for _, z in { -0.3, 0.3 } do
				local offset = CFrame.new(x, 1.7 + y, z) * tilt
				block(tool, handle, Vector3.new(0.32, 0.32, 0.32), offset, STEEL, Enum.Material.Metal)
			end
		end
	end
	for _, x in { -0.55, 0, 0.55 } do
		block(tool, handle, Vector3.new(0.3, 0.3, 0.3), CFrame.new(x, 2.35, 0) * tilt, STEEL, Enum.Material.Metal)
	end
end

builders.iron_demolisher = function(tool, handle, paint)
	shaft(tool, handle, 0.6)
	rod(tool, handle, 2.6, 1.9, "X", Vector3.new(0, 2.1, 0), paint.Color, paint.Material)
	for _, x in { -1.05, -0.35, 0.35, 1.05 } do
		rod(tool, handle, 0.2, 2.05, "X", Vector3.new(x, 2.1, 0), DARK, Enum.Material.Metal)
	end
	rod(tool, handle, 0.5, 0.75, "Y", Vector3.new(0, 1, 0), DARK, Enum.Material.Metal)
end

builders.heavy_sledge_axe = function(tool, handle, paint)
	shaft(tool, handle, 0.55)
	block(tool, handle, Vector3.new(0.9, 1, 0.9), CFrame.new(0, 1.8, 0), DARK, Enum.Material.Metal)
	-- Hammer face at the back
	block(tool, handle, Vector3.new(1, 1.3, 1.2), CFrame.new(0.95, 1.8, 0), paint.Color, paint.Material)
	-- Flared axe blade at the front, built from two wedges and a cutting edge
	local turn = CFrame.Angles(0, math.rad(90), 0)
	wedge(tool, handle, Vector3.new(0.3, 0.8, 1.4), CFrame.new(-1.1, 2.6, 0) * turn, paint.Color, paint.Material)
	wedge(
		tool,
		handle,
		Vector3.new(0.3, 0.8, 1.4),
		CFrame.new(-1.1, 1, 0) * turn * CFrame.Angles(0, 0, math.rad(180)) * CFrame.Angles(0, math.rad(180), 0),
		paint.Color,
		paint.Material
	)
	block(tool, handle, Vector3.new(1.4, 0.8, 0.3), CFrame.new(-1.1, 1.8, 0), paint.Color, paint.Material)
	block(tool, handle, Vector3.new(0.18, 2.4, 0.16), CFrame.new(-1.85, 1.8, 0), STEEL, Enum.Material.Metal)
	wedge(tool, handle, Vector3.new(0.35, 0.8, 0.45), CFrame.new(0, 2.7, 0), STEEL, Enum.Material.Metal)
end

builders.industrial_jackhammer = function(tool, handle, paint)
	handle.Size = Vector3.new(0.6, 1.6, 0.6)
	handle.Color = DARK
	handle.Material = Enum.Material.Metal
	tool.Grip = CFrame.new(0, -0.2, 0) * CFrame.Angles(0, math.rad(90), 0)
	rod(tool, handle, 2.2, 0.35, "Z", Vector3.new(0, -0.9, 0), DARK, Enum.Material.Metal)
	for _, z in { -1, 1 } do
		rod(tool, handle, 0.55, 0.45, "Z", Vector3.new(0, -0.9, z), LEATHER, Enum.Material.Fabric)
	end
	block(
		tool,
		handle,
		Vector3.new(1.3, 1.6, 1.1),
		CFrame.new(0, 1.4, 0),
		Color3.fromRGB(240, 180, 0),
		Enum.Material.Metal
	)
	block(tool, handle, Vector3.new(1.4, 0.3, 1.2), CFrame.new(0, 1.4, 0), DARK, Enum.Material.Metal)
	block(tool, handle, Vector3.new(1.35, 0.15, 1.15), CFrame.new(0, 1.85, 0), paint.Color, paint.Material)
	rod(tool, handle, 0.6, 0.8, "Y", Vector3.new(0, 2.5, 0), STEEL, Enum.Material.Metal)
	rod(tool, handle, 1.3, 0.35, "Y", Vector3.new(0, 3.4, 0), paint.Color, paint.Material)
	wedge(tool, handle, Vector3.new(0.35, 0.5, 0.35), CFrame.new(0, 4.3, 0), STEEL, Enum.Material.Metal)
end

builders.dual_chainsaws = function(tool, handle, paint)
	pistolGrip(tool, handle)
	local red = Color3.fromRGB(220, 40, 20)
	for _, x in { 0, -3 } do
		if x ~= 0 then
			block(tool, handle, Vector3.new(0.45, 1.1, 0.55), CFrame.new(x, 0, 0), LEATHER, Enum.Material.Wood)
		end
		block(tool, handle, Vector3.new(0.9, 1, 1.5), CFrame.new(x, 0.75, -0.2), red, Enum.Material.SmoothPlastic)
		rod(tool, handle, 0.6, 0.35, "Z", Vector3.new(x + 0.35, 1.3, 0.3), DARK, Enum.Material.Metal)
		block(tool, handle, Vector3.new(1.1, 0.15, 0.15), CFrame.new(x, 1.5, -0.6), DARK, Enum.Material.Metal)
		block(tool, handle, Vector3.new(0.18, 0.7, 2.6), CFrame.new(x, 0.65, -2.25), paint.Color, paint.Material)
		rod(tool, handle, 0.18, 0.7, "X", Vector3.new(x, 0.65, -3.55), paint.Color, paint.Material)
		for i = 0, 5 do
			local z = -1.2 - i * 0.45
			for _, y in { 1.07, 0.23 } do
				local tooth = CFrame.new(x, y, z) * CFrame.Angles(math.rad(45), 0, 0)
				block(tool, handle, Vector3.new(0.12, 0.18, 0.18), tooth, STEEL, Enum.Material.Metal)
			end
		end
	end
end

builders.dynamite_launcher = function(tool, handle, paint)
	pistolGrip(tool, handle)
	local red = Color3.fromRGB(175, 30, 30)
	block(tool, handle, Vector3.new(0.9, 0.7, 1.8), CFrame.new(0, 0.85, -0.2), WOOD, Enum.Material.Wood)
	block(tool, handle, Vector3.new(0.5, 0.7, 0.9), CFrame.new(0, 0.65, 1.05), WOOD, Enum.Material.Wood)
	rod(tool, handle, 2.4, 1.1, "Z", Vector3.new(0, 1.2, -1.6), DARK, Enum.Material.CorrodedMetal)
	for _, z in { -0.7, -2.75 } do
		rod(tool, handle, 0.25, 1.3, "Z", Vector3.new(0, 1.2, z), paint.Color, paint.Material)
	end
	for _, x in { -0.75, 0.75 } do
		for _, y in { 0.75, 1.15 } do
			rod(tool, handle, 1.2, 0.34, "Z", Vector3.new(x, y, -0.6), red, Enum.Material.SmoothPlastic)
			rod(tool, handle, 0.25, 0.08, "Z", Vector3.new(x, y, -1.3), BRASS, Enum.Material.Fabric)
		end
		block(tool, handle, Vector3.new(0.42, 0.9, 0.18), CFrame.new(x, 0.95, -0.6), BRASS, Enum.Material.Metal)
	end
	muzzle(handle, Vector3.new(0, 1.2, -2.9))
end

builders.plasma_annihilator = function(tool, handle, paint)
	pistolGrip(tool, handle)
	local glow = Color3.fromRGB(0, 180, 255)
	local white = Color3.fromRGB(215, 220, 230)
	block(tool, handle, Vector3.new(1.1, 1, 2), CFrame.new(0, 1, 0), white, Enum.Material.Metal)
	block(tool, handle, Vector3.new(1.2, 0.3, 1.4), CFrame.new(0, 1, 0.1), paint.Color, paint.Material)
	rod(tool, handle, 2, 0.5, "Z", Vector3.new(0, 1, -2), DARK, Enum.Material.Metal)
	for i, z in { -1.3, -1.9, -2.5 } do
		rod(tool, handle, 0.18, 1.4 - i * 0.15, "Z", Vector3.new(0, 1, z), glow, Enum.Material.Neon)
	end
	for _, y in { 0.45, 1.55 } do
		block(tool, handle, Vector3.new(0.2, 0.18, 2.2), CFrame.new(0, y, -2.1), white, Enum.Material.Metal)
	end
	block(
		tool,
		handle,
		Vector3.new(0.7, 0.7, 0.7),
		CFrame.new(0, 1, -3.3),
		glow,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	rod(tool, handle, 1.1, 0.55, "Z", Vector3.new(0, 1.7, 0.3), paint.Color, paint.Material)
	muzzle(handle, Vector3.new(0, 1, -3.7))
end

function WeaponModels.Build(weapon: Types.WeaponInfo, skin: Types.SkinInfo): Tool
	local isDefault = skin.Id == "default"
	local paint: Paint = {
		Color = if isDefault then weapon.ModelColor or STEEL else skin.Color,
		Material = if isDefault then weapon.HeadMaterial or Enum.Material.Metal else skin.Material,
	}

	local tool = Instance.new("Tool")
	tool.RequiresHandle = true
	tool.CanBeDropped = false

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	setup(handle, WOOD, Enum.Material.Wood)
	handle.Parent = tool

	local builder = builders[weapon.Id] or builders.sledgehammer
	builder(tool, handle, paint)
	return tool
end

return WeaponModels
