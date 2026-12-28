--!strict
-- What every client sees of the cart and boat guns: the barrel turning, the muzzle flash, the tracer ball and the
-- impact. Parts are pooled, as several players can be firing five shots a second.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local SoundController = require(script.Parent.SoundController)
local VFXController = require(script.Parent.VFXController)

local MAX_BALLS = 32
local MAX_FLASHES = 16
local FLASH_SECONDS = 0.06
local MAX_FLIGHT_SECONDS = 5
local BALL_COLOR = Color3.fromRGB(255, 205, 110)
local FLASH_COLOR = Color3.fromRGB(255, 170, 60)
local DUST_COLOR = Color3.fromRGB(150, 135, 115)

export type Gun = { Swivel: BasePart, Muzzle: Attachment, Joint: JointInstance }
-- What the shot struck, where known, to colour the chips
export type Struck = { Color: Color3, Material: Enum.Material }

type Ball = {
	Part: Part,
	Trail: Trail,
	From: Vector3,
	To: Vector3,
	Started: number,
	Flight: number, -- 0 while parked
	Struck: Struck?,
	UserId: number,
}
type Flash = { Part: Part, Muzzle: Attachment?, Ends: number }

local VehicleGunEffects = {}

local guns: { [Model]: Gun } = setmetatable({}, { __mode = "k" }) :: any
local balls: { Ball } = {}
local flashes: { Flash } = {}
local nextBall = 1
local nextFlash = 1

-- The swivel gun on a cart or boat, or nil while it hasn't streamed in
function VehicleGunEffects.Find(model: Model): Gun?
	local known = guns[model]
	if known and known.Swivel.Parent and known.Muzzle.Parent and known.Joint.Parent then
		return known
	end
	local swivel = model:FindFirstChild(VehicleData.Gun.SwivelName, true)
	if not swivel or not swivel:IsA("BasePart") then
		return nil
	end
	local muzzle = swivel:FindFirstChild(VehicleData.Gun.MuzzleName)
	if not muzzle or not muzzle:IsA("Attachment") then
		return nil
	end
	for _, item in model:GetDescendants() do
		if item:IsA("JointInstance") and item.Part1 == swivel then
			local gun = { Swivel = swivel, Muzzle = muzzle, Joint = item }
			guns[model] = gun
			return gun
		end
	end
	return nil
end

-- Points the barrel along a world direction, on this client only
function VehicleGunEffects.Turn(gun: Gun, direction: Vector3)
	local joint = gun.Joint
	local base = joint.Part0
	if base then
		local facing = CFrame.lookAt(Vector3.zero, direction)
		joint.C0 = CFrame.new(joint.C0.Position) * (base.CFrame.Rotation:Inverse() * facing * joint.C1.Rotation)
	end
end

local function neon(size: number, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "GunEffect"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function newBall(): Ball
	local part = neon(0.7, BALL_COLOR)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 0.25, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -0.25, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(BALL_COLOR)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Lifetime = 0.08
	trail.Parent = part
	return { Part = part, Trail = trail, From = Vector3.zero, To = Vector3.zero, Started = 0, Flight = 0, UserId = 0 }
end

local function flash(position: Vector3, size: number, muzzle: Attachment?)
	local made = flashes[nextFlash]
	if not made then
		local part = neon(1, FLASH_COLOR)
		part.Transparency = 0.2
		local light = Instance.new("PointLight")
		light.Color = FLASH_COLOR
		light.Range = 10
		light.Brightness = 3
		light.Parent = part
		made = { Part = part, Muzzle = nil, Ends = 0 }
		flashes[nextFlash] = made
	end
	nextFlash = nextFlash % MAX_FLASHES + 1
	made.Muzzle = muzzle
	made.Ends = os.clock() + FLASH_SECONDS
	made.Part.Size = Vector3.one * size
	made.Part.Position = position
	made.Part.Parent = workspace
end

local function land(ball: Ball)
	local struck = ball.Struck
	if not struck then
		return
	end
	flash(ball.To, 1.8, nil)
	VFXController.Puff(ball.To, struck.Color, struck.Material, 0)
	SoundController.Play("SiegeImpactBolt", ball.To, { Source = "gun" .. ball.UserId, Volume = 0.35 })
end

local function step()
	local now = os.clock()
	for _, made in flashes do
		if made.Part.Parent then
			if now >= made.Ends then
				made.Part.Parent = nil
			elseif made.Muzzle and made.Muzzle.Parent then
				-- A fast cart would leave the flash behind
				made.Part.Position = made.Muzzle.WorldPosition
			end
		end
	end
	for _, ball in balls do
		if ball.Flight > 0 then
			local alpha = (now - ball.Started) / ball.Flight
			if alpha >= 1 then
				ball.Flight = 0
				ball.Trail.Enabled = false
				ball.Part.Parent = nil
				land(ball)
			else
				ball.Part.Position = ball.From:Lerp(ball.To, alpha)
			end
		end
	end
end

-- One shot: flash and report at the muzzle, the ball to the impact, then chips if it struck something
function VehicleGunEffects.Shot(
	muzzle: Attachment?,
	from: Vector3,
	to: Vector3,
	flight: number,
	struck: Struck?,
	userId: number
)
	if not (flight >= 0 and flight <= MAX_FLIGHT_SECONDS) or from ~= from or to ~= to then
		return
	end
	flash(from, 1.3, muzzle)
	SoundController.Play("FireDynamite", from, { Source = "gun" .. userId, Volume = 0.45, Pitch = 1.35 })

	local ball = balls[nextBall]
	if not ball then
		ball = newBall()
		balls[nextBall] = ball
	end
	nextBall = nextBall % MAX_BALLS + 1
	ball.From, ball.To, ball.Struck, ball.UserId = from, to, struck, userId
	ball.Started = os.clock()
	ball.Flight = math.max(flight, 0.01)
	ball.Trail.Enabled = false
	ball.Part.Position = from
	ball.Part.Parent = workspace
	ball.Trail:Clear()
	ball.Trail.Enabled = true
end

-- Another player's shot. Our own was drawn as it was fired.
local function onFired(shot: Types.GunShot)
	if type(shot) ~= "table" or shot.Shooter == Players.LocalPlayer.UserId then
		return
	end
	local muzzle: Attachment? = nil
	local from = shot.Origin
	local model = shot.Model
	local gun = if model and model.Parent then VehicleGunEffects.Find(model) else nil
	local offset = shot.Impact - shot.Origin
	if gun and offset.Magnitude > 0.1 then
		VehicleGunEffects.Turn(gun, offset.Unit)
		muzzle = gun.Muzzle
		from = gun.Muzzle.WorldPosition
	end
	local struck = if shot.Hit then { Color = DUST_COLOR, Material = Enum.Material.Slate } else nil
	VehicleGunEffects.Shot(muzzle, from, shot.Impact, shot.FlightTime, struck, shot.Shooter)
end

function VehicleGunEffects.Init()
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.VehicleGunFired) :: RemoteEvent
		remote.OnClientEvent:Connect(onFired)
	end)
end

return VehicleGunEffects
