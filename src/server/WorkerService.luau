--!strict
-- The wrecking crew on the server. There is no model here: the server holds where each helper is and what it is
-- doing, decides every hit, and sends only the changes. CrewController draws them.
--
-- CrewChanged carries a list of records. A record replaces everything the client knows about that helper:
--   { Key, Owner, Worker, Level, Mode = "walk", Points, Since, Speed }  walking the points, starting at Since
--   { Key, Owner, Worker, Level, Mode = "work", Points, Face, Since }   hitting Face, first at Since, then every Cooldown
--   { Key, Owner, Worker, Level, Mode = "idle", Points, Face? }
--   { Key, Gone = true }
-- The employer alone is also sent { Key, Paid } when a helper's hit earns money.
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local WorkerData = require(Shared:WaitForChild("WorkerData"))
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)

local WorkerService = {}

local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
local SQUARE = Vector3.zero
local NEAR_SEARCH = 14 -- tried first from where the helper stands, which scans very few bricks
local CLAIM_DISTANCE = 4 -- two helpers don't pick bricks closer together than this
-- Allowances across every helper, per second
local NEAR_SEARCHES = 20
local FULL_SEARCHES = 5
local PATHS = 4
local PATH_WAIT_SECONDS = 1.5 -- then a straight line
local FOLLOW_SPEED = 17 -- keeps up with a walking player
local FOLLOW_SECONDS = 0.8
local WARP_DISTANCE = 60 -- a resting helper this far behind just catches up
local AVOID_SECONDS = 60
local FAILS_TO_AVOID = 3
local REST_REQUEST_SECONDS = 0.5

type Mode = "walk" | "work" | "idle"

type Worker = {
	Key: number,
	Owner: Player,
	Id: string,
	Level: number,
	Mode: Mode,
	Points: { Vector3 }, -- the walk, or just where the helper stands
	Since: number, -- server time the walk started, or the first hit lands
	Speed: number,
	Arrive: number,
	Face: Vector3?,
	Target: Vector3?, -- the brick being walked to or hit
	TargetId: string?, -- its structure
	NextAt: number, -- when to look at this helper again
	Planning: boolean, -- a path is being computed
	Plan: number, -- bumped to drop an answer that is no longer wanted
	WaitingSince: number?, -- for a path allowance
	Tries: number,
	Fails: { [string]: number },
	Avoid: { [string]: boolean },
	AvoidUntil: number,
	PathFails: number,
	Gone: boolean,
}

type Allowance = { Rate: number, Left: number }

local workers: { Worker } = {}
local resting: { [Player]: boolean } = {}
local dirty: { [Worker]: boolean } = {}
local removed: { number } = {}
local paying: { [Vector3]: Worker } = {} -- by hit position
local lastRest: { [Player]: number } = {}
local nextKey = 1
local nearSearches: Allowance = { Rate = NEAR_SEARCHES, Left = 2 }
local fullSearches: Allowance = { Rate = FULL_SEARCHES, Left = 2 }
local paths: Allowance = { Rate = PATHS, Left = 2 }
local cursor = 0
local remote: RemoteEvent? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flat(offset: Vector3): number
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

local function refill(allowance: Allowance, delta: number)
	allowance.Left = math.min(allowance.Left + allowance.Rate * delta, math.max(2, allowance.Rate / 2))
end

local function take(allowance: Allowance): boolean
	if allowance.Left < 1 then
		return false
	end
	allowance.Left -= 1
	return true
end

-- World queries see only solid scenery: no characters and no debris
local function solidOnly(): { Instance }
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
	return ignored
end

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = solidOnly()
	params.RespectCanCollide = true
	return params
end

-- The ground below a point, looking from startY
local function groundAt(position: Vector3, startY: number): Vector3
	local origin = Vector3.new(position.X, startY, position.Z)
	local result = workspace:Raycast(origin, Vector3.new(0, -40, 0), rayParams())
	return if result then result.Position else Vector3.new(position.X, startY - 3, position.Z)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function inVillage(position: Vector3): boolean
	for _, zone in Constants.Zones do
		if
			position.X >= zone.MinX
			and position.X <= zone.MaxX
			and position.Z >= zone.MinZ
			and position.Z <= zone.MaxZ
		then
			return zone.Id == "Village"
		end
	end
	return false
end

-- What the helpers work around: their employer, or the square when the employer is away
local function workCentre(player: Player): Vector3
	local root = rootOf(player)
	if root and inVillage(root.Position) then
		return root.Position
	end
	return SQUARE
end

-- Where the helper is at this moment
local function positionNow(worker: Worker): Vector3
	local points = worker.Points
	if worker.Mode ~= "walk" then
		return points[1]
	end
	local left = math.max(0, now() - worker.Since) * worker.Speed
	for index = 2, #points do
		local length = (points[index] - points[index - 1]).Magnitude
		if left < length then
			return points[index - 1]:Lerp(points[index], left / length)
		end
		left -= length
	end
	return points[#points]
end

local function stand(worker: Worker, position: Vector3, face: Vector3?)
	worker.Plan += 1
	worker.Planning = false
	worker.Mode = "idle"
	worker.Points = { position }
	worker.Face = face
	dirty[worker] = true
end

local function walk(worker: Worker, points: { Vector3 }, speed: number)
	local length = 0
	for index = 2, #points do
		length += (points[index] - points[index - 1]).Magnitude
	end
	worker.Mode = "walk"
	worker.Points = points
	worker.Since = now()
	worker.Speed = speed
	worker.Arrive = worker.Since + length / speed
	worker.Face = nil
	worker.NextAt = if worker.Target then worker.Arrive else math.min(worker.Arrive, worker.Since + FOLLOW_SECONDS)
	dirty[worker] = true
end

local function dropTarget(worker: Worker)
	worker.Target = nil
	worker.TargetId = nil
end

-- A structure that keeps proving unreachable is left alone for a while
local function giveUp(worker: Worker)
	local id = worker.TargetId
	if id then
		local fails = (worker.Fails[id] or 0) + 1
		worker.Fails[id] = fails
		if fails >= FAILS_TO_AVOID then
			worker.Avoid[id] = true
			worker.AvoidUntil = now() + AVOID_SECONDS
		end
	end
	worker.Tries += 1
	dropTarget(worker)
	worker.NextAt = now() + 0.5
end

local function straightPoints(from: Vector3, to: Vector3): { Vector3 }
	local points = { from }
	local steps = math.floor(flat(to - from) / 8)
	for step = 1, steps do
		local point = from:Lerp(to, step / (steps + 1))
		table.insert(points, groundAt(point, point.Y + 4))
	end
	table.insert(points, to)
	return points
end

local function isClear(worker: Worker, from: Vector3, to: Vector3): boolean
	local scale = WorkerData.Workers[worker.Id].Scale
	local lift = Vector3.new(0, 1.3 + 1.2 * scale, 0)
	return workspace:Spherecast(from + lift, 0.9 * scale, to - from, rayParams()) == nil
end

local function computePath(worker: Worker, from: Vector3, goal: Vector3, speed: number)
	local scale = WorkerData.Workers[worker.Id].Scale
	local path = PathfindingService:CreatePath({
		AgentRadius = 1.3 * scale,
		AgentHeight = 5 * scale,
		AgentCanJump = false,
		WaypointSpacing = math.huge,
	})
	stand(worker, from) -- waits where it is for the answer
	worker.Planning = true
	local plan = worker.Plan

	task.spawn(function()
		local ok = pcall(path.ComputeAsync, path, from, goal)
		if worker.Gone or worker.Plan ~= plan then
			return
		end
		worker.Planning = false
		if ok and path.Status == Enum.PathStatus.Success then
			local points = { from }
			for _, waypoint in path:GetWaypoints() do
				table.insert(points, waypoint.Position)
			end
			table.insert(points, goal)
			worker.PathFails = 0
			walk(worker, points, speed)
			return
		end
		worker.PathFails += 1
		if not worker.Target or worker.PathFails > FAILS_TO_AVOID then
			-- Following, or stuck somewhere the navmesh doesn't cover: walk straight out of it
			worker.PathFails = 0
			walk(worker, straightPoints(from, goal), speed)
		else
			giveUp(worker)
		end
	end)
end

-- Straight there if nothing is in the way, else by a path. Returns without moving while the allowance is used up.
local function goTo(worker: Worker, goal: Vector3, speed: number)
	local from = positionNow(worker)
	local clear = isClear(worker, from, goal)
	if not clear and take(paths) then
		worker.WaitingSince = nil
		computePath(worker, from, goal, speed)
	elseif clear or (worker.WaitingSince and now() - worker.WaitingSince > PATH_WAIT_SECONDS) then
		worker.WaitingSince = nil
		walk(worker, straightPoints(from, goal), speed)
	else
		worker.WaitingSince = worker.WaitingSince or now()
		if worker.Mode == "walk" then
			stand(worker, from)
		end
		worker.NextAt = now() + 0.25
	end
end

-- Is the brick at this point still up? Broken ones lose the tag.
local function isStanding(point: Vector3): boolean
	for _, part in workspace:GetPartBoundsInRadius(point, 0.25) do
		if CollectionService:HasTag(part, Constants.Tags.Destructible) then
			return true
		end
	end
	return false
end

local function isClaimed(worker: Worker, point: Vector3): boolean
	for _, other in workers do
		if other ~= worker and other.Target and (other.Target - point).Magnitude < CLAIM_DISTANCE then
			return true
		end
	end
	return false
end

-- A place on the ground to hit a brick from, on the nearest open side to the helper
local function standingPoint(worker: Worker, target: Vector3): Vector3?
	local info = WorkerData.Workers[worker.Id]
	local reach = if info.Style == "Throw" then 9 else 1.8 + 1.7 * info.Scale
	local from = positionNow(worker)
	local toward = Vector3.new(from.X - target.X, 0, from.Z - target.Z)
	local base = if toward.Magnitude > 0.1 then math.atan2(toward.Z, toward.X) else 0
	local params = rayParams()
	for _, turn in { 0, 45, -45, 90, -90, 135, -135, 180 } do
		local angle = base + math.rad(turn)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local spot = target + out * reach
		-- Nothing but the brick itself between the spot and its middle
		local result = workspace:Raycast(spot, target - spot, params)
		if not result or (result.Position - target).Magnitude > 3 then
			continue
		end
		local ground = workspace:Raycast(spot, Vector3.new(0, -12, 0), params)
		if ground and target.Y - ground.Position.Y < 9 then
			return ground.Position
		end
	end
	return nil
end

-- A brick for this helper: one close by, else one near a spot of its own round the employer
local function findBrick(worker: Worker, centre: Vector3): (Vector3?, string?, boolean)
	local from = positionNow(worker)
	if worker.Tries == 0 and flat(from - centre) <= WorkerData.SearchRadius and take(nearSearches) then
		local point, id = DestructionEngine.FindWorkTarget(from, NEAR_SEARCH, worker.Avoid)
		if point and not isClaimed(worker, point) then
			return point, id, true
		end
	end
	if not take(fullSearches) then
		return nil, nil, false
	end
	local angle = worker.Key * 2.4 + worker.Tries * 1.3
	local probe = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (6 + worker.Key % 4 * 6)
	local point, id = DestructionEngine.FindWorkTarget(probe, WorkerData.SearchRadius, worker.Avoid)
	if point and worker.Tries < 4 and isClaimed(worker, point) then
		worker.Tries += 1
		return nil, nil, false
	end
	return point, id, true
end

local function seek(worker: Worker)
	local centre = workCentre(worker.Owner)
	local target, id, searched = findBrick(worker, centre)
	if not searched then
		worker.NextAt = now() + 0.2
		return
	end
	if not target then
		-- Nothing left standing: wait by the employer
		worker.NextAt = now() + 3
		if flat(positionNow(worker) - centre) > 20 then
			goTo(worker, groundAt(centre + Vector3.new(8, 0, worker.Key % 5 * 2), centre.Y + 4), WorkerData.WalkSpeed)
		elseif worker.Mode ~= "idle" then
			stand(worker, positionNow(worker))
		end
		return
	end
	worker.Target = target
	worker.TargetId = id
	local spot = standingPoint(worker, target)
	if not spot then
		giveUp(worker)
		return
	end
	goTo(worker, spot, WorkerData.WalkSpeed)
	if worker.WaitingSince then
		dropTarget(worker) -- look again when a path can be had
	end
end

local function startWork(worker: Worker)
	local at = worker.Points[#worker.Points]
	stand(worker, at, worker.Target)
	worker.Mode = "work"
	worker.Since = now() + WorkerData.Workers[worker.Id].Cooldown * 0.5
	worker.NextAt = worker.Since
	worker.Tries = 0
end

local function hit(worker: Worker)
	local target = worker.Target
	local info = WorkerData.Workers[worker.Id]
	if not target or flat(target - workCentre(worker.Owner)) > WorkerData.LeashRadius or not isStanding(target) then
		stand(worker, worker.Points[1])
		dropTarget(worker)
		worker.NextAt = now() + 0.3
		return
	end
	worker.NextAt += info.Cooldown
	if worker.NextAt < now() then
		worker.NextAt = now() + info.Cooldown
		worker.Since = worker.NextAt
		dirty[worker] = true
	end
	paying[target] = worker
	-- On its own thread, so an error there can't stop the crew
	task.spawn(DestructionEngine.Strike, worker.Owner, {
		Id = WorkerData.SourceId,
		Damage = WorkerData.GetDamage(worker.Id, worker.Level),
		Radius = info.Radius,
		AlwaysFx = false,
		FromWorker = true,
		PayFactor = WorkerData.GetPay(worker.Level),
	}, target)
end

-- Resting helpers stroll in a loose group behind their employer
local function follow(worker: Worker)
	worker.NextAt = now() + FOLLOW_SECONDS
	local root = rootOf(worker.Owner)
	if not root then
		return
	end
	local slot = table.find(WorkerData.Order, worker.Id) or 1
	local behind = root.CFrame * Vector3.new(((slot - 1) % 3 - 1) * 4, 0, 6 + math.floor((slot - 1) / 3) * 5)
	local goal = groundAt(behind, root.Position.Y)
	-- Up a tower or in a balloon: stay where they are
	if root.Position.Y - goal.Y > 15 then
		return
	end
	local from = positionNow(worker)
	if (goal - from).Magnitude > WARP_DISTANCE then
		stand(worker, goal, root.Position)
		return
	end
	local heading = worker.Points[#worker.Points]
	if (goal - from).Magnitude < 3 then
		if worker.Mode ~= "idle" then
			stand(worker, from, root.Position)
		end
	elseif worker.Mode ~= "walk" or (heading - goal).Magnitude > 4 then
		goTo(worker, goal, FOLLOW_SPEED)
	end
end

local function step(worker: Worker)
	if worker.AvoidUntil > 0 and now() > worker.AvoidUntil then
		worker.AvoidUntil = 0
		table.clear(worker.Avoid)
		table.clear(worker.Fails)
	end
	if resting[worker.Owner] then
		follow(worker)
	elseif worker.Mode == "work" then
		hit(worker)
	elseif worker.Mode == "walk" and now() < worker.Arrive then
		worker.NextAt = worker.Arrive
	elseif worker.Mode == "walk" and worker.Target then
		startWork(worker)
	else
		if worker.Mode == "walk" then
			stand(worker, worker.Points[#worker.Points])
		end
		dropTarget(worker)
		seek(worker)
	end
end

local function toRecord(worker: Worker): { [string]: any }
	return {
		Key = worker.Key,
		Owner = worker.Owner.UserId,
		Worker = worker.Id,
		Level = worker.Level,
		Mode = worker.Mode,
		Points = worker.Points,
		Face = worker.Face,
		Since = worker.Since,
		Speed = worker.Speed,
	}
end

-- One message for everything that changed this frame
local function flush()
	if not remote or (next(dirty) == nil and #removed == 0) then
		return
	end
	local records: { { [string]: any } } = {}
	for _, key in removed do
		table.insert(records, { Key = key, Gone = true })
	end
	for worker in dirty do
		if not worker.Gone then
			table.insert(records, toRecord(worker))
		end
	end
	table.clear(removed)
	table.clear(dirty)
	remote:FireAllClients(records)
end

local function update(delta: number)
	refill(nearSearches, delta)
	refill(fullSearches, delta)
	refill(paths, delta)

	-- Starts one further on each frame, so the allowances go round fairly
	local count = #workers
	local time = now()
	for index = 1, count do
		local worker = workers[(cursor + index) % count + 1]
		if not worker.Planning and time >= worker.NextAt then
			step(worker)
		end
	end
	cursor += 1
	flush()
end

local function hire(player: Player, workerId: string, level: number)
	local key = nextKey
	nextKey += 1
	local centre = workCentre(player)
	local angle = key * 2.4
	local radius = if centre == SQUARE then 12 else 6
	local spot = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
	local worker: Worker = {
		Key = key,
		Owner = player,
		Id = workerId,
		Level = level,
		Mode = "idle",
		Points = { groundAt(spot, centre.Y + 4) },
		Since = 0,
		Speed = WorkerData.WalkSpeed,
		Arrive = 0,
		Face = nil,
		Target = nil,
		TargetId = nil,
		NextAt = now() + 1 + math.random(),
		Planning = false,
		Plan = 0,
		WaitingSince = nil,
		Tries = 0,
		Fails = {},
		Avoid = {},
		AvoidUntil = 0,
		PathFails = 0,
		Gone = false,
	}
	table.insert(workers, worker)
	dirty[worker] = true
end

local function dismiss(index: number)
	local worker = table.remove(workers, index) :: Worker
	worker.Gone = true
	dirty[worker] = nil
	table.insert(removed, worker.Key)
end

-- Brings a player's helpers into line with what they have hired and whether they are resting
local function sync(player: Player)
	local data: Types.PlayerData? = EconomyManager.GetPlayerData(player)
	if not data or not player:IsDescendantOf(Players) then
		return
	end
	local rest = data.CrewResting == true
	local changed = (resting[player] == true) ~= rest
	resting[player] = rest

	local hired: { [string]: boolean } = {}
	for index = #workers, 1, -1 do
		local worker = workers[index]
		if worker.Owner ~= player then
			continue
		end
		local level = WorkerData.GetLevel(data.Crew, worker.Id)
		if level == 0 then
			dismiss(index)
			continue
		end
		hired[worker.Id] = true
		if level ~= worker.Level then
			worker.Level = level
			dirty[worker] = true
		end
		if changed then
			stand(worker, positionNow(worker))
			dropTarget(worker)
			worker.WaitingSince = nil
			worker.NextAt = now()
		end
	end
	for _, id in WorkerData.Order do
		local level = WorkerData.GetLevel(data.Crew, id)
		if level > 0 and not hired[id] then
			hire(player, id, level)
		end
	end
end

local function onAttackResolved(player: Player, summary: Types.AttackSummary)
	if not summary.FromWorker then
		return
	end
	local worker = paying[summary.Position]
	paying[summary.Position] = nil
	if remote and worker and worker.Owner == player and player:IsDescendantOf(Players) then
		remote:FireClient(player, { { Key = worker.Key, Paid = summary.Dollars } })
	end
end

local function onSetResting(player: Player, value: unknown)
	if type(value) ~= "boolean" then
		return
	end
	local time = os.clock()
	if time - (lastRest[player] or 0) < REST_REQUEST_SECONDS then
		return
	end
	lastRest[player] = time
	EconomyManager.SetCrewResting(player, value)
end

-- A newcomer is told about every helper already out. The engine holds the message until the client listens.
local function welcome(player: Player)
	if remote and #workers > 0 then
		local records: { { [string]: any } } = {}
		for _, worker in workers do
			table.insert(records, toRecord(worker))
		end
		remote:FireClient(player, records)
	end
end

local function onPlayerRemoving(player: Player)
	for index = #workers, 1, -1 do
		if workers[index].Owner == player then
			dismiss(index)
		end
	end
	resting[player] = nil
	lastRest[player] = nil
end

function WorkerService.Init()
	remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.CrewChanged) :: RemoteEvent?
	local restRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.SetCrewResting) :: RemoteEvent?
	if not remote or not restRemote then
		warn("[WorkerService] crew remotes are missing")
		return
	end
	restRemote.OnServerEvent:Connect(onSetResting)
	DestructionEngine.AttackResolved:Connect(onAttackResolved)
	EconomyManager.ProfileLoaded:Connect(sync)
	EconomyManager.CrewUpdated:Connect(sync)
	Players.PlayerAdded:Connect(welcome)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		welcome(player)
		sync(player)
	end
	RunService.Heartbeat:Connect(update)
end

return WorkerService
