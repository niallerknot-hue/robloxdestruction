--!strict
-- The swivel gun on a cart's front or a rowboat's bow. The swivel hangs on a Weld from the vehicle's root, which
-- is aligned with the vehicle, so each client turns the gun by changing that weld's C0.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VehicleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleData"))

local VehicleGunModel = {}

local IRON = Color3.fromRGB(62, 64, 70)
local BRASS = Color3.fromRGB(196, 154, 70)
local BREECH = Vector3.new(0.7, 0.7, 1.2)
local MUZZLE_Z = -2.5 -- from the swivel's centre
-- A cylinder's axis is its X, turned here to lie along the barrel
local ALONG_BARREL = CFrame.Angles(0, math.rad(90), 0)

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local new = Instance.new("Part")
	new.Name = name
	new.Size = size
	new.CFrame = cf
	new.Color = color
	new.Material = material
	new.CanCollide = false
	new.CanQuery = false
	new.CanTouch = false
	new.Massless = true
	new.TopSurface = Enum.SurfaceType.Smooth
	new.BottomSurface = Enum.SurfaceType.Smooth
	return new
end

local function weld(name: string, part0: BasePart, part1: BasePart)
	local joint = Instance.new("Weld")
	joint.Name = name
	joint.Part0 = part0
	joint.Part1 = part1
	joint.C0 = part0.CFrame:ToObjectSpace(part1.CFrame)
	joint.Parent = part1
end

-- `at` is the centre of the swivel, facing the vehicle's front. On an anchored vehicle the post is anchored too,
-- and the gun welded above it follows the model's pivot without being simulated.
function VehicleGunModel.Build(
	model: Model,
	root: BasePart,
	at: CFrame,
	postHeight: number,
	postColor: Color3,
	anchored: boolean
)
	local material = if anchored then Enum.Material.WoodPlanks else Enum.Material.Metal
	local postAt = at * CFrame.new(0, -(BREECH.Y + postHeight) / 2, 0)
	local post = part("GunPost", Vector3.new(0.4, postHeight, 0.4), postAt, postColor, material)
	if anchored then
		post.Anchored = true
	else
		weld("GunPostWeld", root, post)
	end
	post.Parent = model

	local swivel = part(VehicleData.Gun.SwivelName, BREECH, at, IRON, Enum.Material.Metal)
	weld("GunJoint", root, swivel)
	local muzzle = Instance.new("Attachment")
	muzzle.Name = VehicleData.Gun.MuzzleName
	muzzle.Position = Vector3.new(0, 0, MUZZLE_Z)
	muzzle.Parent = swivel
	swivel.Parent = model

	local function fitting(name: string, length: number, width: number, z: number, color: Color3)
		local size = Vector3.new(length, width, width)
		local piece = part(name, size, at * CFrame.new(0, 0, z) * ALONG_BARREL, color, Enum.Material.Metal)
		piece.Shape = Enum.PartType.Cylinder
		weld("GunWeld", swivel, piece)
		piece.Parent = model
	end
	fitting("GunBarrel", 1.9, 0.42, -1.55, IRON)
	fitting("GunBand", 0.2, 0.6, -0.75, BRASS)
	fitting("GunBand", 0.2, 0.56, MUZZLE_Z + 0.1, BRASS)
	fitting("GunKnob", 0.3, 0.35, 0.75, BRASS)
end

return VehicleGunModel
