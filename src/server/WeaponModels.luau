--!strict
-- Builds the Tool for each weapon from parts. ShopServer names, tags and parents the result.
-- Client effects look for parts named "HammerHead", "Hook" and "HeldBarrel", and the attachment "ChainStart".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local WOOD = Color3.fromRGB(110, 70, 40)
local DARK_WOOD = Color3.fromRGB(78, 48, 28)
local LEATHER = Color3.fromRGB(60, 40, 28)
local STEEL = Color3.fromRGB(135, 138, 146)
local IRON = Color3.fromRGB(62, 62, 68)
local BRASS = Color3.fromRGB(196, 154, 70)
local BONE = Color3.fromRGB(226, 212, 178)
local EMBER = Color3.fromRGB(255, 140, 40)

type Paint = { Color: Color3, Material: Enum.Material }
type Builder = (tool: Tool, handle: Part, paint: Paint, level: number) -> ()

local WeaponModels = {}

-- The main metal (or staves, or horn) of each weapon, until a skin paints it
local DEFAULT_PAINT: { [string]: Paint } = {
	war_hammer = { Color = STEEL, Material = Enum.Material.Metal },
	grapple_chain = { Color = IRON, Material = Enum.Material.Metal },
	powder_barrels = { Color = Color3.fromRGB(140, 92, 50), Material = Enum.Material.WoodPlanks },
	dragon_horn = { Color = BONE, Material = Enum.Material.SmoothPlastic },
}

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
): Part
	local part = Instance.new("Part")
	part.Size = size
	if shape then
		part.Shape = shape
	end
	setup(part, color, material)
	weld(tool, handle, part, offset)
	return part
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
): Part
	local turn = CFrame.identity
	if axis == "Y" then
		turn = CFrame.Angles(0, 0, math.rad(90))
	elseif axis == "Z" then
		turn = CFrame.Angles(0, math.rad(90), 0)
	end
	local size = Vector3.new(length, diameter, diameter)
	return block(tool, handle, size, CFrame.new(position) * turn, color, material, Enum.PartType.Cylinder)
end

-- A rod from one local point to another
local function span(
	tool: Tool,
	handle: Part,
	from: Vector3,
	to: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material
)
	local offset = CFrame.lookAt(from:Lerp(to, 0.5), to) * CFrame.Angles(0, math.rad(90), 0)
	local size = Vector3.new((to - from).Magnitude + thickness * 0.5, thickness, thickness)
	block(tool, handle, size, offset, color, material, Enum.PartType.Cylinder)
end

-- A long haft with a leather grip and brass pommel. The Handle is the shaft, forward is -X.
local function haft(tool: Tool, handle: Part, level: number)
	handle.Size = Vector3.new(0.45, 4.2, 0.45)
	handle.Color = if level >= 5 then DARK_WOOD else WOOD
	handle.Material = Enum.Material.Wood
	tool.Grip = CFrame.new(0, -1.3, 0) * CFrame.Angles(0, math.rad(90), 0)
	block(tool, handle, Vector3.new(0.56, 1, 0.56), CFrame.new(0, -1.3, 0), LEATHER, Enum.Material.Fabric)
	rod(tool, handle, 0.25, 0.7, "Y", Vector3.new(0, -2.15, 0), BRASS, Enum.Material.Metal)
	if level >= 2 then
		rod(tool, handle, 0.18, 0.62, "Y", Vector3.new(0, -0.7, 0), BRASS, Enum.Material.Metal)
		rod(tool, handle, 0.18, 0.62, "Y", Vector3.new(0, 0.9, 0), IRON, Enum.Material.Metal)
	end
end

local builders: { [string]: Builder } = {}

builders.war_hammer = function(tool, handle, paint, level)
	haft(tool, handle, level)
	local grow = 1 + (level - 1) * 0.11
	local y = 2.1
	local width, height = 2.1 * grow, 1.1 * grow
	local head =
		block(tool, handle, Vector3.new(width, height, height), CFrame.new(0, y, 0), paint.Color, paint.Material)
	head.Name = "HammerHead"
	-- The two striking faces
	for _, side in { -1, 1 } do
		local x = side * (width / 2 + 0.14)
		local face = Vector3.new(0.3, height * 1.14, height * 1.14)
		block(tool, handle, face, CFrame.new(x, y, 0), IRON, Enum.Material.Metal)
	end
	rod(tool, handle, 0.6, 0.75, "Y", Vector3.new(0, y - height / 2 - 0.2, 0), IRON, Enum.Material.Metal)
	if level >= 2 then
		local color = if level >= 3 then BRASS else IRON
		for _, share in { -0.27, 0.27 } do
			local band = Vector3.new(0.2, height + 0.14, height + 0.14)
			block(tool, handle, band, CFrame.new(width * share, y, 0), color, Enum.Material.Metal)
		end
	end
	if level >= 4 then
		-- Spikes on top
		for _, x in { -width * 0.27, width * 0.27 } do
			local at = CFrame.new(x, y + height / 2 + 0.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45))
			block(tool, handle, Vector3.new(0.34, 0.34, 0.34), at, STEEL, Enum.Material.Metal)
		end
		wedge(
			tool,
			handle,
			Vector3.new(0.35, 0.9, 0.3),
			CFrame.new(0, y + height / 2 + 0.45, -0.15),
			STEEL,
			Enum.Material.Metal
		)
		local turned = CFrame.new(0, y + height / 2 + 0.45, 0.15) * CFrame.Angles(0, math.rad(180), 0)
		wedge(tool, handle, Vector3.new(0.35, 0.9, 0.3), turned, STEEL, Enum.Material.Metal)
	end
	if level >= 5 then
		for _, side in { -1, 1 } do
			for _, up in { -0.3, 0.3 } do
				for _, deep in { -0.3, 0.3 } do
					local at = CFrame.new(side * (width / 2 + 0.36), y + up * height, deep * height)
						* CFrame.Angles(math.rad(45), 0, math.rad(45))
					block(tool, handle, Vector3.new(0.28, 0.28, 0.28), at, STEEL, Enum.Material.Metal)
				end
			end
		end
	end
	if level >= 6 then
		-- Glowing runes set into the cheeks, and light spilling from them
		for _, z in { -1, 1 } do
			local face = z * (height / 2 + 0.03)
			for index, x in { -0.45, 0, 0.45 } do
				local tilt = CFrame.Angles(0, 0, math.rad(index * 40 - 80))
				local size = Vector3.new(0.14, height * 0.62, 0.06)
				block(tool, handle, size, CFrame.new(x, y, face) * tilt, EMBER, Enum.Material.Neon)
			end
		end
		local light = Instance.new("PointLight")
		light.Color = EMBER
		light.Range = 10
		light.Brightness = 2
		light.Parent = head
	end
end

builders.grapple_chain = function(tool, handle, paint, level)
	handle.Size = Vector3.new(0.45, 1.5, 0.45)
	handle.Color = LEATHER
	handle.Material = Enum.Material.Fabric
	tool.Grip = CFrame.new(0, -0.3, 0) * CFrame.Angles(0, math.rad(90), 0)
	for _, y in { -0.8, 0.8 } do
		rod(tool, handle, 0.2, 0.62, "Y", Vector3.new(0, y, 0), BRASS, Enum.Material.Metal)
	end
	-- A coil of links hanging from the grip
	local links = 12 + level
	local radius = 0.75
	for index = 0, links - 1 do
		local angle = index / links * math.pi * 2
		local at = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius + 0.1, 0.25)
		local roll = CFrame.Angles(0, 0, angle) * CFrame.Angles(0, if index % 2 == 0 then 0 else math.rad(90), 0)
		local size = Vector3.new(0.14, 0.46, 0.3)
		block(tool, handle, size, CFrame.new(at) * roll, paint.Color, paint.Material)
	end
	-- The three-pronged hook, held ready above the fist
	local scale = 1 + (level - 1) * 0.08
	local base = Vector3.new(0, 1.2, 0)
	local tip = base + Vector3.new(0, 1.1 * scale, 0)
	local parts: { Instance } = {}
	local before = #tool:GetChildren()
	span(tool, handle, base, tip, 0.3, paint.Color, paint.Material)
	rod(tool, handle, 0.2, 0.55, "Y", base, BRASS, Enum.Material.Metal)
	for index = 0, 2 do
		local angle = index * math.pi * 2 / 3 + math.pi
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle)) * scale
		local bend = tip + out * 0.75 + Vector3.new(0, 0.05, 0)
		local point = bend + out * 0.05 - Vector3.new(0, 0.65 * scale, 0)
		span(tool, handle, tip, bend, 0.22, paint.Color, paint.Material)
		span(tool, handle, bend, point, 0.16, if level >= 4 then BRASS else STEEL, Enum.Material.Metal)
	end
	parts = tool:GetChildren()
	for index = before + 1, #parts do
		parts[index].Name = "Hook"
	end
	local start = Instance.new("Attachment")
	start.Name = "ChainStart"
	start.Position = Vector3.new(0, 0.75, 0)
	start.Parent = handle
end

builders.powder_barrels = function(tool, handle, paint, level)
	handle.Size = Vector3.new(0.4, 0.9, 0.4)
	handle.Color = LEATHER
	handle.Material = Enum.Material.Fabric
	tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	local before = #tool:GetChildren()
	local y = 1.25
	rod(tool, handle, 1.7, 1.35, "Y", Vector3.new(0, y, 0), paint.Color, paint.Material)
	rod(tool, handle, 0.8, 1.55, "Y", Vector3.new(0, y, 0), paint.Color, paint.Material)
	local bands = if level >= 4 then BRASS else IRON
	for _, offset in { -0.65, 0.65 } do
		rod(tool, handle, 0.16, 1.48, "Y", Vector3.new(0, y + offset, 0), bands, Enum.Material.Metal)
	end
	if level >= 3 then
		rod(tool, handle, 0.16, 1.62, "Y", Vector3.new(0, y, 0), bands, Enum.Material.Metal)
	end
	rod(tool, handle, 0.1, 0.7, "Y", Vector3.new(0, y + 0.88, 0), DARK_WOOD, Enum.Material.Wood)
	span(tool, handle, Vector3.new(0, y + 0.9, 0), Vector3.new(0.35, y + 1.4, 0), 0.1, BONE, Enum.Material.Fabric)
	local at = CFrame.new(0.38, y + 1.45, 0)
	block(tool, handle, Vector3.one * 0.22, at, EMBER, Enum.Material.Neon, Enum.PartType.Ball)
	local parts = tool:GetChildren()
	for index = before + 1, #parts do
		if parts[index]:IsA("BasePart") then
			parts[index].Name = "HeldBarrel"
		end
	end
end

builders.dragon_horn = function(tool, handle, paint, level)
	handle.Size = Vector3.new(0.4, 1, 0.4)
	handle.Color = LEATHER
	handle.Material = Enum.Material.Fabric
	tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	-- A great curved horn: mouthpiece behind the fist, bell sweeping forward and up
	local curve = {
		Vector3.new(1.3, 0.55, 0),
		Vector3.new(0.6, 0.45, 0),
		Vector3.new(-0.15, 0.55, 0),
		Vector3.new(-0.85, 0.85, 0),
		Vector3.new(-1.4, 1.35, 0),
		Vector3.new(-1.75, 1.95, 0),
	}
	local scale = 1 + (level - 1) * 0.05
	for index = 1, #curve - 1 do
		local thickness = (0.22 + index * 0.17) * scale
		span(tool, handle, curve[index], curve[index + 1], thickness, paint.Color, paint.Material)
		if index % 2 == 1 or level >= 4 then
			local ring = curve[index + 1]:Lerp(curve[index], 0.1)
			local from = ring:Lerp(curve[index], 0.14)
			span(tool, handle, from, ring, thickness + 0.14, BRASS, Enum.Material.Metal)
		end
	end
	local mouth = curve[#curve]
	span(tool, handle, mouth, mouth + Vector3.new(-0.12, 0.22, 0), 1.35 * scale, BRASS, Enum.Material.Metal)
	span(tool, handle, curve[1], curve[1] + Vector3.new(0.35, 0.05, 0), 0.2, BRASS, Enum.Material.Metal)
	span(tool, handle, Vector3.new(0, 0, 0), Vector3.new(-0.1, 0.5, 0), 0.22, LEATHER, Enum.Material.Fabric)
	if level >= 6 then
		local eye = mouth + Vector3.new(-0.16, 0.3, 0)
		block(tool, handle, Vector3.one * 0.55, CFrame.new(eye), EMBER, Enum.Material.Neon, Enum.PartType.Ball)
	end
end

function WeaponModels.Build(weapon: Types.WeaponInfo, skin: Types.SkinInfo, level: number): Tool
	local base = DEFAULT_PAINT[weapon.Id] or DEFAULT_PAINT.war_hammer
	local paint: Paint = if skin.Id == "default" then base else { Color = skin.Color, Material = skin.Material }

	local tool = Instance.new("Tool")
	tool.RequiresHandle = true
	tool.CanBeDropped = false

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	setup(handle, WOOD, Enum.Material.Wood)
	handle.Parent = tool

	local builder = builders[weapon.Id] or builders.war_hammer
	builder(tool, handle, paint, math.clamp(math.floor(level), 1, 6))
	return tool
end

return WeaponModels
