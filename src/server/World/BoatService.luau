--!strict
-- Rowboats steered with a VehicleSeat. Every part is anchored and the server moves the boat, so it can't be flung.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VehicleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleData"))
local EconomyManager = require(script.Parent.Parent.EconomyManager)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)
local Transport = require(script.Parent.Parent.Transport)
local VehicleGunModel = require(script.Parent.Parent.VehicleGunModel)

local BoatService = {}

-- A rectangle boats can't enter: a pier or a bridge support
export type Obstacle = { CFrame: CFrame, HalfX: number, HalfZ: number }

type Boat = {
	Model: Model,
	Seat: VehicleSeat,
	Mooring: CFrame,
	MooringYaw: number,
	Position: Vector3,
	Yaw: number,
	Speed: number,
	IdleSeconds: number,
}

local WATER_Y = -2
local BASE_SPEED = VehicleData.GetValue(nil, "Boat", "Speed")
local ACCELERATION = 10 -- at base speed
local MAX_MOVE_STEP = 1 -- studs moved between checks, so a fast boat can't jump a pier
local TURN_RATE = 1.3 -- radians per second
local RESET_SECONDS = 60
local RESET_DISTANCE = 3
local HALF_WIDTH = 2.5
local HALF_LENGTH = 5.5
local DEPTH_NEEDED = -3.2 -- ground must be at least this low under the hull
local SPACING = 9 -- boats don't move closer together than this

local boats: { Boat } = {}
local obstacles: { Obstacle } = {}
local connection: RBXScriptConnection? = nil

local function hullPart(model: Model, size: Vector3, cf: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "Hull"
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = Enum.Material.WoodPlanks
	part.Anchored = true
	part.Parent = model
	return part
end

-- origin is at the water surface; the bow points along its LookVector (local -Z)
local function createBoat(parent: Instance, origin: CFrame, yaw: number, color: Color3): Boat
	local model = Instance.new("Model")
	model.Name = "Rowboat"
	local wood = Color3.fromRGB(122, 84, 48)
	local floor = hullPart(model, Vector3.new(4.4, 0.4, 9), origin * CFrame.new(0, 0.2, 0), wood)
	for _, side in { -1, 1 } do
		hullPart(model, Vector3.new(0.4, 1.6, 9), origin * CFrame.new(side * 2.3, 0.8, 0), color)
		hullPart(model, Vector3.new(0.5, 0.25, 9.2), origin * CFrame.new(side * 2.3, 1.72, 0), wood)
		-- Bow planks meet in a point
		local bow = origin * CFrame.new(side * 1.15, 0.8, -5.55) * CFrame.Angles(0, -side * math.rad(48), 0)
		hullPart(model, Vector3.new(0.4, 1.6, 3.2), bow, color)
		local oarCF = origin * CFrame.new(side * 4, 1.6, 0.5) * CFrame.Angles(0, 0, -side * math.rad(14))
		hullPart(model, Vector3.new(4.5, 0.2, 0.3), oarCF, wood).CanCollide = false
	end
	hullPart(model, Vector3.new(4.9, 1.6, 0.4), origin * CFrame.new(0, 0.8, 4.6), color)
	hullPart(model, Vector3.new(2.4, 0.4, 2), origin * CFrame.new(0, 0.2, -5), wood)
	hullPart(model, Vector3.new(4.4, 0.3, 1), origin * CFrame.new(0, 1, -2.4), wood)

	local seat = Instance.new("VehicleSeat")
	seat.Name = "Helm"
	seat.Size = Vector3.new(2.4, 0.5, 1.8)
	seat.CFrame = origin * CFrame.new(0, 0.9, 1.8)
	seat.Color = Color3.fromRGB(90, 58, 34)
	seat.Material = Enum.Material.Wood
	seat.Anchored = true
	seat.MaxSpeed = 0 -- movement is done here, not by wheels
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false
	seat:SetAttribute(VehicleData.Gun.BoatHelmAttribute, true)
	seat.Parent = model

	model.PrimaryPart = floor
	-- Pivot the boat about its centre on the water line
	floor.PivotOffset = floor.CFrame:ToObjectSpace(origin)
	VehicleGunModel.Build(model, floor, origin * CFrame.new(0, 2.4, -4.8), 1.65, wood, true)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent

	return {
		Model = model,
		Seat = seat,
		Mooring = origin,
		MooringYaw = yaw,
		Position = origin.Position,
		Yaw = yaw,
		Speed = 0,
		IdleSeconds = 0,
	}
end

local function isBlocked(boat: Boat, position: Vector3, yaw: number): boolean
	local cf = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local points = {
		cf * Vector3.new(0, 0, -HALF_LENGTH - 0.8),
		cf * Vector3.new(0, 0, HALF_LENGTH),
		cf * Vector3.new(HALF_WIDTH, 0, -3),
		cf * Vector3.new(-HALF_WIDTH, 0, -3),
		cf * Vector3.new(HALF_WIDTH, 0, 3),
		cf * Vector3.new(-HALF_WIDTH, 0, 3),
	}
	for _, point in points do
		if TerrainGenerator.GetHeight(point.X, point.Z) > DEPTH_NEEDED then
			return true
		end
		for _, obstacle in obstacles do
			local offset = obstacle.CFrame:PointToObjectSpace(point)
			if math.abs(offset.X) < obstacle.HalfX and math.abs(offset.Z) < obstacle.HalfZ then
				return true
			end
		end
	end
	for _, other in boats do
		if other ~= boat then
			local now = (other.Position - boat.Position).Magnitude
			local after = (other.Position - position).Magnitude
			if after < SPACING and after < now then
				return true
			end
		end
	end
	return false
end

local function place(boat: Boat)
	boat.Model:PivotTo(CFrame.new(boat.Position) * CFrame.Angles(0, boat.Yaw, 0))
end

local function moor(boat: Boat)
	boat.Position = boat.Mooring.Position
	boat.Yaw = boat.MooringYaw
	boat.Speed = 0
	boat.IdleSeconds = 0
	place(boat)
end

-- Seat inputs come from the client
local function readInput(value: number): number
	return if value == value then math.clamp(value, -1, 1) else 0
end

local function step(boat: Boat, dt: number)
	local seat = boat.Seat
	local occupied = seat.Occupant ~= nil
	local throttle = if occupied then readInput(seat.ThrottleFloat) else 0
	local steer = if occupied then readInput(seat.SteerFloat) else 0

	if occupied then
		boat.IdleSeconds = 0
	elseif (boat.Position - boat.Mooring.Position).Magnitude > RESET_DISTANCE then
		boat.IdleSeconds += dt
		if boat.IdleSeconds >= RESET_SECONDS then
			moor(boat)
			return
		end
	end

	local driver = Transport.PlayerOf(seat.Occupant)
	local data = driver and EconomyManager.GetPlayerData(driver)
	local top = VehicleData.GetValue(data and data.VehicleUpgrades, "Boat", "Speed")
	local acceleration = ACCELERATION * top / BASE_SPEED
	local target = throttle * top * (if throttle < 0 then 0.5 else 1)
	boat.Speed += math.clamp(target - boat.Speed, -acceleration * dt, acceleration * dt)
	if math.abs(boat.Speed) < 0.05 and steer == 0 then
		return
	end

	local steps = math.max(1, math.ceil(math.abs(boat.Speed) * dt / MAX_MOVE_STEP))
	local stepTime = dt / steps
	local moved = false
	for _ = 1, steps do
		local yaw = boat.Yaw - steer * TURN_RATE * stepTime
		local position = boat.Position + Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) * boat.Speed * stepTime
		if isBlocked(boat, position, yaw) then
			boat.Speed = 0
			break
		end
		boat.Position = position
		boat.Yaw = yaw
		moved = true
	end
	if moved then
		place(boat)
	end
end

-- The boat whose helm the player is at
function BoatService.GetDriven(player: Player): Model?
	for _, boat in boats do
		if Transport.PlayerOf(boat.Seat.Occupant) == player then
			return boat.Model
		end
	end
	return nil
end

-- moorings are positions on the water with the bow's yaw in radians
function BoatService.Start(parent: Instance, moorings: { { Position: Vector3, Yaw: number } }, blocked: { Obstacle })
	if connection then
		connection:Disconnect()
	end
	boats = {}
	obstacles = blocked
	local colors = {
		Color3.fromRGB(158, 48, 40),
		Color3.fromRGB(44, 86, 140),
		Color3.fromRGB(52, 112, 70),
		Color3.fromRGB(190, 142, 40),
	}
	for i, mooring in moorings do
		local origin = CFrame.new(mooring.Position.X, WATER_Y, mooring.Position.Z) * CFrame.Angles(0, mooring.Yaw, 0)
		table.insert(boats, createBoat(parent, origin, mooring.Yaw, colors[(i - 1) % #colors + 1]))
	end
	connection = RunService.Heartbeat:Connect(function(dt: number)
		for _, boat in boats do
			step(boat, math.min(dt, 0.1))
		end
	end)
end

return BoatService
