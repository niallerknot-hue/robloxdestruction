--!strict
-- The rules of the four weapons. Clients only ask: the server checks the weapon in hand, the reach, the line of
-- sight and the timing, then does the damage through DestructionEngine.Strike and tells everyone what to draw.
-- Nothing here yields while handling a request, so a player's requests can never overlap.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local Constants = require(Shared:WaitForChild("Constants"))
local RailData = require(Shared:WaitForChild("RailData"))
local Types = require(Shared:WaitForChild("Types"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local WeaponData = require(Shared:WaitForChild("WeaponData"))
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)

local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
-- How early a request may arrive, for network jitter. It shortens no later wait.
local JITTER_SLACK = 0.12
local MAX_REQUESTS_PER_SECOND = 30
local REACH_SLACK = 8 -- studs a ranged target may be past the weapon's range, as the thrower moves
local CLIP_TOLERANCE = 1 -- a strike point this close to what blocks it is left as sent

local CHARGE_SECONDS = 1
local CHARGE_SLACK = 0.15
local CHARGE_EXPIRES = 30
local SLAM_REACH = 12 -- the landing, from where the server sees the player
local SLAM_FACING_DEGREES = 75
local CRACK_STEP = 6
local CRACK_INTERVAL = 0.05
local CRACK_RADIUS = 0.65 -- of the slam's radius

local HOOK_SPEED = 220
local MISS_COOLDOWN = 1
local HOOK_SECOND_RISE = 6
local HOOK_SECOND_DAMAGE = 0.6

local GRAVITY = Vector3.new(0, -90, 0) -- the barrel's arc; WeaponEffects uses the same
local THROW_SPEED = 75
local MAX_FLIGHT = 3
local ARC_STEPS = 24
local BARREL_STANDOFF = 1.1 -- from the surface to the barrel's middle
local BARREL_LIFETIME = 60
local FUSE_LEAD = 0.25
local BARREL_INTERVAL = 0.14

local DRAGON_DELAY = 2.2
local DRAGON_INTERVAL = 0.12
local DRAGON_STEP = 10
local DRAGON_LEAD = 10 -- the fire starts this far before the aimed point
local DRAGON_HEIGHT = 4 -- above the ground, where each strike lands

-- Whoever is driving from one of these seats has their hands full. Passengers don't.
local DRIVING_SEATS =
	{ "SiegeSeat", RailData.SeatAttribute, BalloonData.HelmAttribute, VehicleData.Gun.BoatHelmAttribute }

type Barrel = { Id: string, Position: Vector3 }

type State = {
	Life: number, -- bumped on death and leaving, so anything still pending is dropped
	NextSwing: number,
	NextThrow: number,
	ReadyAt: { [string]: number }, -- slam, chain and horn, server time
	ChargeStarted: number?,
	Hooking: boolean,
	Stock: number,
	Capacity: number,
	RechargeAt: number?,
	Placed: { Barrel },
	NextBarrelId: number,
	Window: number,
	Requests: number,
}

type Shooter = { Player: Player, Root: BasePart, Level: Types.WeaponLevel, State: State }

local WeaponService = {}

local states: { [Player]: State } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function stateOf(player: Player): State
	local state = states[player]
	if not state then
		state = {
			Life = 0,
			NextSwing = 0,
			NextThrow = 0,
			ReadyAt = {},
			ChargeStarted = nil,
			Hooking = false,
			Stock = 0,
			Capacity = 0,
			RechargeAt = nil,
			Placed = {},
			NextBarrelId = 0,
			Window = 0,
			Requests = 0,
		}
		states[player] = state
	end
	return state
end

local function levelOf(player: Player, weaponId: string): Types.WeaponLevel?
	local data = EconomyManager.GetPlayerData(player)
	if not data or not data.OwnedWeapons[weaponId] then
		return nil
	end
	return WeaponData.GetStats(data.WeaponLevels, weaponId)
end

local function remoteNamed(name: string): RemoteEvent?
	local remote = ReplicatedStorage:FindFirstChild(name)
	return if remote and remote:IsA("RemoteEvent") then remote else nil
end

local function broadcast(effect: Types.WeaponEffect)
	local remote = remoteNamed(Constants.Remotes.WeaponEffect)
	if remote then
		remote:FireAllClients(effect)
	end
end

local function sendStatus(player: Player, status: Types.WeaponStatus)
	local remote = remoteNamed(Constants.Remotes.WeaponStatus)
	if remote and player:IsDescendantOf(Players) then
		remote:FireClient(player, status)
	end
end

local function setReady(player: Player, state: State, weaponId: string, readyAt: number)
	state.ReadyAt[weaponId] = readyAt
	sendStatus(player, { WeaponId = weaponId, ReadyAt = readyAt })
end

local function isReady(state: State, weaponId: string): boolean
	return now() >= (state.ReadyAt[weaponId] or 0) - JITTER_SLACK
end

local function sendBarrels(player: Player, state: State)
	sendStatus(player, {
		WeaponId = "powder_barrels",
		ReadyAt = state.RechargeAt or 0,
		Stock = state.Stock,
		Placed = #state.Placed,
	})
end

-- Alive, on foot (or a passenger) and holding this weapon
local function rootOf(player: Player, weaponId: string): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or not (humanoid.Health > 0) or not root or not root:IsA("BasePart") then
		return nil
	end
	local seat = humanoid.SeatPart
	if seat then
		for _, attribute in DRIVING_SEATS do
			if seat:GetAttribute(attribute) == true then
				return nil
			end
		end
	end
	for _, child in character:GetChildren() do
		if
			child:IsA("Tool")
			and child:GetAttribute("IsDestructionWeapon") == true
			and child:GetAttribute("WeaponId") == weaponId
		then
			return root
		end
	end
	return nil
end

local function shooter(player: Player, weaponId: string): Shooter?
	local root = rootOf(player, weaponId)
	local level = levelOf(player, weaponId)
	if not root or not level then
		return nil
	end
	return { Player = player, Root = root, Level = level, State = stateOf(player) }
end

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function facingOf(root: BasePart): Vector3
	local look = flat(root.CFrame.LookVector)
	return if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
end

-- Solid things only: broken parts, debris and characters are looked through
local function sightParams(): RaycastParams
	local ignored: { Instance } = {}
	local debris = workspace:FindFirstChild(DEBRIS_FOLDER)
	if debris then
		table.insert(ignored, debris)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	return params
end

local function firstSolid(from: Vector3, to: Vector3): RaycastResult?
	local offset = to - from
	if offset.Magnitude < 0.01 then
		return nil
	end
	-- A little past the point, so one lying on a surface still finds it
	return workspace:Raycast(from, offset + offset.Unit, sightParams())
end

-- A melee point can't be on the far side of a wall
local function clip(from: Vector3, point: Vector3): Vector3
	local result = firstSolid(from, point)
	if result and (result.Position - from).Magnitude < (point - from).Magnitude - CLIP_TOLERANCE then
		return result.Position
	end
	return point
end

-- The height of the floor or street under a point, looking through buildings that can be knocked down
local function groundHeight(point: Vector3, above: number): number
	local params = sightParams()
	local from = point + Vector3.new(0, above, 0)
	for _ = 1, 8 do
		local result = workspace:Raycast(from, Vector3.new(0, -(above + 300), 0), params)
		if not result then
			break
		end
		if not CollectionService:HasTag(result.Instance, Constants.Tags.Destructible) then
			return result.Position.Y
		end
		params:AddToFilter(result.Instance)
	end
	return point.Y
end

local function strike(player: Player, id: string, damage: number, radius: number, position: Vector3, pull: Vector3?)
	DestructionEngine.Strike(player, {
		Id = id,
		Damage = damage,
		Radius = radius,
		AlwaysFx = false,
		Pull = pull,
	}, position)
end

-- Runs a strike later, unless its owner has died or left by then
local function later(player: Player, state: State, delay: number, action: () -> ())
	local life = state.Life
	task.delay(delay, function()
		if state.Life == life and player:IsDescendantOf(Players) then
			action()
		end
	end)
end

---- War Hammer ----

local function swing(player: Player, position: Vector3)
	local who = shooter(player, "war_hammer")
	if not who then
		return
	end
	local offset = position - who.Root.Position
	local reach = Constants.Combat.MeleeReach + Constants.Combat.MeleeServerSlack
	if not (offset.Magnitude <= reach) then
		return
	end
	local toStrike = flat(offset)
	local facing = math.cos(math.rad(Constants.Combat.MeleeFacingDegrees))
	-- A wall right in front clips the point to almost nothing ahead, which is still a fair swing
	if toStrike.Magnitude > 1 and not (facingOf(who.Root):Dot(toStrike.Unit) >= facing) then
		return
	end
	local state = who.State
	local time = os.clock()
	if time < state.NextSwing - JITTER_SLACK then
		return
	end
	state.NextSwing = math.max(state.NextSwing, time) + who.Level.Cooldown
	state.ChargeStarted = nil
	strike(player, "war_hammer", who.Level.Damage, who.Level.Radius, clip(who.Root.Position, position))
end

local function charge(player: Player)
	local who = shooter(player, "war_hammer")
	if who and isReady(who.State, "war_hammer") then
		who.State.ChargeStarted = os.clock()
	end
end

local function slam(player: Player, position: Vector3)
	local who = shooter(player, "war_hammer")
	if not who then
		return
	end
	local state, level = who.State, who.Level
	local started = state.ChargeStarted
	local held = if started then os.clock() - started else 0
	if held < CHARGE_SECONDS - CHARGE_SLACK or held > CHARGE_EXPIRES or not isReady(state, "war_hammer") then
		return
	end
	local offset = position - who.Root.Position
	local ahead = flat(offset)
	local forward = facingOf(who.Root)
	if not (ahead.Magnitude <= SLAM_REACH and math.abs(offset.Y) <= SLAM_REACH) then
		return
	end
	if ahead.Magnitude > 2 and not (forward:Dot(ahead.Unit) >= math.cos(math.rad(SLAM_FACING_DEGREES))) then
		return
	end

	state.ChargeStarted = nil
	state.NextSwing = os.clock() + level.Cooldown
	setReady(player, state, "war_hammer", now() + (level.SlamCooldown :: number))

	local centre = clip(who.Root.Position, position)
	local damage = level.SlamDamage :: number
	local radius = level.SlamRadius :: number
	local points: { Vector3 } = {}
	for distance = CRACK_STEP, level.SlamLength :: number, CRACK_STEP do
		local point = centre + forward * distance
		table.insert(points, Vector3.new(point.X, groundHeight(point, 6) + 2.5, point.Z))
	end
	broadcast({
		Kind = "Slam",
		UserId = player.UserId,
		Origin = centre,
		Target = if #points > 0 then points[#points] else centre,
		StartAt = now(),
		Duration = #points * CRACK_INTERVAL,
		Radius = radius,
		Points = points,
		Interval = CRACK_INTERVAL,
	})
	strike(player, "war_hammer_slam", damage, radius, centre)
	for index, point in points do
		later(player, state, index * CRACK_INTERVAL, function()
			strike(player, "war_hammer_slam", damage, radius * CRACK_RADIUS, point)
		end)
	end
end

---- Grapple Chain ----

local function inRange(root: BasePart, position: Vector3, range: number?): boolean
	return range ~= nil and (position - root.Position).Magnitude <= range + REACH_SLACK
end

local function hookEffect(
	player: Player,
	kind: "HookThrown" | "HookTorn" | "HookMissed" | "BarrelsCleared",
	from: Vector3,
	to: Vector3
): Types.WeaponEffect
	return {
		Kind = kind,
		UserId = player.UserId,
		Origin = from,
		Target = to,
		StartAt = now(),
		Duration = 0,
		Radius = 0,
	}
end

local function hook(player: Player, position: Vector3)
	local who = shooter(player, "grapple_chain")
	if not who or not isReady(who.State, "grapple_chain") or who.State.Hooking then
		return
	end
	local state, level, root = who.State, who.Level, who.Root
	if not inRange(root, position, level.Range) then
		return
	end

	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local result = firstSolid(origin, position)
	local bite = if result then result.Position else position
	local flight = (bite - origin).Magnitude / HOOK_SPEED
	local effect = hookEffect(player, "HookThrown", origin, bite)
	effect.Radius = level.Radius
	effect.Normal = if result then result.Normal else nil

	if not result or not DestructionEngine.HasTarget(bite, level.Radius * 0.5) then
		-- Duration 0 tells the clients it will fall back
		effect.Kind = "HookMissed"
		effect.Duration = flight
		setReady(player, state, "grapple_chain", now() + MISS_COOLDOWN)
		broadcast(effect)
		return
	end

	local strain = level.StrainSeconds :: number
	effect.Duration = flight + strain
	effect.Interval = flight -- when it bites
	state.Hooking = true
	setReady(player, state, "grapple_chain", now() + level.Cooldown)
	broadcast(effect)

	later(player, state, flight + strain, function()
		state.Hooking = false
		local character = player.Character
		local current = character and character:FindFirstChild("HumanoidRootPart")
		local from = if current and current:IsA("BasePart") then current.Position else origin
		local pull = flat(from - bite)
		local torn = hookEffect(player, "HookTorn", from, bite)
		torn.Radius = level.Radius
		broadcast(torn)
		strike(player, "grapple_chain", level.Damage, level.Radius, bite, pull)
		local higher = bite + Vector3.new(0, HOOK_SECOND_RISE, 0)
		strike(player, "grapple_chain", level.Damage * HOOK_SECOND_DAMAGE, level.Radius, higher, pull)
	end)
end

---- Powder Barrels ----

-- Brings the stock up to date: a bigger level adds room, and one barrel returns every Recharge while there is room.
-- True if anything the player sees has changed.
local function updateStock(state: State, level: Types.WeaponLevel): boolean
	local capacity = level.Count :: number
	local recharge = level.Recharge :: number
	local before, beforeAt = state.Stock, state.RechargeAt
	if capacity ~= state.Capacity then
		state.Stock = math.max(0, state.Stock + capacity - state.Capacity)
		state.Capacity = capacity
	end
	local time = now()
	while state.Stock + #state.Placed < capacity do
		local due = state.RechargeAt
		if not due then
			state.RechargeAt = time + recharge
			break
		elseif time < due then
			break
		end
		state.Stock += 1
		state.RechargeAt = due + recharge
	end
	if state.Stock + #state.Placed >= capacity then
		state.RechargeAt = nil
	end
	return state.Stock ~= before or state.RechargeAt ~= beforeAt
end

-- Follows the thrown barrel's arc to the first thing it hits
local function traceArc(origin: Vector3, velocity: Vector3): (RaycastResult?, number)
	local params = sightParams()
	local from = origin
	local step = MAX_FLIGHT / ARC_STEPS
	for index = 1, ARC_STEPS do
		local t = index * step
		local to = origin + velocity * t + GRAVITY * (t * t / 2)
		local result = workspace:Raycast(from, to - from, params)
		if result then
			local share = (result.Position - from).Magnitude / math.max((to - from).Magnitude, 1e-3)
			return result, t - step + step * share
		end
		from = to
	end
	return nil, 0
end

-- Sets these barrels off one after another. They are already out of the placed list.
local function light(player: Player, state: State, barrels: { Barrel }, level: Types.WeaponLevel)
	local points: { Vector3 } = {}
	for _, barrel in barrels do
		table.insert(points, barrel.Position)
	end
	broadcast({
		Kind = "BarrelsLit",
		UserId = player.UserId,
		Origin = points[1],
		Target = points[#points],
		StartAt = now() + FUSE_LEAD,
		Duration = FUSE_LEAD + (#points - 1) * BARREL_INTERVAL,
		Radius = level.Radius,
		Points = points,
		Interval = BARREL_INTERVAL,
	})
	for index, point in points do
		later(player, state, FUSE_LEAD + (index - 1) * BARREL_INTERVAL, function()
			strike(player, "powder_barrel", level.Damage, level.Radius, point)
		end)
	end
end

local function throw(player: Player, position: Vector3)
	local who = shooter(player, "powder_barrels")
	if not who then
		return
	end
	local state, level, root = who.State, who.Level, who.Root
	local time = os.clock()
	updateStock(state, level)
	if state.Stock < 1 or time < state.NextThrow - JITTER_SLACK or not inRange(root, position, level.Range) then
		sendBarrels(player, state)
		return
	end

	local origin = root.Position + Vector3.new(0, 2, 0)
	local seconds = math.clamp((position - origin).Magnitude / THROW_SPEED, 0.3, 0.9)
	local velocity = (position - origin - GRAVITY * (seconds * seconds / 2)) / seconds
	local result, flight = traceArc(origin, velocity)
	if not result then
		return
	end

	state.NextThrow = math.max(state.NextThrow, time) + level.Cooldown
	state.Stock -= 1
	state.NextBarrelId += 1
	local barrel: Barrel = {
		Id = string.format("%d.%d", player.UserId, state.NextBarrelId),
		Position = result.Position + result.Normal * BARREL_STANDOFF,
	}
	table.insert(state.Placed, barrel)
	sendBarrels(player, state)
	broadcast({
		Kind = "BarrelStuck",
		UserId = player.UserId,
		Origin = origin,
		Target = barrel.Position,
		StartAt = now(),
		Duration = flight,
		Radius = level.Radius,
		Id = barrel.Id,
		Normal = result.Normal,
	})

	-- A forgotten barrel goes off by itself
	later(player, state, BARREL_LIFETIME, function()
		local index = table.find(state.Placed, barrel)
		if index then
			table.remove(state.Placed, index)
			light(player, state, { barrel }, level)
			sendBarrels(player, state)
		end
	end)
end

local function detonate(player: Player)
	local who = shooter(player, "powder_barrels")
	if not who or #who.State.Placed == 0 then
		return
	end
	local state = who.State
	local barrels = state.Placed
	state.Placed = {}
	light(player, state, barrels, who.Level)
	updateStock(state, who.Level)
	sendBarrels(player, state)
end

---- Dragon Horn ----

local function dragon(player: Player, position: Vector3)
	local who = shooter(player, "dragon_horn")
	if not who or not isReady(who.State, "dragon_horn") then
		return
	end
	local state, level, root = who.State, who.Level, who.Root
	-- The dragon comes from the sky, so walls in between don't matter
	if not inRange(root, position, level.Range) then
		return
	end

	setReady(player, state, "dragon_horn", now() + level.Cooldown)
	local away = flat(position - root.Position)
	local direction = if away.Magnitude > 1 then away.Unit else facingOf(root)
	local start = position - direction * DRAGON_LEAD
	local points: { Vector3 } = {}
	for distance = 0, level.Length :: number, DRAGON_STEP do
		local point = start + direction * distance
		point = Vector3.new(point.X, position.Y, point.Z)
		table.insert(points, Vector3.new(point.X, groundHeight(point, 30), point.Z))
	end
	broadcast({
		Kind = "Dragon",
		UserId = player.UserId,
		Origin = root.Position,
		Target = position,
		StartAt = now(),
		Duration = DRAGON_DELAY + (#points - 1) * DRAGON_INTERVAL,
		Radius = level.Radius,
		Points = points,
		Interval = DRAGON_INTERVAL,
	})
	for index, point in points do
		later(player, state, DRAGON_DELAY + (index - 1) * DRAGON_INTERVAL, function()
			strike(player, "dragon_fire", level.Damage, level.Radius, point + Vector3.new(0, DRAGON_HEIGHT, 0))
		end)
	end
end

---- Requests ----

local actions: { [string]: (Player, Vector3) -> () } = {
	Swing = swing,
	Charge = charge,
	Slam = slam,
	Hook = hook,
	Throw = throw,
	Detonate = detonate,
	Dragon = dragon,
}

local function onRequest(player: Player, action: unknown, position: unknown)
	-- A request can arrive after the player has left; don't recreate their state
	if not player:IsDescendantOf(Players) or typeof(action) ~= "string" or typeof(position) ~= "Vector3" then
		return
	end
	-- False for NaN and infinities too
	if not (math.abs(position.X) < 1e5 and math.abs(position.Y) < 1e5 and math.abs(position.Z) < 1e5) then
		return
	end
	local handler = actions[action]
	if not handler then
		return
	end
	local state = stateOf(player)
	local time = os.clock()
	if time - state.Window >= 1 then
		state.Window = time
		state.Requests = 0
	end
	state.Requests += 1
	if state.Requests <= MAX_REQUESTS_PER_SECOND then
		handler(player, position)
	end
end

-- Death and leaving: nothing still on its way lands, and barrels and chains vanish
local function cancel(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.Life += 1
	state.ChargeStarted = nil
	if state.Hooking then
		state.Hooking = false
		broadcast(hookEffect(player, "HookMissed", Vector3.zero, Vector3.zero))
	end
	table.clear(state.Placed)
	broadcast(hookEffect(player, "BarrelsCleared", Vector3.zero, Vector3.zero))
end

local function watch(player: Player)
	local function onCharacter(character: Model)
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(function()
					cancel(player)
				end)
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function()
		cancel(player)
	end)
	if player.Character then
		onCharacter(player.Character)
	end
end

local function rechargeBarrels()
	for player, state in states do
		if state.Capacity > 0 then
			local level = levelOf(player, "powder_barrels")
			if level and updateStock(state, level) then
				sendBarrels(player, state)
			end
		end
	end
end

function WeaponService.Init()
	local remote = remoteNamed(Constants.Remotes.WeaponAction)
	if remote then
		remote.OnServerEvent:Connect(onRequest)
	else
		warn("[WeaponService] WeaponAction remote is missing")
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		cancel(player)
		states[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			rechargeBarrels()
		end
	end)
end

return WeaponService
