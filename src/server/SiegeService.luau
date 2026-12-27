--!strict
-- Renting, summoning, driving and firing siege engines. The rental clock itself lives in EconomyManager, next to
-- the saved time. Nothing in here yields, so a player's requests can never overlap each other.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local SiegeData = require(Shared:WaitForChild("SiegeData"))
local Types = require(Shared:WaitForChild("Types"))
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)
local SiegeModels = require(script.Parent.SiegeModels)
local TerrainGenerator = require(script.Parent.TerrainGenerator)

local SiegeService = {}

local ENGINE_FOLDER = "SiegeEngines"
local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
local CHECK_SECONDS = 0.25
local STATUS_SECONDS = 10
local SIT_GRACE_SECONDS = 2
local ACCELERATION = 12
-- The box kept clear of parts, above the pivot. Low steps pass under it, and tall arms pass under arches.
local CLEAR_BOTTOM = 1.3
local CLEAR_TOP = 8
local MAX_STEP = 2 -- ground under one corner may rise or fall this much in one move
local MAX_SLOPE = math.rad(28)
local MAX_TILT = math.rad(20)
local MAX_SUMMON_SLOPE = math.rad(15)
local RANGE_SLACK = 3
local COOLDOWN_SLACK = 0.9 -- fraction of the cooldown the server insists on
local ARC_STEP_SECONDS = 1 / 30
local ARC_MAX_SECONDS = 12

-- Requests per second and burst size for each client remote
local RATE_LIMITS = {
	Rent = { Rate = 2, Burst = 4 },
	Summon = { Rate = 2, Burst = 3 },
	Dismiss = { Rate = 2, Burst = 3 },
	Fire = { Rate = 4, Burst = 4 },
}

type Result = { Success: boolean, Message: string }
type Action = "Rent" | "Summon" | "Dismiss" | "Fire"

type Pose = {
	X: number,
	Y: number,
	Z: number,
	Yaw: number,
	Pitch: number,
	Roll: number,
	Ground: { number }, -- ground height under the centre and four corners
}

type Engine = {
	Player: Player,
	Info: Types.SiegeEngineInfo,
	Spec: SiegeModels.Spec,
	Model: Model,
	Seat: VehicleSeat,
	Humanoid: Humanoid,
	Pose: Pose,
	Speed: number,
	Sat: boolean,
	SummonedAt: number,
	Fired: boolean,
	LastStatus: number,
	Warned: boolean,
	Connections: { RBXScriptConnection },
}

type Bucket = { Tokens: number, Last: number }

local engines: { [Player]: Engine } = {}
local buckets: { [Player]: { [string]: Bucket } } = {}
local lastSummons: { [Player]: number } = {}
-- Kept across engines, so summoning a fresh one doesn't skip the reload
local lastShots: { [Player]: number } = {}

local function allow(player: Player, action: Action): boolean
	-- A request can arrive after the player has left; don't recreate their entry
	if not player:IsDescendantOf(Players) then
		return false
	end
	local limit = RATE_LIMITS[action]
	local now = os.clock()
	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end
	local bucket = playerBuckets[action]
	if not bucket then
		bucket = { Tokens = limit.Burst, Last = now }
		playerBuckets[action] = bucket
	end
	bucket.Tokens = math.min(limit.Burst, bucket.Tokens + (now - bucket.Last) * limit.Rate)
	bucket.Last = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

local function notify(player: Player, message: string, kind: "info" | "success" | "error")
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
	if remote and player:IsDescendantOf(Players) then
		remote:FireClient(player, message, kind)
	end
end

local function getEngineInfo(engineId: unknown): Types.SiegeEngineInfo?
	if type(engineId) ~= "string" then
		return nil
	end
	return rawget(SiegeData.Engines, engineId)
end

local function sendStatus(player: Player)
	local remaining = EconomyManager.GetSiegeTime(player)
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.SiegeChanged) :: RemoteEvent?
	if not remaining or not remote or not player:IsDescendantOf(Players) then
		return
	end
	local engine = engines[player]
	local status: Types.SiegeStatus = {
		ActiveId = if engine then engine.Info.Id else nil,
		Model = if engine then engine.Model else nil,
		Remaining = remaining,
		ServerTime = workspace:GetServerTimeNow(),
	}
	if engine then
		engine.LastStatus = os.clock()
	end
	remote:FireClient(player, status)
end

local function getEngineFolder(): Folder
	local existing = workspace:FindFirstChild(ENGINE_FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = ENGINE_FOLDER
	folder.Parent = workspace
	return folder
end

-- Everything that engines, shots and ground checks ignore
local function ignoredInstances(): { Instance }
	local ignored: { Instance } = { getEngineFolder() }
	local debris = workspace:FindFirstChild(DEBRIS_FOLDER)
	if debris then
		table.insert(ignored, debris)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	return ignored
end

local function solidRayParams(ignoreWater: boolean): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoredInstances()
	-- Skips broken (hidden) parts and anything that can be walked through
	params.RespectCanCollide = true
	params.IgnoreWater = ignoreWater
	return params
end

-- Ground --------------------------------------------------------------------------------------------------------

local function samplePoints(spec: SiegeModels.Spec, x: number, z: number, yaw: number): { Vector3 }
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0)
	local w, l = spec.HalfWidth * 0.8, spec.HalfLength * 0.8
	return {
		frame.Position,
		frame * Vector3.new(-w, 0, -l),
		frame * Vector3.new(w, 0, -l),
		frame * Vector3.new(-w, 0, l),
		frame * Vector3.new(w, 0, l),
	}
end

-- Ground heights under the engine, looking down from just above each starting height. Nil if any point is
-- over water, over nothing or off the map.
local function sampleGround(points: { Vector3 }, fromHeights: { number }, above: number, depth: number): { number }?
	local params = solidRayParams(true)
	local bounds = TerrainGenerator.Bounds
	local heights = table.create(#points, 0)
	for i, point in points do
		if
			not (point.X > bounds.MinX + 2 and point.X < bounds.MaxX - 2)
			or not (point.Z > bounds.MinZ + 2 and point.Z < bounds.MaxZ - 2)
		then
			return nil
		end
		local origin = Vector3.new(point.X, fromHeights[i] + above, point.Z)
		local hit = workspace:Raycast(origin, Vector3.new(0, -depth, 0), params)
		if not hit then
			return nil
		end
		local water = TerrainGenerator.GetWaterSurface(point.X, point.Z)
		if water and hit.Position.Y < water - 0.3 then
			return nil
		end
		heights[i] = hit.Position.Y
	end
	return heights
end

-- Height, pitch and roll of an engine resting on those five heights
local function attitude(spec: SiegeModels.Spec, ground: { number }): (number, number, number)
	local w, l = spec.HalfWidth * 0.8, spec.HalfLength * 0.8
	local front = (ground[2] + ground[3]) / 2
	local back = (ground[4] + ground[5]) / 2
	local left = (ground[2] + ground[4]) / 2
	local right = (ground[3] + ground[5]) / 2
	local y = math.max((front + back) / 2, ground[1] - 0.3)
	return y, math.atan2(front - back, l * 2), math.atan2(right - left, w * 2)
end

local function poseCFrame(pose: Pose): CFrame
	return CFrame.new(pose.X, pose.Y, pose.Z) * CFrame.Angles(0, pose.Yaw, 0) * CFrame.Angles(pose.Pitch, 0, pose.Roll)
end

-- Collidable parts inside the engine's clearance box
local function partsInBox(spec: SiegeModels.Spec, cf: CFrame): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignoredInstances()
	params.RespectCanCollide = true
	local size = Vector3.new(spec.HalfWidth * 2, CLEAR_TOP - CLEAR_BOTTOM, spec.HalfLength * 2)
	local found = workspace:GetPartBoundsInBox(cf * CFrame.new(0, (CLEAR_TOP + CLEAR_BOTTOM) / 2, 0), size, params)
	local blockers: { BasePart } = {}
	for _, part in found do
		-- Railway track on the ground pokes into the box when it's between the wheels, but engines roll over it
		if part:GetAttribute("LowStep") ~= true then
			table.insert(blockers, part)
		end
	end
	return blockers
end

local function footprintRadius(spec: SiegeModels.Spec): number
	return (spec.HalfWidth + spec.HalfLength) / 2
end

local function hitsEngine(owner: Player, spec: SiegeModels.Spec, x: number, z: number, from: Pose?): boolean
	for player, other in engines do
		if player == owner then
			continue
		end
		local reach = footprintRadius(spec) + footprintRadius(other.Spec)
		local after = Vector2.new(x - other.Pose.X, z - other.Pose.Z).Magnitude
		if after >= reach then
			continue
		end
		-- Engines that already overlap may still move apart
		if not from or after < Vector2.new(from.X - other.Pose.X, from.Z - other.Pose.Z).Magnitude then
			return true
		end
	end
	return false
end

-- Moves the engine if nothing is in the way
local function tryMove(engine: Engine, x: number, z: number, yaw: number, dt: number): boolean
	local pose = engine.Pose
	local spec = engine.Spec
	local ground = sampleGround(samplePoints(spec, x, z, yaw), pose.Ground, 3.5, 10)
	if not ground then
		return false
	end
	for i, height in ground do
		if math.abs(height - pose.Ground[i]) > MAX_STEP then
			return false
		end
	end
	local y, pitch, roll = attitude(spec, ground)
	if math.abs(pitch) > MAX_SLOPE or math.abs(roll) > MAX_SLOPE then
		return false
	end
	if hitsEngine(engine.Player, spec, x, z, pose) then
		return false
	end

	local blend = math.min(1, dt * 8)
	local moved: Pose = {
		X = x,
		Y = pose.Y + (y - pose.Y) * blend,
		Z = z,
		Yaw = yaw,
		Pitch = pose.Pitch + (math.clamp(pitch, -MAX_TILT, MAX_TILT) - pose.Pitch) * blend,
		Roll = pose.Roll + (math.clamp(roll, -MAX_TILT, MAX_TILT) - pose.Roll) * blend,
		Ground = ground,
	}
	local blockers = partsInBox(spec, poseCFrame(moved))
	if #blockers > 0 then
		-- A wall that rebuilt around the engine doesn't pin it, but it can't push into anything new
		local already: { [BasePart]: boolean } = {}
		for _, part in partsInBox(spec, poseCFrame(pose)) do
			already[part] = true
		end
		for _, part in blockers do
			if not already[part] then
				return false
			end
		end
	end

	engine.Pose = moved
	engine.Model:PivotTo(poseCFrame(moved))
	return true
end

-- Seat inputs come from the client
local function readInput(value: number): number
	return if value == value then math.clamp(value, -1, 1) else 0
end

local function drive(engine: Engine, dt: number)
	if engine.Seat.Occupant ~= engine.Humanoid then
		return
	end
	local throttle = readInput(engine.Seat.ThrottleFloat)
	local steer = readInput(engine.Seat.SteerFloat)
	local target = throttle * engine.Info.DriveSpeed * (if throttle < 0 then 0.5 else 1)
	engine.Speed += math.clamp(target - engine.Speed, -ACCELERATION * dt, ACCELERATION * dt)
	-- Engines standing still cost nothing
	if math.abs(engine.Speed) < 0.05 and steer == 0 then
		return
	end

	local pose = engine.Pose
	local yaw = pose.Yaw - steer * engine.Info.TurnRate * dt
	local x = pose.X - math.sin(yaw) * engine.Speed * dt
	local z = pose.Z - math.cos(yaw) * engine.Speed * dt
	if not tryMove(engine, x, z, yaw, dt) then
		engine.Speed = 0
		if steer ~= 0 then
			tryMove(engine, pose.X, pose.Z, yaw, dt)
		end
	end
end

-- Removal -------------------------------------------------------------------------------------------------------

-- Stands the player on the ground beside the seat they were on
local function standUp(engine: Engine)
	local humanoid = engine.Humanoid
	local wasSeated = engine.Seat.Occupant == humanoid
	local weld = engine.Seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	local character = humanoid.Parent
	if not wasSeated or not (humanoid.Health > 0) or not character or not character:IsA("Model") then
		return
	end
	humanoid.Sit = false
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not character:IsDescendantOf(workspace) then
		return
	end
	local from = engine.Seat.Position + Vector3.new(0, 1, 0)
	local hit = workspace:Raycast(from, Vector3.new(0, -30, 0), solidRayParams(true))
	if hit then
		local height = math.max(3, humanoid.HipHeight + root.Size.Y / 2) + 0.5
		local look = root.CFrame.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		root.AssemblyLinearVelocity = Vector3.zero
		character:PivotTo(CFrame.new(hit.Position + Vector3.new(0, height, 0)) * CFrame.Angles(0, yaw, 0))
	end
end

-- The only way an engine leaves the world: stops the clock, stands the player up and cleans up
local function removeEngine(player: Player, message: string?)
	local engine = engines[player]
	if not engine then
		return
	end
	engines[player] = nil
	EconomyManager.StopSiegeClock(player)
	for _, connection in engine.Connections do
		connection:Disconnect()
	end
	table.clear(engine.Connections)
	standUp(engine)
	engine.Model:Destroy()
	if message then
		notify(player, message, "info")
	end
	sendStatus(player)
end

-- Summoning -----------------------------------------------------------------------------------------------------

-- A clear, level spot in front of the player
local function findSpot(player: Player, spec: SiegeModels.Spec, root: BasePart): Pose?
	local look = root.CFrame.LookVector
	local heading = math.atan2(-look.X, -look.Z)
	local feet = root.Position.Y - 3
	local eye = root.Position
	for _, extra in { 4, 9, 2 } do
		for _, degrees in { 0, 30, -30, 60, -60 } do
			local yaw = heading + math.rad(degrees)
			local distance = spec.HalfLength + extra
			local x = root.Position.X - math.sin(yaw) * distance
			local z = root.Position.Z - math.cos(yaw) * distance
			local ground = sampleGround(samplePoints(spec, x, z, yaw), table.create(5, feet), 6, 14)
			if not ground then
				continue
			end
			local low, high = math.huge, -math.huge
			for _, height in ground do
				low, high = math.min(low, height), math.max(high, height)
			end
			local y, pitch, roll = attitude(spec, ground)
			if
				high - low > 3
				or math.abs(y - feet) > 5
				or math.abs(pitch) > MAX_SUMMON_SLOPE
				or math.abs(roll) > MAX_SUMMON_SLOPE
				or hitsEngine(player, spec, x, z, nil)
			then
				continue
			end
			local pose: Pose = { X = x, Y = y, Z = z, Yaw = yaw, Pitch = pitch, Roll = roll, Ground = ground }
			-- Not on the far side of a wall
			local chest = Vector3.new(x, y + 4, z)
			if workspace:Raycast(eye, chest - eye, solidRayParams(true)) then
				continue
			end
			if #partsInBox(spec, poseCFrame(pose)) == 0 then
				return pose
			end
		end
	end
	return nil
end

local function spawnEngine(player: Player, info: Types.SiegeEngineInfo, pose: Pose, humanoid: Humanoid): boolean
	local model = SiegeModels.Build(info.Id)
	local seat = model:FindFirstChild("SiegeSeat")
	if not seat or not seat:IsA("VehicleSeat") then
		model:Destroy()
		return false
	end
	model:SetAttribute("OwnerUserId", player.UserId)
	model:PivotTo(poseCFrame(pose))
	model.Parent = getEngineFolder()

	if not EconomyManager.StartSiegeClock(player, info.Id) then
		model:Destroy()
		return false
	end

	local now = os.clock()
	local engine: Engine = {
		Player = player,
		Info = info,
		Spec = SiegeModels.Specs[info.Id],
		Model = model,
		Seat = seat,
		Humanoid = humanoid,
		Pose = pose,
		Speed = 0,
		Sat = false,
		SummonedAt = now,
		Fired = false,
		LastStatus = now,
		Warned = false,
		Connections = {},
	}
	engines[player] = engine

	table.insert(
		engine.Connections,
		humanoid.Died:Connect(function()
			removeEngine(player)
		end)
	)
	table.insert(
		engine.Connections,
		player.CharacterRemoving:Connect(function()
			removeEngine(player)
		end)
	)

	seat:Sit(humanoid)
	return true
end

local function summon(player: Player, engineId: unknown): Result
	if not allow(player, "Summon") then
		return { Success = false, Message = "Please slow down." }
	end
	local info = getEngineInfo(engineId)
	if not info then
		return { Success = false, Message = "That siege engine does not exist." }
	end
	local times = EconomyManager.GetSiegeTime(player)
	if not times then
		return { Success = false, Message = "Player data not loaded." }
	end
	if (times[info.Id] or 0) <= 0 then
		return { Success = false, Message = "Rent the " .. info.Name .. " first." }
	end

	local now = os.clock()
	local remaining = Constants.Siege.SummonCooldown - (now - (lastSummons[player] or -math.huge))
	if remaining > 0 then
		return { Success = false, Message = string.format("Wait %d s before summoning again.", math.ceil(remaining)) }
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not character
		or not character:IsDescendantOf(workspace)
		or not humanoid
		or not (humanoid.Health > 0)
		or not root
		or not root:IsA("BasePart")
	then
		return { Success = false, Message = "You can't summon that right now." }
	end

	local pose = findSpot(player, SiegeModels.Specs[info.Id], root)
	if not pose then
		return { Success = false, Message = "No room here. Find open, level ground." }
	end

	removeEngine(player)
	-- Get out of a boat or chair first
	local seatPart = humanoid.SeatPart
	if seatPart then
		local weld = seatPart:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		humanoid.Sit = false
	end

	if not spawnEngine(player, info, pose, humanoid) then
		return { Success = false, Message = "The engine couldn't be summoned." }
	end
	lastSummons[player] = now
	sendStatus(player)
	return { Success = true, Message = info.Name .. " ready!" }
end

-- Renting -------------------------------------------------------------------------------------------------------

local function rent(player: Player, engineId: unknown, segmentId: unknown): Result
	if not allow(player, "Rent") then
		return { Success = false, Message = "Please slow down." }
	end
	local info = getEngineInfo(engineId)
	local segment = if type(segmentId) == "string" then SiegeData.GetSegment(segmentId) else nil
	if not info or not segment then
		return { Success = false, Message = "Invalid request." }
	end

	local price = SiegeData.GetPrice(info, segment)
	local status = EconomyManager.BuySiegeTime(player, info.Id, segment.Minutes * 60, price)
	if status == "dollars" then
		return { Success = false, Message = string.format("Insufficient Dollars ($%d needed).", price) }
	elseif status == "cap" then
		local minutes = math.floor(SiegeData.MaxStoredSeconds / 60)
		return { Success = false, Message = string.format("You can store at most %d minutes per engine.", minutes) }
	elseif status ~= "ok" then
		return { Success = false, Message = "Player data not loaded." }
	end
	return { Success = true, Message = string.format("Rented the %s for %s!", info.Name, segment.Label) }
end

-- Firing --------------------------------------------------------------------------------------------------------

-- False for NaN and infinities too
local function isUsable(v: Vector3): boolean
	return math.abs(v.X) < 1e5 and math.abs(v.Y) < 1e5 and math.abs(v.Z) < 1e5
end

-- Launch velocity towards the target. Out of reach, it throws as far as it can in that direction.
-- SiegeController predicts the landing with the same formula.
local function solveArc(origin: Vector3, target: Vector3, speed: number, lowArc: boolean): Vector3
	local offset = target - origin
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local d = math.max(flat.Magnitude, 0.1)
	local direction = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local g = Constants.Siege.Gravity
	local v2 = speed * speed
	local discriminant = v2 * v2 - g * (g * d * d + 2 * offset.Y * v2)
	local tangent = v2 / (g * d)
	if discriminant >= 0 then
		tangent = (v2 + (if lowArc then -1 else 1) * math.sqrt(discriminant)) / (g * d)
	end
	local cosine = 1 / math.sqrt(1 + tangent * tangent)
	return direction * speed * cosine + Vector3.new(0, speed * tangent * cosine, 0)
end

-- The first solid thing along the arc, and how long the shot takes to reach it
local function traceArc(origin: Vector3, velocity: Vector3): (Vector3, number)
	local params = solidRayParams(false)
	local gravity = Vector3.new(0, Constants.Siege.Gravity, 0)
	local previous = origin
	local t = 0
	while t < ARC_MAX_SECONDS and previous.Y > -100 do
		local nextTime = t + ARC_STEP_SECONDS
		local nextPoint = origin + velocity * nextTime - gravity * (nextTime * nextTime / 2)
		local step = nextPoint - previous
		local hit = workspace:Raycast(previous, step, params)
		if hit then
			local fraction = (hit.Position - previous).Magnitude / math.max(step.Magnitude, 1e-3)
			return hit.Position, t + fraction * ARC_STEP_SECONDS
		end
		previous = nextPoint
		t = nextTime
	end
	return previous, t
end

local function strike(player: Player, info: Types.SiegeEngineInfo, hitPosition: Vector3)
	DestructionEngine.Strike(player, {
		Id = info.Id,
		Damage = info.Damage,
		Radius = info.Radius,
		AlwaysFx = true,
	}, hitPosition)
end

-- Records a shot. A new engine's first shot costs at least one reload of rented time: without that, summoning,
-- firing and dismissing would fire almost for free.
local function useShot(engine: Engine, now: number)
	local player = engine.Player
	lastShots[player] = now
	if engine.Fired then
		return
	end
	engine.Fired = true
	local shortfall = engine.Info.Cooldown - (now - engine.SummonedAt)
	if shortfall > 0 then
		EconomyManager.ChargeSiegeTime(player, shortfall)
		sendStatus(player)
	end
end

local function fire(player: Player, target: unknown)
	if not allow(player, "Fire") then
		return
	end
	local engine = engines[player]
	if not engine then
		return
	end
	local humanoid = engine.Humanoid
	if engine.Seat.Occupant ~= humanoid or not (humanoid.Health > 0) then
		return
	end
	local info = engine.Info
	local now = os.clock()
	if now - (lastShots[player] or -math.huge) < info.Cooldown * COOLDOWN_SLACK then
		return
	end
	local remaining = EconomyManager.SettleSiegeClock(player)
	if not remaining or remaining <= 0 then
		return
	end

	local ramStrike = engine.Spec.RamStrike
	if ramStrike then
		useShot(engine, now)
		strike(player, info, engine.Model:GetPivot() * ramStrike)
		return
	end

	if typeof(target) ~= "Vector3" or not isUsable(target) then
		return
	end
	local muzzle = engine.Model:FindFirstChild("Muzzle", true)
	if not muzzle or not muzzle:IsA("Attachment") then
		return
	end
	-- Range is measured from the middle of the engine, as the client shows it
	local centre = engine.Model:GetPivot().Position
	local flat = Vector3.new(target.X - centre.X, 0, target.Z - centre.Z)
	local distance = flat.Magnitude
	if not (distance >= info.MinRange - RANGE_SLACK and distance > 0) then
		return
	end
	local aim: Vector3 = target
	if distance > info.MaxRange then
		local reach = flat.Unit * info.MaxRange
		aim = Vector3.new(centre.X + reach.X, target.Y, centre.Z + reach.Z)
	end

	useShot(engine, now)
	local origin = muzzle.WorldPosition
	local velocity = solveArc(origin, aim, info.LaunchSpeed, info.Id == "ballista")
	local impact, flightTime = traceArc(origin, velocity)

	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.SiegeLaunched) :: RemoteEvent?
	if remote then
		local shot: Types.SiegeShot = {
			EngineId = info.Id,
			Model = engine.Model,
			Origin = origin,
			Velocity = velocity,
			FlightTime = flightTime,
			Impact = impact,
		}
		remote:FireAllClients(shot)
	end
	-- A shot in flight still lands after the engine is gone
	task.delay(flightTime, function()
		if player:IsDescendantOf(Players) then
			strike(player, info, impact)
		end
	end)
end

-- Upkeep --------------------------------------------------------------------------------------------------------

local function check(engine: Engine, now: number)
	local player = engine.Player
	local humanoid = engine.Humanoid
	if not engine.Model.Parent or not (humanoid.Health > 0) then
		removeEngine(player)
		return
	end
	local remaining = EconomyManager.SettleSiegeClock(player)
	if not remaining then
		removeEngine(player)
		return
	end
	if remaining <= 0 then
		removeEngine(player, "Your " .. engine.Info.Name .. " rental has ended.")
		return
	end

	if engine.Seat.Occupant == humanoid then
		engine.Sat = true
	elseif engine.Sat or now - engine.SummonedAt > SIT_GRACE_SECONDS then
		-- Nobody can climb back on, so an empty engine is packed away and its time kept
		removeEngine(player, engine.Info.Name .. " packed away. Your time is saved.")
		return
	else
		engine.Seat:Sit(humanoid)
	end

	if remaining > Constants.Siege.WarnSeconds then
		engine.Warned = false
	elseif not engine.Warned then
		engine.Warned = true
		notify(player, string.format("%d seconds left on your %s!", math.ceil(remaining), engine.Info.Name), "info")
	end
	if now - engine.LastStatus >= STATUS_SECONDS then
		sendStatus(player)
	end
end

local sinceCheck = 0

local function onHeartbeat(dt: number)
	if next(engines) == nil then
		return
	end
	local step = math.min(dt, 0.1)
	sinceCheck += dt
	local checking = sinceCheck >= CHECK_SECONDS
	if checking then
		sinceCheck = 0
	end
	local now = os.clock()
	for player, engine in engines do
		if checking then
			check(engine, now)
		end
		if engines[player] == engine then
			drive(engine, step)
		end
	end
end

local function connectFunction(name: string, handler: (Player, unknown, unknown) -> Result)
	local remote = ReplicatedStorage:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteFunction") then
		warn(string.format("[SiegeService] RemoteFunction %s is missing", name))
		return
	end
	remote.OnServerInvoke = function(player: Player, first: unknown, second: unknown): Result
		return handler(player, first, second)
	end
end

local function connectEvent(name: string, handler: (Player, unknown) -> ())
	local remote = ReplicatedStorage:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteEvent") then
		warn(string.format("[SiegeService] RemoteEvent %s is missing", name))
		return
	end
	remote.OnServerEvent:Connect(handler)
end

function SiegeService.Init()
	connectFunction(Constants.Remotes.RentSiege, rent)
	connectFunction(Constants.Remotes.SummonSiege, summon)
	connectEvent(Constants.Remotes.DismissSiege, function(player: Player)
		if allow(player, "Dismiss") then
			removeEngine(player)
		end
	end)
	connectEvent(Constants.Remotes.FireSiege, fire)

	EconomyManager.ProfileLoaded:Connect(sendStatus)
	EconomyManager.SiegeTimeChanged:Connect(sendStatus)
	Players.PlayerRemoving:Connect(function(player: Player)
		removeEngine(player)
		buckets[player] = nil
		lastSummons[player] = nil
		lastShots[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		sendStatus(player)
	end

	RunService.Heartbeat:Connect(onHeartbeat)
	print("[SiegeService] Siege engines ready.")
end

return SiegeService
