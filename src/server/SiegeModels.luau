--!strict
-- Builds the siege engines from parts. The pivot is at ground level in the middle and the front faces local -Z.
-- Every part is anchored and can't be touched, hit or collided with, so an engine never traps or blocks anyone.
-- The client animates each Arm: the ram's log swings and the throwing arms turn about their pivot's X axis, and
-- the ballista's string and bolt slide 2.5 studs forward.

-- HalfWidth and HalfLength are the box SiegeService keeps clear of walls. It's a little narrower than the widest
-- wheels, so engines still fit between bridge parapets. RamStrike is where the ram lands, relative to the pivot.
export type Spec = { HalfWidth: number, HalfLength: number, RamStrike: Vector3? }

local SiegeModels = {}

SiegeModels.Specs = {
	battering_ram = { HalfWidth = 4, HalfLength = 7, RamStrike = Vector3.new(0, 4, -9.5) },
	ballista = { HalfWidth = 3.8, HalfLength = 6 },
	catapult = { HalfWidth = 4.1, HalfLength = 6.5 },
	trebuchet = { HalfWidth = 4.2, HalfLength = 8 },
} :: { [string]: Spec }

local TIMBER = Color3.fromRGB(122, 84, 48)
local DARK_TIMBER = Color3.fromRGB(86, 56, 34)
local PALE_TIMBER = Color3.fromRGB(160, 118, 72)
local IRON = Color3.fromRGB(62, 64, 70)
local ROPE = Color3.fromRGB(184, 160, 112)
local STONE = Color3.fromRGB(122, 120, 114)
local HIDE = Color3.fromRGB(128, 78, 52)
local RED = Color3.fromRGB(150, 36, 30)

local function setup(part: BasePart, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material)
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function block(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	setup(part, name, size, cf, color, material or Enum.Material.Wood)
	part.Parent = parent
	return part
end

-- A cylinder lies along its local X axis
local function cylinder(
	parent: Instance,
	name: string,
	length: number,
	diameter: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	setup(part, name, Vector3.new(length, diameter, diameter), cf, color, material or Enum.Material.Wood)
	part.Parent = parent
	return part
end

-- A straight timber or rope from a to b
local function beam(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material?
): Part
	local length = (b - a).Magnitude
	local up = if math.abs((b - a).Unit.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis
	local cf = CFrame.lookAt((a + b) / 2, b, up)
	return block(parent, name, Vector3.new(thickness, thickness, length), cf, color, material)
end

-- Wooden disc, iron tyre, hub and two spokes on each corner
local function wheels(model: Model, x: number, z: number, diameter: number)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local centre = CFrame.new(sx * x, diameter / 2, sz * z)
			cylinder(model, "Tyre", 0.7, diameter, centre, IRON, Enum.Material.Metal)
			cylinder(model, "Wheel", 0.9, diameter - 0.5, centre, TIMBER, Enum.Material.WoodPlanks)
			cylinder(model, "Hub", 1.4, diameter * 0.28, centre, IRON, Enum.Material.Metal)
			for _, angle in { 45, -45 } do
				local spoke = centre * CFrame.Angles(math.rad(angle), 0, 0)
				block(model, "Spoke", Vector3.new(1.05, diameter - 0.6, 0.35), spoke, DARK_TIMBER)
			end
		end
	end
end

-- Two long sills, cross beams and iron axles
local function chassis(model: Model, width: number, length: number, y: number, wheelZ: number, wheelY: number)
	for _, sx in { -1, 1 } do
		block(model, "Sill", Vector3.new(0.9, 0.9, length), CFrame.new(sx * width / 2, y, 0), TIMBER)
	end
	for _, z in { -length / 2 + 0.6, 0, length / 2 - 0.6 } do
		block(model, "CrossBeam", Vector3.new(width + 0.9, 0.7, 0.8), CFrame.new(0, y + 0.1, z), DARK_TIMBER)
	end
	for _, sz in { -1, 1 } do
		cylinder(model, "Axle", width + 2.4, 0.5, CFrame.new(0, wheelY, sz * wheelZ), IRON, Enum.Material.Metal)
	end
end

local function seat(model: Model, at: Vector3)
	local driver = Instance.new("VehicleSeat")
	setup(driver, "SiegeSeat", Vector3.new(2, 0.5, 2), CFrame.new(at), DARK_TIMBER, Enum.Material.WoodPlanks)
	driver.MaxSpeed = 0 -- SiegeService moves the engine, not wheels
	driver.Torque = 0
	driver.TurnSpeed = 0
	driver.HeadsUpDisplay = false
	driver:SetAttribute("SiegeSeat", true)
	driver.Parent = model
	block(model, "SeatBack", Vector3.new(2, 1.6, 0.3), CFrame.new(at + Vector3.new(0, 0.9, 1.1)), TIMBER)
	local deck = CFrame.new(at + Vector3.new(0, -0.45, 0))
	block(model, "SeatDeck", Vector3.new(2.4, 0.4, 2.6), deck, PALE_TIMBER, Enum.Material.WoodPlanks)
end

local function muzzle(part: BasePart, at: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = "Muzzle"
	attachment.Parent = part
	attachment.Position = part.CFrame:PointToObjectSpace(at)
end

-- The moving part. Its pivot is its PrimaryPart, an axle at the hinge, so it follows the engine.
local function arm(model: Model, hinge: Vector3, hingeLength: number): Model
	local moving = Instance.new("Model")
	moving.Name = "Arm"
	local axle = cylinder(moving, "Hinge", hingeLength, 0.6, CFrame.new(hinge), IRON, Enum.Material.Metal)
	moving.PrimaryPart = axle
	moving.Parent = model
	return moving
end

local function batteringRam(model: Model)
	chassis(model, 6.4, 12, 1.7, 4.2, 1.5)
	wheels(model, 4.1, 4.2, 3)
	for _, sx in { -1, 1 } do
		for _, z in { -4.5, 2.5 } do
			block(model, "Post", Vector3.new(0.7, 6.4, 0.7), CFrame.new(sx * 3.2, 5.3, z), DARK_TIMBER)
		end
		beam(model, "Eave", Vector3.new(sx * 3.2, 8.5, -5.4), Vector3.new(sx * 3.2, 8.5, 3.4), 0.6, TIMBER)
		-- Hide-covered roof sloping down from the ridge
		local tilt = CFrame.Angles(0, 0, -sx * math.rad(30))
		local slope = CFrame.new(sx * 1.85, 9.55, -1) * tilt
		block(model, "Roof", Vector3.new(4.4, 0.35, 9.4), slope, HIDE, Enum.Material.Fabric)
		for _, z in { -4.4, -1, 2.4 } do
			local strap = CFrame.new(sx * 1.85, 9.75, z) * tilt
			block(model, "RoofStrap", Vector3.new(4.5, 0.15, 0.4), strap, IRON, Enum.Material.Metal)
		end
	end
	local ridge = block(model, "Ridge", Vector3.new(0.7, 0.7, 9.6), CFrame.new(0, 10.65, -1), DARK_TIMBER)
	for _, z in { -4.5, 2.5 } do
		block(model, "Tie", Vector3.new(7, 0.6, 0.6), CFrame.new(0, 8.5, z), TIMBER)
		block(model, "KingPost", Vector3.new(0.4, 2, 0.4), CFrame.new(0, 9.5, z), DARK_TIMBER)
	end
	seat(model, Vector3.new(0, 2.6, 5.4))
	muzzle(ridge, Vector3.new(0, 4, -7.5))

	-- The log hangs on long ropes from the ridge, so it swings like a pendulum
	local hinge = Vector3.new(0, 10.1, -1)
	local log = arm(model, hinge, 1.4)
	cylinder(log, "Log", 12, 1.8, CFrame.new(0, 4, -0.6) * CFrame.Angles(0, math.rad(90), 0), TIMBER)
	block(log, "IronHead", Vector3.new(2.2, 2.2, 1.2), CFrame.new(0, 4, -6.9), IRON, Enum.Material.Metal)
	for _, z in { -5.4, -1, 4 } do
		local band = CFrame.new(0, 4, z) * CFrame.Angles(0, math.rad(90), 0)
		cylinder(log, "Band", 0.4, 2, band, IRON, Enum.Material.Metal)
	end
	for _, z in { -3.6, 1.8 } do
		beam(log, "Rope", hinge, Vector3.new(0, 4.8, z), 0.25, ROPE, Enum.Material.Fabric)
	end
end

local function ballista(model: Model)
	chassis(model, 4.8, 10, 1.6, 3.4, 1.3)
	wheels(model, 3.6, 3.4, 2.6)
	for _, sx in { -1, 1 } do
		block(model, "Stand", Vector3.new(0.7, 2.2, 0.8), CFrame.new(sx * 1.2, 2.9, -1), DARK_TIMBER)
		beam(model, "Brace", Vector3.new(sx * 2.2, 2, 1.6), Vector3.new(sx * 1.2, 3.6, -1), 0.45, TIMBER)
		-- Twisted rope drums that power the bow arms
		local upright = CFrame.Angles(0, 0, math.rad(90))
		cylinder(model, "Torsion", 2.2, 1, CFrame.new(sx * 1.2, 4.4, -3.8) * upright, ROPE, Enum.Material.Fabric)
		for _, y in { 3.3, 5.5 } do
			local cap = CFrame.new(sx * 1.2, y, -3.8) * upright
			cylinder(model, "DrumCap", 0.25, 1.3, cap, IRON, Enum.Material.Metal)
		end
		beam(model, "BowArm", Vector3.new(sx * 1.4, 4.4, -3.8), Vector3.new(sx * 4.6, 4.4, -2.4), 0.55, DARK_TIMBER)
		cylinder(model, "BowTip", 0.4, 0.75, CFrame.new(sx * 4.6, 4.4, -2.4), IRON, Enum.Material.Metal)
	end
	local stock = block(model, "Stock", Vector3.new(1.2, 0.8, 10), CFrame.new(0, 3.85, -0.8), TIMBER)
	block(model, "Groove", Vector3.new(0.35, 0.15, 9.6), CFrame.new(0, 4.3, -0.8), DARK_TIMBER)
	block(model, "BowFrame", Vector3.new(3.6, 0.5, 0.8), CFrame.new(0, 3.3, -3.8), DARK_TIMBER)
	for _, z in { -5.5, -1.5, 3 } do
		block(model, "IronBand", Vector3.new(1.4, 1, 0.3), CFrame.new(0, 3.85, z), IRON, Enum.Material.Metal)
	end
	cylinder(model, "Windlass", 2.6, 0.9, CFrame.new(0, 3.9, 3.4), PALE_TIMBER)
	for _, sx in { -1, 1 } do
		local handle = CFrame.new(sx * 1.45, 3.9, 3.4)
		block(model, "Handle", Vector3.new(0.25, 1.8, 0.25), handle, IRON, Enum.Material.Metal)
	end
	seat(model, Vector3.new(0, 2.5, 4.8))
	muzzle(stock, Vector3.new(0, 4.6, -5.8))

	-- Drawn back at rest. The client slides all of this forward to loose.
	local bowString = arm(model, Vector3.new(0, 4.4, 0.4), 0.5)
	for _, sx in { -1, 1 } do
		beam(bowString, "String", Vector3.new(sx * 4.6, 4.4, -2.4), Vector3.new(0, 4.4, 0.4), 0.15, ROPE)
	end
	beam(bowString, "Bolt", Vector3.new(0, 4.6, 0.4), Vector3.new(0, 4.6, -5.4), 0.3, PALE_TIMBER)
	block(bowString, "BoltHead", Vector3.new(0.55, 0.55, 0.9), CFrame.new(0, 4.6, -5.8), IRON, Enum.Material.Metal)
	block(bowString, "Fletching", Vector3.new(0.12, 0.8, 0.8), CFrame.new(0, 4.6, 0), RED, Enum.Material.Fabric)
end

local function catapult(model: Model)
	chassis(model, 6.2, 11.5, 1.8, 4, 1.6)
	wheels(model, 4.1, 4, 3.2)
	for _, sx in { -1, 1 } do
		block(model, "Upright", Vector3.new(0.9, 6, 0.9), CFrame.new(sx * 2.4, 5, -1.8), DARK_TIMBER)
		beam(model, "Brace", Vector3.new(sx * 2.6, 2.2, -5), Vector3.new(sx * 2.4, 6.6, -2), 0.6, TIMBER)
		beam(model, "RearBrace", Vector3.new(sx * 2.6, 2.2, 2), Vector3.new(sx * 2.4, 5.4, -1.6), 0.5, TIMBER)
		-- Rope skein around the axle
		cylinder(model, "Skein", 1.3, 1.5, CFrame.new(sx * 1.4, 3.1, 0.2), ROPE, Enum.Material.Fabric)
		cylinder(model, "SkeinCap", 0.3, 1.9, CFrame.new(sx * 2.4, 3.1, 0.2), IRON, Enum.Material.Metal)
		block(model, "AxleBlock", Vector3.new(0.9, 1.6, 1.4), CFrame.new(sx * 3.1, 2.8, 0.2), DARK_TIMBER)
	end
	block(model, "Stop", Vector3.new(5.8, 0.9, 0.9), CFrame.new(0, 8, -1.8), TIMBER)
	local pad = block(model, "StopPad", Vector3.new(2.4, 1.1, 1.1), CFrame.new(0, 8, -1.75), HIDE, Enum.Material.Fabric)
	cylinder(model, "Winch", 5, 0.8, CFrame.new(0, 2.7, 4.6), PALE_TIMBER)
	seat(model, Vector3.new(2.2, 2.8, 3))
	muzzle(pad, Vector3.new(0, 10, -1.5))

	-- At rest the arm is winched down towards the back
	local hinge = Vector3.new(0, 3.1, 0.2)
	local throwing = arm(model, hinge, 5.6)
	local tip = Vector3.new(0, 4.4, 6.4)
	beam(throwing, "ThrowArm", hinge, tip, 0.8, TIMBER)
	for _, fraction in { 0.3, 0.7 } do
		local at = CFrame.new(hinge:Lerp(tip, fraction))
		block(throwing, "ArmBand", Vector3.new(1, 1, 0.3), at, IRON, Enum.Material.Metal)
	end
	block(throwing, "Bucket", Vector3.new(2.2, 0.4, 2.2), CFrame.new(tip), DARK_TIMBER, Enum.Material.WoodPlanks)
	for _, sx in { -1, 1 } do
		local rim = CFrame.new(tip + Vector3.new(sx, 0.5, 0))
		block(throwing, "BucketRim", Vector3.new(0.25, 0.8, 2.2), rim, DARK_TIMBER)
	end
	local at = CFrame.new(tip + Vector3.new(0, 1, 0))
	local boulder = block(throwing, "Boulder", Vector3.new(1.8, 1.8, 1.8), at, STONE, Enum.Material.Slate)
	boulder.Shape = Enum.PartType.Ball
end

local function trebuchet(model: Model)
	chassis(model, 6.4, 15, 1.9, 5.6, 1.7)
	wheels(model, 4.2, 5.6, 3.4)
	local hinge = Vector3.new(0, 15, 0)
	for _, sx in { -1, 1 } do
		local top = Vector3.new(sx * 2.6, 15.4, 0)
		beam(model, "LegFront", Vector3.new(sx * 3.2, 2.2, -5.5), top, 1, DARK_TIMBER)
		beam(model, "LegBack", Vector3.new(sx * 3.2, 2.2, 5.5), top, 1, DARK_TIMBER)
		beam(model, "Upright", Vector3.new(sx * 3.1, 2.2, 0), top, 0.9, TIMBER)
		beam(model, "Cross", Vector3.new(sx * 3.05, 8, -3.1), Vector3.new(sx * 3.05, 8, 3.1), 0.7, TIMBER)
		block(model, "AxleCap", Vector3.new(1.2, 1.4, 1.4), CFrame.new(top), IRON, Enum.Material.Metal)
	end
	-- A banner post at the top of one side
	block(model, "Mast", Vector3.new(0.35, 6, 0.35), CFrame.new(2.6, 19, 0), DARK_TIMBER)
	block(model, "Pennant", Vector3.new(0.15, 1.4, 2.8), CFrame.new(2.6, 21.2, 1.55), RED, Enum.Material.Fabric)
	local trough =
		block(model, "Trough", Vector3.new(1.6, 0.4, 11), CFrame.new(0, 2.3, 2), PALE_TIMBER, Enum.Material.WoodPlanks)
	cylinder(model, "Winch", 5.6, 1, CFrame.new(0, 3.2, -4.8), PALE_TIMBER)
	for _, sx in { -1, 1 } do
		block(model, "WinchPost", Vector3.new(0.6, 1.8, 0.7), CFrame.new(sx * 2.7, 3, -4.8), DARK_TIMBER)
	end
	seat(model, Vector3.new(1.6, 2.9, 5))
	muzzle(trough, Vector3.new(0, 21, -1))

	-- Long end down and back with the sling, short end up and forward carrying the counterweight
	local throwing = arm(model, hinge, 6.4)
	local tip = Vector3.new(0, 3.2, 7.4)
	local short = Vector3.new(0, 19.4, -2.7)
	beam(throwing, "ThrowArm", short, tip, 1.1, TIMBER)
	for _, fraction in { 0.15, 0.45, 0.75 } do
		local at = CFrame.new(hinge:Lerp(tip, fraction))
		block(throwing, "ArmBand", Vector3.new(1.35, 1.35, 0.4), at, IRON, Enum.Material.Metal)
	end
	for _, sx in { -1, 1 } do
		beam(throwing, "SlingRope", tip, Vector3.new(sx * 0.4, 2.8, 2.5), 0.2, ROPE, Enum.Material.Fabric)
	end
	local weightAt = CFrame.new(0, 18.4, -2.7)
	block(throwing, "Counterweight", Vector3.new(3.6, 3.2, 2.8), weightAt, STONE, Enum.Material.Cobblestone)
	for _, y in { -1.1, 1.1 } do
		local band = weightAt * CFrame.new(0, y, 0)
		block(throwing, "WeightBand", Vector3.new(3.8, 0.35, 3), band, IRON, Enum.Material.Metal)
	end
	local stone =
		block(throwing, "Stone", Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 3.5, 2.5), STONE, Enum.Material.Slate)
	stone.Shape = Enum.PartType.Ball
end

local builders: { [string]: (Model) -> () } = {
	battering_ram = batteringRam,
	ballista = ballista,
	catapult = catapult,
	trebuchet = trebuchet,
}

-- Returns an unparented engine standing at the origin
function SiegeModels.Build(engineId: string): Model
	local builder = builders[engineId]
	assert(builder, "unknown siege engine")
	local model = Instance.new("Model")
	model.Name = engineId
	model:SetAttribute("SiegeEngineId", engineId)
	model.WorldPivot = CFrame.identity
	builder(model)
	return model
end

return SiegeModels
