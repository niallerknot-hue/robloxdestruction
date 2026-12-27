--!strict
-- The hot air balloon. Its pivot is on the ground under the middle of the basket and its front faces local -Z.
-- Only the basket floor has weight. The envelope is a closed shell of overlapping collidable panels, so shots,
-- which skip parts that can be walked through, hit it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalloonData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BalloonData"))

local BalloonModel = {}

local WICKER = Color3.fromRGB(168, 122, 68)
local DARK_WICKER = Color3.fromRGB(112, 78, 44)
local ROPE = Color3.fromRGB(184, 160, 112)
local IRON = Color3.fromRGB(62, 64, 70)
local BRASS = Color3.fromRGB(196, 154, 70)

BalloonModel.Colors = {
	Color3.fromRGB(220, 36, 40),
	Color3.fromRGB(255, 238, 196),
	Color3.fromRGB(24, 112, 208),
	Color3.fromRGB(255, 184, 24),
}

BalloonModel.HalfBasket = 8
BalloonModel.FloorHeight = 0.6 -- centre of the floor part; its top is 1 above the ground
BalloonModel.MouthHeight = 16 -- bottom of the envelope

-- The envelope's outline: radius at each height above its mouth
BalloonModel.Profile = {
	{ 0, 5 },
	{ 10, 15 },
	{ 22, 21.3 },
	{ 36, 21.8 },
	{ 49, 16 },
	{ 58.5, 5 },
}
local PANELS = 12 -- gores round the envelope
local SKIN = 0.3 -- thickness of the envelope

export type Balloon = {
	Model: Model,
	Root: BasePart,
	Helm: VehicleSeat,
	Seats: { Seat | VehicleSeat },
	Gate: { BasePart },
	Flames: { ParticleEmitter },
	Envelope: { BasePart },
}

local function setup(part: BasePart, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material)
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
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
	model: Model,
	root: BasePart,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	setup(part, size, cf, color, material)
	join(root, part)
	part.Parent = model
	return part
end

-- A rope from a to b that nothing collides with
local function rope(model: Model, root: BasePart, at: CFrame, a: Vector3, b: Vector3)
	local from, to = at * a, at * b
	local part = add(
		model,
		root,
		"Rope",
		Vector3.new(0.25, 0.25, (to - from).Magnitude),
		CFrame.lookAt((from + to) / 2, to),
		ROPE,
		Enum.Material.Fabric
	)
	part.CanCollide = false
end

local function seat(model: Model, root: BasePart, className: "Seat" | "VehicleSeat", at: CFrame): Seat | VehicleSeat
	local chair = Instance.new(className) :: any
	setup(chair, Vector3.new(2, 0.4, 2), at, DARK_WICKER, Enum.Material.WoodPlanks)
	chair.CanTouch = true
	chair.CanCollide = false
	join(root, chair)
	chair.Parent = model
	return chair
end

local function basket(model: Model, root: BasePart, at: CFrame): { BasePart }
	local half = BalloonModel.HalfBasket
	local gate: { BasePart } = {}
	local function wall(name: string, size: Vector3, offset: Vector3): Part
		add(
			model,
			root,
			"Rim",
			Vector3.new(size.X + 0.3, 0.4, size.Z + 0.3),
			at * CFrame.new(offset.X, 4.4, offset.Z),
			DARK_WICKER,
			Enum.Material.Wood
		)
		return add(model, root, name, size, at * CFrame.new(offset), WICKER, Enum.Material.WoodPlanks)
	end
	-- Walls 3.4 high above the floor, with a gate in the back one
	wall("Wall", Vector3.new(half * 2, 3.4, 0.6), Vector3.new(0, 2.7, -half + 0.3))
	for _, side in { -1, 1 } do
		wall("Wall", Vector3.new(0.6, 3.4, half * 2), Vector3.new(side * (half - 0.3), 2.7, 0))
		wall("Wall", Vector3.new(half - 3, 3.4, 0.6), Vector3.new(side * (half + 3) / 2, 2.7, half - 0.3))
		for _, z in { -1, 1 } do
			local post = at * CFrame.new(side * (half - 0.3), 2.8, z * (half - 0.3))
			add(model, root, "Corner", Vector3.new(0.9, 3.8, 0.9), post, DARK_WICKER, Enum.Material.Wood)
		end
	end
	local door = add(
		model,
		root,
		"Gate",
		Vector3.new(6, 3.4, 0.4),
		at * CFrame.new(0, 2.7, half - 0.3),
		DARK_WICKER,
		Enum.Material.WoodPlanks
	)
	table.insert(gate, door)
	return gate
end

-- Flat gores in coloured stripes. Each piece is an exact trapezoid, a rectangle with a wedge either side, so
-- neighbours meet edge to edge and the shell is closed.
local function envelope(model: Model, root: BasePart, at: CFrame): { BasePart }
	local parts: { BasePart } = {}
	local profile = BalloonModel.Profile
	local halfAngle = math.pi / PANELS
	local function piece(part: BasePart, size: Vector3, cf: CFrame, color: Color3)
		part.Name = "Panel"
		setup(part, size, cf, color, Enum.Material.SmoothPlastic)
		join(root, part)
		part.Parent = model
		table.insert(parts, part)
	end
	for ring = 1, #profile - 1 do
		local h0, r0 = profile[ring][1], profile[ring][2]
		local h1, r1 = profile[ring + 1][1], profile[ring + 1][2]
		-- The profile gives the radius at the gore edges; the middle of a flat gore is a little further in
		local m0, m1 = r0 * math.cos(halfAngle), r1 * math.cos(halfAngle)
		local w0, w1 = 2 * r0 * math.sin(halfAngle), 2 * r1 * math.sin(halfAngle)
		local dh, dr = h1 - h0, m1 - m0
		local slant = math.sqrt(dh * dh + dr * dr)
		-- Nearly parallel sides are one rectangle
		local tapered = math.abs(w1 - w0) > 0.4
		local width = if tapered then math.min(w0, w1) else math.max(w0, w1)
		local side = math.abs(w1 - w0) / 2
		for index = 1, PANELS do
			local angle = (index - 1) / PANELS * math.pi * 2
			local radial = Vector3.new(math.sin(angle), 0, math.cos(angle))
			local up = (radial * dr + Vector3.yAxis * dh) / slant
			local out = (radial * dh - Vector3.yAxis * dr) / slant
			local across = up:Cross(out)
			local centre = radial * (m0 + m1) / 2 + Vector3.new(0, BalloonModel.MouthHeight + (h0 + h1) / 2, 0)
			local color = BalloonModel.Colors[(index - 1) % #BalloonModel.Colors + 1]
			piece(
				Instance.new("Part"),
				Vector3.new(width, slant, SKIN),
				at * CFrame.fromMatrix(centre, across, up, out),
				color
			)
			if tapered then
				-- A wedge's right angle is at its bottom back, so it is turned to sit against the rectangle
				local tall = if w0 > w1 then up else -up
				for _, hand in { -1, 1 } do
					local back = -across * hand
					local position = centre + across * hand * (width + side) / 2
					local cf = CFrame.fromMatrix(position, tall:Cross(back), tall, back)
					piece(Instance.new("WedgePart"), Vector3.new(SKIN, slant, side), at * cf, color)
				end
			end
		end
	end
	local top = profile[#profile]
	local cap = Instance.new("Part")
	cap.Shape = Enum.PartType.Cylinder
	piece(
		cap,
		Vector3.new(0.5, top[2] * 2, top[2] * 2),
		at * CFrame.new(0, BalloonModel.MouthHeight + top[1], 0) * CFrame.Angles(0, 0, math.rad(90)),
		BRASS
	)
	cap.Name = "Crown"
	return parts
end

local function burner(model: Model, root: BasePart, at: CFrame): { ParticleEmitter }
	local flames: { ParticleEmitter } = {}
	local half = BalloonModel.HalfBasket
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			-- Frame legs from the corners to the burner, then ropes on to the mouth of the envelope
			rope(
				model,
				root,
				at,
				Vector3.new(x * (half - 0.5), 4.4, z * (half - 0.5)),
				Vector3.new(x * 1.6, 11.5, z * 1.6)
			)
			rope(
				model,
				root,
				at,
				Vector3.new(x * (half - 0.5), 4.4, z * (half - 0.5)),
				Vector3.new(x * 3.5, BalloonModel.MouthHeight, z * 3.5)
			)
		end
		local can = at * CFrame.new(x * 0.9, 11.8, 0)
		local burnerCan = add(model, root, "Burner", Vector3.new(1.3, 1.2, 1.3), can, IRON, Enum.Material.Metal)
		burnerCan.CanCollide = false
		local flame = Instance.new("ParticleEmitter")
		flame.Name = "Flame"
		flame.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110), Color3.fromRGB(255, 90, 20))
		flame.Size = NumberSequence.new(1.6, 0.2)
		flame.Transparency = NumberSequence.new(0.2, 1)
		flame.Lifetime = NumberRange.new(0.25, 0.5)
		flame.Speed = NumberRange.new(9, 13)
		flame.SpreadAngle = Vector2.new(8, 8)
		flame.Rate = 60
		flame.LightEmission = 1
		flame.EmissionDirection = Enum.NormalId.Top
		flame.Enabled = false
		flame.Parent = burnerCan
		table.insert(flames, flame)
	end
	add(model, root, "BurnerFrame", Vector3.new(3.6, 0.3, 3.6), at * CFrame.new(0, 11, 0), IRON, Enum.Material.Metal).CanCollide =
		false
	return flames
end

-- Returns an unparented, unanchored balloon standing at `ground`
function BalloonModel.Build(ground: CFrame): Balloon
	local model = Instance.new("Model")
	model.Name = BalloonData.ModelName
	-- Always on every client, for the health bar and the sounds
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local half = BalloonModel.HalfBasket
	local root = Instance.new("Part")
	root.Name = "Floor"
	local floorAt = ground * CFrame.new(0, BalloonModel.FloorHeight, 0)
	setup(root, Vector3.new(half * 2, 0.8, half * 2), floorAt, DARK_WICKER, Enum.Material.WoodPlanks)
	root.Massless = false
	-- Far heavier than twelve riders, and grippy so nobody slides while it turns
	root.CustomPhysicalProperties = PhysicalProperties.new(20, 2, 0, 100, 1)
	root.PivotOffset = CFrame.new(0, -BalloonModel.FloorHeight, 0)
	root.Parent = model
	model.PrimaryPart = root

	local gate = basket(model, root, ground)
	local panels = envelope(model, root, ground)
	local flames = burner(model, root, ground)

	local seatHeight = BalloonModel.FloorHeight + 1
	local edge = half - 1.7
	local helm = seat(model, root, "VehicleSeat", ground * CFrame.new(0, seatHeight, -edge)) :: VehicleSeat
	helm.Name = "Helm"
	helm.Color = BRASS
	helm.MaxSpeed = 0
	helm.Torque = 0
	helm.TurnSpeed = 0
	helm.HeadsUpDisplay = false
	helm:SetAttribute(BalloonData.HelmAttribute, true)

	-- Eleven passenger seats round the edge, facing inwards
	local spots: { { number } } = { { -3.2, -edge }, { 3.2, -edge }, { -5, edge } }
	for _, x in { -edge, edge } do
		for _, z in { -3.6, -1.2, 1.2, 3.6 } do
			table.insert(spots, { x, z })
		end
	end
	local seats: { Seat | VehicleSeat } = { helm }
	for _, spot in spots do
		local x, z = spot[1], spot[2]
		local facing = if math.abs(x) == edge
			then Vector3.new(-math.sign(x), 0, 0)
			else Vector3.new(0, 0, -math.sign(z))
		local at = CFrame.lookAlong(Vector3.new(x, seatHeight, z), facing)
		table.insert(seats, seat(model, root, "Seat", ground * at))
	end

	return { Model = model, Root = root, Helm = helm, Seats = seats, Gate = gate, Flames = flames, Envelope = panels }
end

return BalloonModel
