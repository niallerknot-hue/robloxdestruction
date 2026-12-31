--!strict
-- The blocky medieval helpers, built from parts and posed by CFrame. A rig faces -Z with its feet at the origin.
-- Parts never collide and are invisible to raycasts and overlap queries, so they can't block or catch anything.

local CrewRig = {}

-- "Body", "Head", "ArmL", "ArmR", "LegL" or "LegR"
type Joint = string

-- Angles swing forward and up from hanging straight down, in radians. Lean tips the upper body forward.
export type Pose = { ArmL: number, ArmR: number, LegL: number, LegR: number, Lean: number, Bob: number }

export type Rig = {
	Model: Model,
	Head: BasePart,
	Height: number,
	Scale: number,
	Parts: { BasePart },
	Joints: { Joint },
	Offsets: { CFrame }, -- from the joint
}

local PIVOTS: { [Joint]: Vector3 } = {
	Body = Vector3.new(0, 2, 0),
	Head = Vector3.new(0, 4, 0),
	ArmL = Vector3.new(-1.2, 3.8, 0),
	ArmR = Vector3.new(1.2, 3.8, 0),
	LegL = Vector3.new(-0.45, 2, 0),
	LegR = Vector3.new(0.45, 2, 0),
}

local SKIN = Color3.fromRGB(225, 180, 145)
local OGRE_SKIN = Color3.fromRGB(105, 150, 70)
local WOOD = Color3.fromRGB(110, 75, 45)
local IRON = Color3.fromRGB(85, 85, 92)
local LEATHER = Color3.fromRGB(105, 70, 40)
local STRAW = Color3.fromRGB(215, 180, 90)
local BLACK = Color3.fromRGB(30, 25, 25)

type Add = (
	joint: Joint,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
) -> BasePart

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- Legs, boots, torso, arms, hands, head and eyes
local function body(add: Add, tunic: Color3, legs: Color3, skin: Color3): BasePart
	for _, leg in { "LegL", "LegR" } do
		add(leg, Vector3.new(0.8, 1.6, 0.8), at(0, -0.8, 0), legs)
		add(leg, Vector3.new(0.85, 0.45, 1.05), at(0, -1.77, -0.1), LEATHER)
	end
	add("Body", Vector3.new(1.8, 2, 1), at(0, 1, 0), tunic, Enum.Material.Fabric)
	for _, arm in { "ArmL", "ArmR" } do
		add(arm, Vector3.new(0.6, 1.5, 0.65), at(0, -0.6, 0), tunic, Enum.Material.Fabric)
		add(arm, Vector3.new(0.5, 0.55, 0.55), at(0, -1.6, 0), skin)
	end
	local head = add("Head", Vector3.new(1.2, 1.2, 1.2), at(0, 0.6, 0), skin)
	for _, side in { -0.27, 0.27 } do
		add("Head", Vector3.new(0.18, 0.2, 0.1), at(side, 0.75, -0.62), BLACK)
	end
	return head
end

local OUTFITS: { [string]: (Add) -> BasePart } = {}

-- Straw hat and cudgel
function OUTFITS.peasant(add: Add): BasePart
	local head = body(add, Color3.fromRGB(150, 105, 70), Color3.fromRGB(95, 80, 60), SKIN)
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	add("Head", Vector3.new(0.18, 2.4, 2.4), at(0, 1.25, 0) * flat, STRAW, Enum.Material.Grass, Enum.PartType.Cylinder)
	add("Head", Vector3.new(0.5, 1.2, 1.2), at(0, 1.55, 0) * flat, STRAW, Enum.Material.Grass, Enum.PartType.Cylinder)
	add("Body", Vector3.new(1.9, 0.25, 1.1), at(0, 0.3, 0), STRAW)
	add("ArmR", Vector3.new(0.3, 0.3, 1.8), at(0, -1.65, -0.8), WOOD, Enum.Material.Wood)
	add("ArmR", Vector3.new(0.65, 0.65, 0.9), at(0, -1.65, -1.95), WOOD, Enum.Material.Wood)
	return head
end

-- Apron, flat cap and pick
function OUTFITS.stonemason(add: Add): BasePart
	local head = body(add, Color3.fromRGB(140, 140, 135), Color3.fromRGB(80, 75, 70), SKIN)
	add("Body", Vector3.new(1.4, 2, 0.15), at(0, 0.5, -0.57), Color3.fromRGB(215, 195, 150), Enum.Material.Fabric)
	add("Head", Vector3.new(1.35, 0.35, 1.45), at(0, 1.35, -0.1), Color3.fromRGB(105, 100, 90), Enum.Material.Fabric)
	add("ArmR", Vector3.new(0.25, 0.25, 2.3), at(0, -1.65, -0.95), WOOD, Enum.Material.Wood)
	add("ArmR", Vector3.new(0.3, 1.2, 0.35), at(0, -2.05, -2.05), IRON, Enum.Material.Metal)
	add("ArmR", Vector3.new(0.3, 0.9, 0.35), at(0, -1.2, -2.05), IRON, Enum.Material.Metal)
	return head
end

-- Bald, bearded, leather apron and sledge
function OUTFITS.blacksmith(add: Add): BasePart
	local head = body(add, Color3.fromRGB(65, 55, 60), Color3.fromRGB(50, 45, 45), SKIN)
	add("Body", Vector3.new(1.6, 2.3, 0.18), at(0, 0.4, -0.58), LEATHER, Enum.Material.Leather)
	add("Head", Vector3.new(1.05, 0.7, 0.35), at(0, 0.15, -0.65), Color3.fromRGB(80, 45, 25), Enum.Material.Fabric)
	add("Head", Vector3.new(1.25, 0.2, 1.25), at(0, 1.05, 0), Color3.fromRGB(150, 45, 35), Enum.Material.Fabric)
	add("ArmR", Vector3.new(0.3, 0.3, 2.5), at(0, -1.65, -1.05), WOOD, Enum.Material.Wood)
	add("ArmR", Vector3.new(0.9, 1.5, 0.9), at(0, -1.65, -2.4), IRON, Enum.Material.Metal)
	return head
end

-- Leather helmet, powder pots on belt and back, one in hand
function OUTFITS.sapper(add: Add): BasePart
	local head = body(add, Color3.fromRGB(70, 90, 60), Color3.fromRGB(60, 50, 40), SKIN)
	local pot = Color3.fromRGB(60, 45, 40)
	add("Head", Vector3.new(1.4, 0.55, 1.4), at(0, 1.3, 0), LEATHER, Enum.Material.Leather)
	add("Head", Vector3.new(1.55, 0.18, 1.55), at(0, 1.05, 0), IRON, Enum.Material.Metal)
	add("Body", Vector3.new(1.9, 0.25, 1.1), at(0, 0.3, 0), LEATHER)
	for _, x in { -0.65, 0.65 } do
		add("Body", Vector3.one * 0.6, at(x, 0.1, -0.65), pot, nil, Enum.PartType.Ball)
	end
	add("Body", Vector3.new(1.3, 1.3, 0.7), at(0, 1.2, 0.85), LEATHER, Enum.Material.Leather)
	add("Body", Vector3.one * 0.7, at(0, 2.1, 0.85), pot, nil, Enum.PartType.Ball)
	add("ArmR", Vector3.one * 0.85, at(0, -2.05, -0.2), pot, nil, Enum.PartType.Ball)
	return head
end

-- Green, big-bellied and tusked, with fists like boulders
function OUTFITS.ogre(add: Add): BasePart
	local head = body(add, OGRE_SKIN, Color3.fromRGB(80, 110, 55), OGRE_SKIN)
	add("Body", Vector3.new(2, 1.3, 1.5), at(0, 0.8, -0.2), OGRE_SKIN)
	add("Body", Vector3.new(2.1, 0.8, 1.65), at(0, 0.05, -0.15), LEATHER, Enum.Material.Leather)
	for _, side in { -0.3, 0.3 } do
		add("Head", Vector3.new(0.18, 0.45, 0.15), at(side, 0.3, -0.66), Color3.fromRGB(240, 235, 210))
	end
	add("Head", Vector3.new(1.3, 0.25, 0.25), at(0, 0.98, -0.62), Color3.fromRGB(70, 100, 45))
	for _, arm in { "ArmL", "ArmR" } do
		add(arm, Vector3.new(0.95, 0.95, 0.95), at(0, -1.85, 0), OGRE_SKIN)
	end
	return head
end

function CrewRig.Build(workerId: string, scale: number): Rig
	local model = Instance.new("Model")
	model.Name = "Crew_" .. workerId
	local parts: { BasePart } = {}
	local joints: { Joint } = {}
	local offsets: { CFrame } = {}

	local function add(
		joint: Joint,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): BasePart
		local part = Instance.new("Part")
		if shape then
			part.Shape = shape
		end
		part.Size = size * scale
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = size.X * size.Y > 1.5
		part.Parent = model
		table.insert(parts, part)
		table.insert(joints, joint)
		table.insert(offsets, offset.Rotation + offset.Position * scale)
		return part
	end

	local head = (OUTFITS[workerId] or OUTFITS.peasant)(add)
	return {
		Model = model,
		Head = head,
		Height = 6 * scale,
		Scale = scale,
		Parts = parts,
		Joints = joints,
		Offsets = offsets,
	}
end

-- Appends this rig's parts and their places to the lists for one BulkMoveTo
function CrewRig.Pose(rig: Rig, root: CFrame, pose: Pose, parts: { BasePart }, frames: { CFrame })
	local scale = rig.Scale
	local hips = root * CFrame.new(0, (PIVOTS.Body.Y + pose.Bob) * scale, 0)
	local upper = hips * CFrame.Angles(-pose.Lean, 0, 0)

	local function joint(name: Joint, angle: number): CFrame
		return upper * CFrame.new((PIVOTS[name] - PIVOTS.Body) * scale) * CFrame.Angles(angle, 0, 0)
	end

	local places: { [Joint]: CFrame } = {
		Body = upper,
		Head = joint("Head", pose.Lean * 0.6),
		ArmL = joint("ArmL", pose.ArmL),
		ArmR = joint("ArmR", pose.ArmR),
		LegL = root * CFrame.new(PIVOTS.LegL * scale) * CFrame.Angles(pose.LegL, 0, 0),
		LegR = root * CFrame.new(PIVOTS.LegR * scale) * CFrame.Angles(pose.LegR, 0, 0),
	}
	for index, part in rig.Parts do
		table.insert(parts, part)
		table.insert(frames, places[rig.Joints[index]] * rig.Offsets[index])
	end
end

return CrewRig
