--!strict
-- Flying the hot air balloon, shooting it down and putting a new one on the pad. Transport explains why the
-- movement is smooth for seated and standing riders. Contact with the world is prevented here by casting ahead,
-- because physics contact would fight the constraints that hold the balloon.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local BalloonModel = require(script.Parent.BalloonModel)
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)
local TerrainGenerator = require(script.Parent.TerrainGenerator)
local Transport = require(script.Parent.Transport)

local BalloonService = {}

local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
local ACCELERATION = 6
local LIFT_ACCELERATION = 5
local TURN_ACCELERATION = 0.7
local SINK_SPEED = 3 -- with no pilot
local LOOK_AHEAD = 0.6 -- kept between the balloon and anything it would hit
local LANDING_GAP = 0.15
local SWAY = math.rad(0.9)
local CHECK_SECONDS = 0.25
local BURNING_PIECES = 14
local SLOW_FALL_SECONDS = 3
local SCRAP_SIZE = 4 -- wreckage is shrunk to no longer than this
-- The envelope for steering, as spheres: height above the ground and radius
local BULK = { { 24, 11.5 }, { 46, 22.6 }, { 66, 15 } }

-- What the pilot drops falls close enough to hit the balloon, so those hits are ignored
local OWN_WEAPONS: { [string]: boolean } = {}
for _, weapon in BalloonData.Weapons do
	OWN_WEAPONS[weapon.Id] = true
end

type Flight = {
	Balloon: BalloonModel.Balloon,
	Glide: Transport.Glide,
	Position: Vector3, -- on the ground under the basket
	Yaw: number,
	Speed: number,
	Rise: number,
	Turn: number,
	Lift: number, -- latched from the pilot's buttons
	Pilot: Player?,
	Target: CFrame, -- where the floor part should be now
	Health: number,
	LastHit: number,
	Landed: boolean,
	AbandonedSince: number?,
	Clock: number,
}

local flight: Flight? = nil
local home = CFrame.identity
local allowLift, forgetLift = Transport.Limiter(15, 20)

local function notify(player: Player, message: string, kind: "info" | "success" | "error")
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
	if remote and player:IsDescendantOf(Players) then
		remote:FireClient(player, message, kind)
	end
end

local function baseCFrame(position: Vector3, yaw: number): CFrame
	return CFrame.new(position) * CFrame.Angles(0, yaw, 0)
end

local function floorCFrame(position: Vector3, yaw: number, sway: CFrame): CFrame
	return baseCFrame(position, yaw) * CFrame.new(0, BalloonModel.FloorHeight, 0) * sway
end

-- Is a point in the basket, standing or sitting?
local function inBasket(current: Flight, point: Vector3): boolean
	local offset = current.Target:PointToObjectSpace(point)
	local half = BalloonModel.HalfBasket + 0.5
	return math.abs(offset.X) <= half and math.abs(offset.Z) <= half and offset.Y >= -1 and offset.Y <= 12
end

local function riders(current: Flight): { Player }
	local aboard: { Player } = {}
	for _, player in Players:GetPlayers() do
		local humanoid, root = Transport.Body(player)
		if humanoid and root and inBasket(current, root.Position) then
			table.insert(aboard, player)
		end
	end
	return aboard
end

-- Steering ------------------------------------------------------------------------------------------------------

local function ignored(current: Flight): { Instance }
	local list: { Instance } = { current.Balloon.Model }
	local debris = workspace:FindFirstChild(DEBRIS_FOLDER)
	if debris then
		table.insert(list, debris)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Would moving the balloon by delta run it into terrain or anything solid?
local function blocked(current: Flight, delta: Vector3, margin: number): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored(current)
	params.RespectCanCollide = true
	local reach = delta.Unit * (delta.Magnitude + margin)
	local base = baseCFrame(current.Position, current.Yaw)
	-- From the underside of the floor up to the lower sphere, so nothing slips in among the ropes
	local size = Vector3.new(BalloonModel.HalfBasket * 2, 12.6, BalloonModel.HalfBasket * 2)
	if workspace:Blockcast(base * CFrame.new(0, 6.5, 0), size, reach, params) then
		return true
	end
	for _, sphere in BULK do
		if workspace:Spherecast(base * Vector3.new(0, sphere[1], 0), sphere[2], reach, params) then
			return true
		end
	end
	return false
end

-- Casts don't see turning, so the corners of the basket are checked for new overlaps
local function turnBlocked(current: Flight, yaw: number): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored(current)
	params.RespectCanCollide = true
	local size = Vector3.new(BalloonModel.HalfBasket * 2, 4, BalloonModel.HalfBasket * 2)
	local function parts(angle: number): { BasePart }
		return workspace:GetPartBoundsInBox(baseCFrame(current.Position, angle) * CFrame.new(0, 2.8, 0), size, params)
	end
	local already: { [BasePart]: boolean } = {}
	for _, part in parts(current.Yaw) do
		already[part] = true
	end
	for _, part in parts(yaw) do
		if not already[part] then
			return true
		end
	end
	return false
end

local function leavesMap(from: Vector3, to: Vector3): boolean
	local bounds = TerrainGenerator.Bounds
	local margin = BalloonData.EdgeMargin
	return (to.X < bounds.MinX + margin and to.X < from.X)
		or (to.X > bounds.MaxX - margin and to.X > from.X)
		or (to.Z < bounds.MinZ + margin and to.Z < from.Z)
		or (to.Z > bounds.MaxZ - margin and to.Z > from.Z)
end

local function approach(value: number, target: number, step: number): number
	return value + math.clamp(target - value, -step, step)
end

-- Seat inputs come from the client
local function readInput(value: number): number
	return if value == value then math.clamp(value, -1, 1) else 0
end

local function fly(current: Flight, dt: number)
	local helm = current.Balloon.Helm
	local pilot = Transport.PlayerOf(helm.Occupant)
	if pilot ~= current.Pilot then
		current.Pilot = pilot
		current.Lift = 0
	end
	local throttle = if pilot then readInput(helm.ThrottleFloat) else 0
	local steer = if pilot then readInput(helm.SteerFloat) else 0
	local speedTarget = throttle * (if throttle > 0 then BalloonData.ForwardSpeed else BalloonData.ReverseSpeed)
	local riseTarget = if pilot then current.Lift * BalloonData.ClimbSpeed elseif current.Landed then 0 else -SINK_SPEED

	current.Speed = approach(current.Speed, speedTarget, ACCELERATION * dt)
	current.Rise = approach(current.Rise, riseTarget, LIFT_ACCELERATION * dt)
	current.Turn = approach(current.Turn, -steer * BalloonData.TurnRate, TURN_ACCELERATION * dt)

	if math.abs(current.Turn) > 0.001 then
		local yaw = current.Yaw + current.Turn * dt
		if turnBlocked(current, yaw) then
			current.Turn = 0
		else
			current.Yaw = yaw
		end
	end

	-- Horizontal and vertical are tried separately, so a wall ahead still lets the balloon climb over it
	if math.abs(current.Speed) > 0.01 then
		local delta = baseCFrame(Vector3.zero, current.Yaw).LookVector * current.Speed * dt
		if leavesMap(current.Position, current.Position + delta) or blocked(current, delta, LOOK_AHEAD) then
			current.Speed = 0
		else
			current.Position += delta
		end
	end
	if math.abs(current.Rise) > 0.01 then
		local delta = Vector3.new(0, current.Rise * dt, 0)
		local down = current.Rise < 0
		if not down and current.Position.Y + delta.Y > BalloonData.MaxHeight then
			current.Rise = 0
		elseif blocked(current, delta, if down then LANDING_GAP else LOOK_AHEAD) then
			current.Rise = 0
			current.Landed = current.Landed or down
		else
			current.Position += delta
			current.Landed = false
		end
	end

	-- A gentle rock in the air, none on the ground
	current.Clock += dt
	local rock = if current.Landed then 0 else SWAY * math.clamp(current.Position.Y / 40, 0, 1)
	local sway = CFrame.Angles(math.sin(current.Clock * 0.9) * rock, 0, math.sin(current.Clock * 0.7) * rock)
	local target = floorCFrame(current.Position, current.Yaw, sway)
	Transport.Steer(current.Glide, current.Target, target, dt)
	current.Target = target
end

-- Spawning ------------------------------------------------------------------------------------------------------

local function spawnBalloon()
	local balloon = BalloonModel.Build(home)
	local model = balloon.Model
	model:SetAttribute(BalloonData.MaxHealthAttribute, BalloonData.MaxHealth)
	model:SetAttribute(BalloonData.HealthAttribute, BalloonData.MaxHealth)
	local position = home.Position
	local _, yaw, _ = home:ToEulerAnglesYXZ()
	local current: Flight = {
		Balloon = balloon,
		Glide = Transport.NewGlide(balloon.Root),
		Position = position,
		Yaw = yaw,
		Speed = 0,
		Rise = 0,
		Turn = 0,
		Lift = 0,
		Pilot = nil,
		Target = floorCFrame(position, yaw, CFrame.identity),
		Health = BalloonData.MaxHealth,
		LastHit = 0,
		Landed = true,
		AbandonedSince = nil,
		Clock = 0,
	}
	model.Parent = workspace
	Transport.Claim(balloon.Root)
	for _, chair in balloon.Seats do
		local watched = chair :: any
		watched:GetPropertyChangedSignal("Occupant"):Connect(function()
			task.defer(function()
				if flight == current then
					Transport.Claim(balloon.Root)
				end
			end)
		end)
	end
	flight = current
end

local function returnHome(current: Flight)
	local position = home.Position
	local _, yaw, _ = home:ToEulerAnglesYXZ()
	current.Position, current.Yaw = position, yaw
	current.Speed, current.Rise, current.Turn, current.Lift = 0, 0, 0, 0
	current.Landed = true
	current.AbandonedSince = nil
	current.Target = floorCFrame(position, yaw, CFrame.identity)
	current.Balloon.Root.CFrame = current.Target
end

-- Explosion -----------------------------------------------------------------------------------------------------

-- Flings a rider out, then lets them down gently. The constraint is simulated by the rider's own client.
local function throwClear(player: Player, centre: Vector3)
	local humanoid, root = Transport.Body(player)
	if not humanoid or not root then
		return
	end
	humanoid.Sit = false
	local flat = Vector3.new(root.Position.X - centre.X, 0, root.Position.Z - centre.Z)
	local out = if flat.Magnitude > 0.5 then flat.Unit else Vector3.xAxis

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local push = Instance.new("LinearVelocity")
	push.Attachment0 = attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.MaxForce = 1e6
	push.VectorVelocity = out * 40 + Vector3.new(0, 35, 0)
	push.Parent = attachment
	task.delay(0.4, function()
		push.VectorVelocity = out * 10 + Vector3.new(0, -12, 0)
	end)
	Debris:AddItem(attachment, SLOW_FALL_SECONDS)
end

-- Turns the balloon into small burning scraps. They collide with nothing, so they can't push, trap or bury
-- anyone, and they are all gone within 5 seconds.
local function scatter(balloon: BalloonModel.Balloon, centre: Vector3)
	local folder: Instance = workspace:FindFirstChild(DEBRIS_FOLDER) or workspace
	local random = Random.new()
	local burning = 0
	for _, part in balloon.Model:GetDescendants() do
		if not part:IsA("BasePart") or part:IsA("Seat") or part:IsA("VehicleSeat") then
			continue
		end
		for _, child in part:GetChildren() do
			if child:IsA("JointInstance") or child:IsA("Constraint") or child:IsA("WeldConstraint") then
				child:Destroy()
			end
		end
		local longest = math.max(part.Size.X, part.Size.Y, part.Size.Z)
		part.Size *= math.min(1, SCRAP_SIZE / longest)
		part.Massless = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CollisionGroup = Constants.CollisionGroups.Debris
		part.Parent = folder
		local away = part.Position - centre
		local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
		part.AssemblyLinearVelocity = direction * random:NextNumber(30, 70)
			+ Vector3.new(0, random:NextNumber(5, 30), 0)
		part.AssemblyAngularVelocity = random:NextUnitVector() * random:NextNumber(3, 10)
		if part.Name == "Panel" and burning < BURNING_PIECES then
			burning += 1
			local fire = Instance.new("Fire")
			fire.Size = 3
			fire.Heat = 6
			fire.Parent = part
		end
		local life = random:NextNumber(3.5, 4.8)
		local fade = TweenInfo.new(1, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, life - 1)
		TweenService:Create(part, fade, { Transparency = 1 }):Play()
		Debris:AddItem(part, life)
	end
end

local function explode(current: Flight, shooter: Player)
	flight = nil -- from here on, further hits find no balloon
	local balloon = current.Balloon
	local centre = current.Target * Vector3.new(0, BalloonModel.MouthHeight + 28, 0)
	local aboard = riders(current)

	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.BalloonExploded) :: RemoteEvent?
	if remote then
		remote:FireAllClients(centre, BalloonModel.Colors)
	end
	for _, chair in balloon.Seats do
		Transport.Unseat(chair)
	end
	scatter(balloon, centre)
	balloon.Model:Destroy()
	for _, player in aboard do
		throwClear(player, current.Target.Position)
	end

	EconomyManager.AddDollars(shooter, BalloonData.ShooterReward)
	for _, player in Players:GetPlayers() do
		notify(player, string.format("%s shot down the balloon!", shooter.DisplayName), "info")
	end
	notify(shooter, string.format("Balloon bounty: +$%d", BalloonData.ShooterReward), "success")
	task.delay(BalloonData.RespawnSeconds, spawnBalloon)
end

-- Damage --------------------------------------------------------------------------------------------------------

local function distanceToSegment(point: Vector2, a: Vector2, b: Vector2): number
	local along = b - a
	local t = math.clamp((point - a):Dot(along) / along:Dot(along), 0, 1)
	return (point - a - along * t).Magnitude
end

-- How far a world position is from the surface of the envelope or basket. 0 inside either.
local function surfaceDistance(current: Flight, position: Vector3): number
	local offset = current.Target:PointToObjectSpace(position) + Vector3.new(0, BalloonModel.FloorHeight, 0)
	local half = BalloonModel.HalfBasket
	local low, high = Vector3.new(-half, 0.2, -half), Vector3.new(half, 4.6, half)
	local best = (offset - offset:Max(low):Min(high)).Magnitude

	local profile = BalloonModel.Profile
	local radial = Vector2.new(offset.X, offset.Z).Magnitude
	local height = offset.Y - BalloonModel.MouthHeight
	local point = Vector2.new(radial, height)
	for i = 1, #profile - 1 do
		local h0, r0 = profile[i][1], profile[i][2]
		local h1, r1 = profile[i + 1][1], profile[i + 1][2]
		if height >= h0 and height <= h1 and radial <= r0 + (r1 - r0) * (height - h0) / (h1 - h0) then
			return 0
		end
		best = math.min(best, distanceToSegment(point, Vector2.new(r0, h0), Vector2.new(r1, h1)))
	end
	return best
end

-- Told about every hit by DestructionEngine, weapons and siege engines alike
local function onStrike(player: Player, source: DestructionEngine.DamageSource, hitPosition: Vector3)
	local current = flight
	if not current or OWN_WEAPONS[source.Id] then
		return
	end
	local radius = math.max(0.1, source.Radius)
	local distance = surfaceDistance(current, hitPosition)
	if not (distance <= radius) then
		return
	end
	-- Riders can't shoot down their own balloon
	local _, root = Transport.Body(player)
	if root and inBasket(current, root.Position) then
		return
	end

	local falloff = 1 - (1 - Constants.Destruction.FalloffMin) * (distance / radius)
	local damage = math.min(math.floor(source.Damage * falloff + 0.5), BalloonData.MaxHitDamage)
	damage = math.min(math.max(damage, 1), math.ceil(current.Health))
	current.Health -= damage
	current.LastHit = os.clock()
	current.Balloon.Model:SetAttribute(BalloonData.HealthAttribute, math.max(0, math.ceil(current.Health)))

	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.DamageDealt) :: RemoteEvent?
	if remote then
		remote:FireClient(player, hitPosition, damage, false)
	end
	if current.Health <= 0 then
		explode(current, player)
	end
end

-- Upkeep --------------------------------------------------------------------------------------------------------

local function check(current: Flight, now: number)
	if not current.Balloon.Root:IsDescendantOf(workspace) then
		-- Something removed it outside an explosion
		flight = nil
		current.Balloon.Model:Destroy()
		task.delay(BalloonData.RespawnSeconds, spawnBalloon)
		return
	end
	Transport.Claim(current.Balloon.Root)

	if current.Health < BalloonData.MaxHealth and now - current.LastHit >= BalloonData.HealDelay then
		current.Health = math.min(BalloonData.MaxHealth, current.Health + BalloonData.HealPerSecond * CHECK_SECONDS)
		current.Balloon.Model:SetAttribute(BalloonData.HealthAttribute, math.ceil(current.Health))
	end

	-- Driven off a ledge while on the ground
	if current.Landed and not blocked(current, Vector3.new(0, -0.5, 0), LANDING_GAP) then
		current.Landed = false
	end
	local open = current.Landed and math.abs(current.Speed) < 0.5
	for _, gate in current.Balloon.Gate do
		gate.CanCollide = not open
		gate.Transparency = if open then 0.8 else 0
	end
	for _, flame in current.Balloon.Flames do
		flame.Enabled = current.Rise > 0.5
	end

	local away = (current.Position - home.Position).Magnitude > 3
	if away and #riders(current) == 0 then
		local since = current.AbandonedSince or now
		current.AbandonedSince = since
		if now - since >= BalloonData.AbandonSeconds then
			returnHome(current)
		end
	else
		current.AbandonedSince = nil
	end
end

local sinceCheck = 0

local function onStep(dt: number)
	local current = flight
	if not current then
		return
	end
	dt = math.clamp(dt, 1 / 240, 0.1)
	fly(current, dt)
	sinceCheck += dt
	if sinceCheck >= CHECK_SECONDS then
		sinceCheck = 0
		check(current, os.clock())
	end
end

-- The top of the pad, whichever way the part that marks it is turned
local function padTop(pad: BasePart): CFrame
	local cf, size = pad.CFrame, pad.Size / 2
	local half = math.abs(cf.RightVector.Y) * size.X
		+ math.abs(cf.UpVector.Y) * size.Y
		+ math.abs(cf.LookVector.Y) * size.Z
	return CFrame.new(pad.Position + Vector3.new(0, half, 0))
end

-- For a player at the helm: the balloon, the ground point under its basket and how fast it is moving
function BalloonService.GetPiloted(player: Player): (Model?, Vector3, Vector3)
	local current = flight
	if not current or Transport.PlayerOf(current.Balloon.Helm.Occupant) ~= player then
		return nil, Vector3.zero, Vector3.zero
	end
	local forward = baseCFrame(Vector3.zero, current.Yaw).LookVector
	return current.Balloon.Model, current.Position, forward * current.Speed + Vector3.new(0, current.Rise, 0)
end

function BalloonService.Init()
	DestructionEngine.AddDamageTarget(onStrike)

	local liftRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.BalloonLift) :: RemoteEvent?
	if liftRemote then
		liftRemote.OnServerEvent:Connect(function(player: Player, lift: unknown)
			local current = flight
			if not current or type(lift) ~= "number" or lift ~= lift then
				return
			end
			-- Stop always gets through
			if lift ~= 0 and not allowLift(player) then
				return
			end
			if Transport.PlayerOf(current.Balloon.Helm.Occupant) == player then
				current.Pilot = player
				current.Lift = math.clamp(lift, -1, 1)
			end
		end)
	end
	Players.PlayerRemoving:Connect(forgetLift)

	local pad = CollectionService:GetTagged(BalloonData.PadTag)[1]
	if not pad or not pad:IsA("BasePart") then
		warn("[BalloonService] no part is tagged " .. BalloonData.PadTag .. ", so there is no balloon")
		return
	end
	home = padTop(pad)
	spawnBalloon()
	RunService.PreSimulation:Connect(onStep)
	print("[BalloonService] Balloon ready.")
end

return BalloonService
