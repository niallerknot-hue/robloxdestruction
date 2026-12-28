--!strict
-- The mine cart and the miniature of it that players carry. A cart's pivot is on the rail head in the middle, and
-- its front faces local -Z. Nothing on a cart collides, so it can't be pushed, snagged or used to fling anyone,
-- and carts pass through each other. Only the floor has weight.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RailData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailData"))
local VehicleGunModel = require(script.Parent.VehicleGunModel)

local RailCartModel = {}

local TIMBER = Color3.fromRGB(122, 84, 48)
local DARK_TIMBER = Color3.fromRGB(86, 56, 34)
local IRON = Color3.fromRGB(62, 64, 70)
local BRASS = Color3.fromRGB(196, 154, 70)

-- Height of the floor part's centre above the rail head. Its top is level with the station platforms.
RailCartModel.FloorHeight = 0.7

export type Cart = { Model: Model, Root: BasePart, Driver: VehicleSeat, Seats: { Seat | VehicleSeat } }

local function setup(part: BasePart, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material)
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function join(root: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

local function add(
	parent: Instance,
	root: BasePart,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	if shape then
		part.Shape = shape
	end
	setup(part, size, cf, color, material)
	join(root, part)
	part.Parent = parent
	return part
end

-- The tub, wheels and lamp, around a floor part whose centre is at `at`. scale 1 is the full size cart.
local function body(parent: Instance, root: BasePart, at: CFrame, scale: number)
	local function piece(
		name: string,
		size: Vector3,
		offset: Vector3,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	)
		add(parent, root, name, size * scale, at * CFrame.new(offset * scale), color, material, shape)
	end
	local w, l = RailData.CartWidth / 2, RailData.CartLength / 2
	for _, side in { -1, 1 } do
		piece("Side", Vector3.new(0.35, 1.7, l * 2), Vector3.new(side * w, 1.1, 0), TIMBER, Enum.Material.WoodPlanks)
		piece("SideRim", Vector3.new(0.55, 0.3, l * 2 + 0.3), Vector3.new(side * w, 2.05, 0), IRON, Enum.Material.Metal)
		piece("End", Vector3.new(w * 2, 1.7, 0.35), Vector3.new(0, 1.1, side * l), TIMBER, Enum.Material.WoodPlanks)
		piece("EndRim", Vector3.new(w * 2 + 0.3, 0.3, 0.55), Vector3.new(0, 2.05, side * l), IRON, Enum.Material.Metal)
		for _, z in { -l * 0.65, l * 0.65 } do
			piece(
				"Strap",
				Vector3.new(0.15, 1.9, 0.4),
				Vector3.new(side * (w + 0.22), 1.1, z),
				IRON,
				Enum.Material.Metal
			)
			piece(
				"Wheel",
				Vector3.new(0.45, 1.6, 1.6),
				Vector3.new(side * RailData.Gauge / 2, 0.1, z),
				IRON,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
	for _, z in { -l * 0.65, l * 0.65 } do
		piece("Axle", Vector3.new(RailData.Gauge, 0.3, 0.3), Vector3.new(0, 0.1, z), IRON, Enum.Material.Metal)
	end
	piece("Lamp", Vector3.new(0.8, 0.8, 0.8), Vector3.new(0, 2.6, -l), BRASS, Enum.Material.Neon)
end

local function seat(cart: Model, root: BasePart, className: "Seat" | "VehicleSeat", at: CFrame): Seat | VehicleSeat
	local chair = Instance.new(className) :: any
	setup(chair, Vector3.new(2, 0.4, 1.6), at, DARK_TIMBER, Enum.Material.WoodPlanks)
	chair.CanTouch = true -- walking into it sits down
	join(root, chair)
	chair.Parent = cart
	return chair
end

-- Returns an unparented, unanchored cart at the given rail head CFrame
function RailCartModel.Build(track: CFrame): Cart
	local model = Instance.new("Model")
	model.Name = "RailCart"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	local at = track * CFrame.new(0, RailCartModel.FloorHeight, 0)
	setup(floor, Vector3.new(RailData.CartWidth, 0.6, RailData.CartLength), at, DARK_TIMBER, Enum.Material.WoodPlanks)
	floor.Massless = false
	-- Much heavier than its riders, so they barely move the centre of mass
	floor.CustomPhysicalProperties = PhysicalProperties.new(10, 0.5, 0)
	floor.PivotOffset = CFrame.new(0, -RailCartModel.FloorHeight, 0)
	floor.Parent = model
	model.PrimaryPart = floor
	body(model, floor, at, 1)
	-- On the front rim, to the right of the lamp
	VehicleGunModel.Build(model, floor, at * CFrame.new(1.8, 3.45, -RailData.CartLength / 2), 0.9, IRON, false)

	local driver = seat(model, floor, "VehicleSeat", at * CFrame.new(0, 0.5, -2.8)) :: VehicleSeat
	driver.Name = "DriverSeat"
	driver.MaxSpeed = 0 -- RailService moves the cart, not wheels
	driver.Torque = 0
	driver.TurnSpeed = 0
	driver.HeadsUpDisplay = false
	driver:SetAttribute(RailData.SeatAttribute, true)

	local seats: { Seat | VehicleSeat } = { driver }
	for _, offset in { Vector3.new(-1.3, 0.5, 0), Vector3.new(1.3, 0.5, 0), Vector3.new(0, 0.5, 2.8) } do
		table.insert(seats, seat(model, floor, "Seat", at * CFrame.new(offset)))
	end

	return { Model = model, Root = floor, Driver = driver, Seats = seats }
end

-- The tool a player carries while their cart isn't on the track
function RailCartModel.BuildTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = RailData.ToolName
	tool.ToolTip = "Place it on the track"
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0, -0.3, 0.4)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	setup(handle, Vector3.new(1.4, 0.2, 2.2), CFrame.identity, DARK_TIMBER, Enum.Material.WoodPlanks)
	handle.Parent = tool
	body(tool, handle, handle.CFrame, 0.25)
	return tool
end

return RailCartModel
