--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local WeaponData = require(Shared:WaitForChild("WeaponData"))
local RailData = require(Shared:WaitForChild("RailData"))
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local CollisionManager = require(script.Parent.CollisionManager)
local EconomyManager = require(script.Parent.EconomyManager)

local Destruction = Constants.Destruction

local DEFAULT_ZONE = "Village"
local DEBRIS_FOLDER_NAME = "DestructionDebris"
-- Broken parts are stored this far below their home. Kept above FallenPartsDestroyHeight.
local HIDDEN_OFFSET = Vector3.new(0, -400, 0)
-- Collapsing parts past this many per attack vanish instead of simulating physics
local MAX_FALLING_PER_ATTACK = 250
-- Server-wide limit on falling bricks. The oldest are hidden early.
local MAX_FALLING_BRICKS = 400
-- How far past the aimed point a shot is traced, so a point on a surface still hits it
local SHOT_OVERSHOOT = 1
local GRID_CELL_SIZE = 8
local FX_CLUSTER_RADIUS = 8
local ALIGNED_ZERO = 0.02
local ALIGNED_ONE = 0.999
local OCCUPIED_MARGIN = Vector3.new(1, 3, 1)
-- Whoever is driving from one of these seats can't swing or shoot. Passengers can.
local DRIVING_SEATS =
	{ "SiegeSeat", RailData.SeatAttribute, BalloonData.HelmAttribute, VehicleData.Gun.BoatHelmAttribute }
-- Smaller structures, like lamp posts, don't count towards "level buildings" contracts
local MIN_LEVELLED_PARTS = 30

local DestructionEngine = {}

type PartRecord = {
	Part: BasePart,
	MaxHealth: number,
	CurrentHealth: number,
	DollarReward: number,
	OriginalCFrame: CFrame,
	OriginalSize: Vector3,
	OriginalColor: Color3,
	OriginalMaterial: Enum.Material,
	OriginalTransparency: number,
	OriginalCanCollide: boolean,
	OriginalCanQuery: boolean,
	OriginalCanTouch: boolean,
	OriginalName: string,
	ClassName: string,
	Attributes: { [string]: any },
	Parent: Instance?,
	Structure: StructureRecord?,
	IsBrick: boolean,
	-- Bumped on every break and restore, so a pending hide or fade can tell it is stale
	Generation: number,
	Tween: Tween?,
	Neighbors: { PartRecord },
	Supported: boolean,
}

type Box = { CFrame: CFrame, Size: Vector3 }

type StructureRecord = {
	Id: string,
	Name: string,
	ZoneId: string,
	Records: { PartRecord },
	Supports: { Box },
	DestroyedParts: number,
	BaseHeight: number,
	BaseHeightFixed: boolean,
	GroundNoted: boolean,
	AdjacencyDirty: boolean,
	Levelled: boolean,
	IsRestoring: boolean,
	MinBound: Vector3,
	MaxBound: Vector3,
}

type Scheduled = { Record: PartRecord, Generation: number }

type Attack = {
	HitPosition: Vector3,
	DestroyedCount: number,
	DirectDollars: number,
	CollapseDollars: number,
	DestroyedByZone: { [string]: number },
	FxEvents: { Types.DestructionFxEvent },
	FragmentsLeft: number,
	FallingLeft: number,
	HasFallers: boolean,
	Debris: { Scheduled },
	SpawnedFragments: boolean,
}

-- What deals the damage: a weapon or a siege engine
export type DamageSource = {
	Id: string,
	Damage: number,
	Radius: number,
	AlwaysFx: boolean, -- send PlayDestructionFX even if nothing broke
}

type Fragment = { Part: BasePart, ExpiresAt: number }
type Faller = { Record: PartRecord, Generation: number, ExpiresAt: number }

-- Things outside the part registry that can be damaged, told about every hit
export type DamageTarget = (player: Player, source: DamageSource, hitPosition: Vector3) -> ()
local damageTargets: { DamageTarget } = {}

local registeredParts: { [BasePart]: PartRecord } = {}
local registeredStructures: { [string]: StructureRecord } = {}
local playerCooldowns: { [Player]: number } = {}

-- FIFO ring of live fragments: entries fragmentHead..fragmentTail
local fragments: { [number]: Fragment } = {}
local fragmentHead = 1
local fragmentTail = 0

-- FIFO ring of falling bricks: entries fallerHead..fallerTail
local fallers: { [number]: Faller } = {}
local fallerHead = 1
local fallerTail = 0

local roots: { Instance } = {}
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
overlapParams.MaxParts = Destruction.MaxBricksPerAttack

local rewardModifier: ((player: Player, summary: Types.AttackSummary) -> number)? = nil
local attackResolved = Instance.new("BindableEvent")
DestructionEngine.AttackResolved = attackResolved.Event

local debrisFolder: Folder? = nil

local function getDebrisFolder(): Folder
	local folder = debrisFolder
	if folder and folder.Parent then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = DEBRIS_FOLDER_NAME
	newFolder.Parent = workspace
	debrisFolder = newFolder
	return newFolder
end

function DestructionEngine.Init()
	local attackRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.RequestAttack) :: RemoteEvent?
	if attackRemote then
		attackRemote.OnServerEvent:Connect(function(player: Player, impactCFrame: any)
			DestructionEngine.ProcessAttack(player, impactCFrame)
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		playerCooldowns[player] = nil
	end)

	print("[DestructionEngine] Destruction Engine initialized.")
end

-- respawnTime is accepted for older callers. Every structure regenerates after StructureRestoreDelay.
function DestructionEngine.RegisterStructure(
	structureId: string,
	name: string,
	_respawnTime: number?,
	baseHeight: number?,
	zoneId: string?
): string
	registeredStructures[structureId] = {
		Id = structureId,
		Name = name,
		ZoneId = zoneId or DEFAULT_ZONE,
		Records = {},
		Supports = {},
		DestroyedParts = 0,
		BaseHeight = baseHeight or 0,
		BaseHeightFixed = baseHeight ~= nil,
		GroundNoted = false,
		AdjacencyDirty = true,
		Levelled = false,
		IsRestoring = false,
		MinBound = Vector3.new(math.huge, math.huge, math.huge),
		MaxBound = Vector3.new(-math.huge, -math.huge, -math.huge),
	}
	return structureId
end

function DestructionEngine.SetStructureBaseHeight(structureId: string, baseHeight: number)
	local struct = registeredStructures[structureId]
	if struct then
		struct.BaseHeight = baseHeight
		struct.BaseHeightFixed = true
		struct.AdjacencyDirty = true
	end
end

-- A grounded wall was built at this height. The lowest one wins, unless a base height was given explicitly.
function DestructionEngine.NoteGroundLevel(structureId: string, height: number)
	local struct = registeredStructures[structureId]
	if struct and not struct.BaseHeightFixed then
		struct.BaseHeight = if struct.GroundNoted then math.min(struct.BaseHeight, height) else height
		struct.GroundNoted = true
		struct.AdjacencyDirty = true
	end
end

-- A part that is never destroyed and holds up the structural parts touching it (S_ parts)
function DestructionEngine.AddSupport(structureId: string, part: BasePart)
	local struct = registeredStructures[structureId]
	if struct then
		table.insert(struct.Supports, { CFrame = part.CFrame, Size = part.Size })
		struct.AdjacencyDirty = true
	end
end

function DestructionEngine.AddRoot(instance: Instance)
	if table.find(roots, instance) then
		return
	end
	table.insert(roots, instance)
	overlapParams.FilterDescendantsInstances = roots
end

function DestructionEngine.SetRewardModifier(fn: (player: Player, summary: Types.AttackSummary) -> number)
	rewardModifier = fn
end

local function worldHalfExtent(cframe: CFrame, size: Vector3): Vector3
	local right, up, look = cframe.RightVector, cframe.UpVector, cframe.LookVector
	local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
	return Vector3.new(
		math.abs(right.X) * x + math.abs(up.X) * y + math.abs(look.X) * z,
		math.abs(right.Y) * x + math.abs(up.Y) * y + math.abs(look.Y) * z,
		math.abs(right.Z) * x + math.abs(up.Z) * y + math.abs(look.Z) * z
	)
end

function DestructionEngine.RegisterDestructiblePart(
	part: BasePart,
	health: number?,
	dollarReward: number?,
	structureId: string?
)
	if registeredParts[part] then
		return
	end

	local isBrick = part.Name == "Brick"
		or part:GetAttribute("GridColumn") ~= nil
		or part:GetAttribute("Structural") == true
	local hp = health or (if isBrick then Destruction.BrickHealth else Constants.Settings.DefaultPartHealth)
	local struct: StructureRecord? = if structureId then registeredStructures[structureId] else nil

	local record: PartRecord = {
		Part = part,
		MaxHealth = hp,
		CurrentHealth = hp,
		DollarReward = dollarReward or math.max(5, math.floor(hp / 2)),
		OriginalCFrame = part.CFrame,
		OriginalSize = part.Size,
		OriginalColor = part.Color,
		OriginalMaterial = part.Material,
		OriginalTransparency = part.Transparency,
		OriginalCanCollide = part.CanCollide,
		OriginalCanQuery = part.CanQuery,
		OriginalCanTouch = part.CanTouch,
		OriginalName = part.Name,
		ClassName = part.ClassName,
		Attributes = part:GetAttributes(),
		Parent = part.Parent,
		Structure = struct,
		IsBrick = isBrick,
		Generation = 0,
		Tween = nil,
		Neighbors = {},
		Supported = false,
	}

	registeredParts[part] = record
	part.Anchored = true
	CollectionService:AddTag(part, Constants.Tags.Destructible)
	CollisionManager.SetPartCollisionGroup(part, Constants.CollisionGroups.Destructibles)

	if struct then
		table.insert(struct.Records, record)
		local half = worldHalfExtent(part.CFrame, part.Size)
		struct.MinBound = struct.MinBound:Min(part.Position - half)
		struct.MaxBound = struct.MaxBound:Max(part.Position + half)
		if isBrick then
			struct.AdjacencyDirty = true
		end
	end
end

-- Do two boxes hold each other up? Boxes at right angles need face contact or overlap.
-- Boxes at any other angle need to intersect once grown, by the separating axis test.
local function boxesLinked(cframeA: CFrame, sizeA: Vector3, cframeB: CFrame, sizeB: Vector3): boolean
	local tx, ty, tz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cframeA:ToObjectSpace(cframeB):GetComponents()
	local t = { tx, ty, tz }
	local rot = { { r00, r01, r02 }, { r10, r11, r12 }, { r20, r21, r22 } }
	local a = { sizeA.X / 2, sizeA.Y / 2, sizeA.Z / 2 }
	local b = { sizeB.X / 2, sizeB.Y / 2, sizeB.Z / 2 }

	local absRot: { { number } } = { {}, {}, {} }
	local aligned = true
	for i = 1, 3 do
		for j = 1, 3 do
			local value = math.abs(rot[i][j])
			absRot[i][j] = value
			if value > ALIGNED_ZERO and value < ALIGNED_ONE then
				aligned = false
			end
		end
	end

	if aligned then
		local overlapping = 0
		for i = 1, 3 do
			local extent = absRot[i][1] * b[1] + absRot[i][2] * b[2] + absRot[i][3] * b[3]
			local overlap = math.min(a[i], t[i] + extent) - math.max(-a[i], t[i] - extent)
			if overlap <= -Destruction.ContactTolerance then
				return false
			end
			-- Thin parts such as glass panes need less overlap than OverlapMin
			if overlap > math.min(Destruction.OverlapMin, a[i], extent) then
				overlapping += 1
			end
		end
		return overlapping >= 2
	end

	local grow = Destruction.LooseContactTolerance / 2
	for i = 1, 3 do
		a[i] += grow
		b[i] += grow
	end

	-- A's face axes
	for i = 1, 3 do
		local rb = b[1] * absRot[i][1] + b[2] * absRot[i][2] + b[3] * absRot[i][3]
		if math.abs(t[i]) > a[i] + rb then
			return false
		end
	end
	-- B's face axes
	for j = 1, 3 do
		local ra = a[1] * absRot[1][j] + a[2] * absRot[2][j] + a[3] * absRot[3][j]
		local distance = math.abs(t[1] * rot[1][j] + t[2] * rot[2][j] + t[3] * rot[3][j])
		if distance > ra + b[j] then
			return false
		end
	end
	-- The nine edge cross products
	for i = 1, 3 do
		local i1, i2 = i % 3 + 1, (i + 1) % 3 + 1
		for j = 1, 3 do
			-- Parallel edges give a zero-length axis, which the face axes already cover
			if absRot[i][j] > 1 - 1e-6 then
				continue
			end
			local j1, j2 = j % 3 + 1, (j + 1) % 3 + 1
			local ra = a[i1] * absRot[i2][j] + a[i2] * absRot[i1][j]
			local rb = b[j1] * absRot[i][j2] + b[j2] * absRot[i][j1]
			local distance = math.abs(t[i2] * rot[i1][j] - t[i1] * rot[i2][j])
			if distance > ra + rb + 1e-6 then
				return false
			end
		end
	end
	return true
end

-- Links are worked out from where parts were built, so damage and replaced parts never change them
local function buildAdjacency(struct: StructureRecord)
	local bricks: { PartRecord } = {}
	local solids: { Box } = table.clone(struct.Supports)

	for _, record in struct.Records do
		record.Neighbors = {}
		record.Supported = false
		if record.IsBrick then
			table.insert(bricks, record)
		elseif string.sub(record.OriginalName, 1, 2) == "S_" then
			table.insert(solids, { CFrame = record.OriginalCFrame, Size = record.OriginalSize })
		end
	end

	local grid: { [Vector3]: { number } } = {}
	local lows: { Vector3 } = {}
	local highs: { Vector3 } = {}
	local seen: { [number]: number } = {}
	local reach = Destruction.LooseContactTolerance + Destruction.SpatialPad
	local pad = Vector3.new(reach, reach, reach)

	for index, record in bricks do
		local position = record.OriginalCFrame.Position
		local half = worldHalfExtent(record.OriginalCFrame, record.OriginalSize)
		local low = position - half - pad
		local high = position + half + pad
		lows[index] = low
		highs[index] = high

		local first = (low / GRID_CELL_SIZE):Floor()
		local last = (high / GRID_CELL_SIZE):Floor()
		for x = first.X, last.X do
			for y = first.Y, last.Y do
				for z = first.Z, last.Z do
					local key = Vector3.new(x, y, z)
					local cell = grid[key]
					if not cell then
						cell = {}
						grid[key] = cell
					end
					-- The cell only holds earlier parts, so each pair is tested once
					for _, other in cell do
						if seen[other] == index then
							continue
						end
						seen[other] = index

						local otherLow, otherHigh = lows[other], highs[other]
						if
							low.X > otherHigh.X
							or high.X < otherLow.X
							or low.Y > otherHigh.Y
							or high.Y < otherLow.Y
							or low.Z > otherHigh.Z
							or high.Z < otherLow.Z
						then
							continue
						end

						local neighbor = bricks[other]
						if
							boxesLinked(
								record.OriginalCFrame,
								record.OriginalSize,
								neighbor.OriginalCFrame,
								neighbor.OriginalSize
							)
						then
							table.insert(record.Neighbors, neighbor)
							table.insert(neighbor.Neighbors, record)
						end
					end
					table.insert(cell, index)
				end
			end
		end

		if
			record.Attributes.Grounded == true
			or position.Y - half.Y <= struct.BaseHeight + Destruction.GroundTolerance
		then
			record.Supported = true
		else
			for _, solid in solids do
				if boxesLinked(record.OriginalCFrame, record.OriginalSize, solid.CFrame, solid.Size) then
					record.Supported = true
					break
				end
			end
		end
	end

	-- Anything with no path to the ground in the intact building would drop as soon as something else
	-- broke. Treat the lowest parts of each such group as supported instead.
	local visited: { [PartRecord]: boolean } = {}
	local function flood(queue: { PartRecord })
		local head = 1
		while head <= #queue do
			for _, neighbor in queue[head].Neighbors do
				if not visited[neighbor] then
					visited[neighbor] = true
					table.insert(queue, neighbor)
				end
			end
			head += 1
		end
	end

	local supported: { PartRecord } = {}
	for _, record in bricks do
		if record.Supported then
			visited[record] = true
			table.insert(supported, record)
		end
	end
	flood(supported)

	local pinned = 0
	local function bottomOf(record: PartRecord): number
		return record.OriginalCFrame.Position.Y - worldHalfExtent(record.OriginalCFrame, record.OriginalSize).Y
	end
	for _, record in bricks do
		if visited[record] then
			continue
		end
		visited[record] = true
		local group = { record }
		flood(group)

		local lowest = math.huge
		for _, member in group do
			lowest = math.min(lowest, bottomOf(member))
		end
		for _, member in group do
			if bottomOf(member) <= lowest + Destruction.GroundTolerance then
				member.Supported = true
				pinned += 1
			end
		end
	end
	if pinned > 0 then
		warn(
			string.format(
				"[DestructionEngine] %s: %d part(s) had no path to the ground and are pinned",
				struct.Name,
				pinned
			)
		)
	end

	struct.AdjacencyDirty = false
end

-- Shade color toward black in proportion to damage taken
local function updatePartDamageVisual(record: PartRecord)
	local healthFraction = math.clamp(record.CurrentHealth / record.MaxHealth, 0, 1)
	local threshold = Destruction.DamageShadeThreshold
	local maxDarkness = Destruction.DamageShadeMaxDarkness

	local darkness = if healthFraction <= threshold
		then maxDarkness
		else (1 - healthFraction) / (1 - threshold) * maxDarkness

	record.Part.Color = record.OriginalColor:Lerp(Color3.new(0, 0, 0), darkness)
end

-- Puts a broken part out of sight and out of queries. It is kept, not destroyed, for regeneration.
local function hidePart(record: PartRecord)
	local part = record.Part
	-- Already destroyed: regeneration rebuilds it
	if not part.Parent then
		return
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.AssemblyLinearVelocity = Vector3.zero
	part.AssemblyAngularVelocity = Vector3.zero
	part.CFrame = record.OriginalCFrame + HIDDEN_OFFSET
	local home = record.Parent
	part.Parent = if home and home.Parent then home else getDebrisFolder()
	CollectionService:RemoveTag(part, Constants.Tags.Debris)
end

local function releaseAsDebris(part: BasePart)
	CollisionManager.SetPartCollisionGroup(part, Constants.CollisionGroups.Debris)
	CollectionService:AddTag(part, Constants.Tags.Debris)
	part.Parent = getDebrisFolder()
	part.CanCollide = true
	part.CanTouch = false
	part.Anchored = false
end

local function impulseAway(part: BasePart, hitPosition: Vector3)
	local offset = part.Position - hitPosition
	local direction = Vector3.yAxis
	if offset.Magnitude >= 0.01 then
		direction = (offset.Unit + Vector3.new(0, Destruction.UpwardImpulseFraction, 0)).Unit
	end

	local magnitude = math.random(Constants.Settings.MinImpulseForce, Constants.Settings.MaxImpulseForce)
		* (part:GetMass() ^ 0.75)

	part:ApplyImpulse(direction * magnitude)
	part:ApplyAngularImpulse(Vector3.new(math.random(-15, 15), math.random(-15, 15), math.random(-15, 15)))
end

local function dropOldestFragment()
	local fragment = fragments[fragmentHead]
	fragments[fragmentHead] = nil
	fragmentHead += 1
	if fragment then
		fragment.Part:Destroy()
	end
end

local function spawnFragments(record: PartRecord, count: number, hitPosition: Vector3)
	local cols = math.ceil(math.sqrt(count))
	local rows = math.ceil(count / cols)
	local size = record.OriginalSize
	local fragmentSize = Vector3.new(size.X / cols, size.Y / rows, size.Z)
	local folder = getDebrisFolder()
	local expiresAt = os.clock() + Destruction.FragmentLifetime

	for i = 1, count do
		local column = (i - 1) % cols
		local row = math.floor((i - 1) / cols)

		local fragment = Instance.new("Part")
		fragment.Name = "BrickFragment"
		fragment.Size = fragmentSize
		fragment.CFrame = record.OriginalCFrame
			* CFrame.new(-size.X / 2 + (column + 0.5) * fragmentSize.X, -size.Y / 2 + (row + 0.5) * fragmentSize.Y, 0)
		fragment.Color = record.Part.Color
		fragment.Material = record.OriginalMaterial
		fragment.TopSurface = Enum.SurfaceType.Smooth
		fragment.BottomSurface = Enum.SurfaceType.Smooth
		fragment.CanQuery = false
		fragment.CanTouch = false
		CollisionManager.SetPartCollisionGroup(fragment, Constants.CollisionGroups.Debris)
		CollectionService:AddTag(fragment, Constants.Tags.Debris)
		fragment.Parent = folder
		impulseAway(fragment, hitPosition)

		fragmentTail += 1
		fragments[fragmentTail] = { Part = fragment, ExpiresAt = expiresAt }
	end

	while fragmentTail - fragmentHead + 1 > Destruction.MaxFragments do
		dropOldestFragment()
	end
end

local function expireFragments()
	local now = os.clock() + 0.05
	while fragmentHead <= fragmentTail and fragments[fragmentHead].ExpiresAt <= now do
		dropOldestFragment()
	end
end

local function addFxEvent(events: { Types.DestructionFxEvent }, record: PartRecord)
	local position = record.OriginalCFrame.Position
	local nearest: Types.DestructionFxEvent? = nil
	local nearestDistance = math.huge

	for _, event in events do
		local distance = (event.Position - position).Magnitude
		if event.Material == record.OriginalMaterial and distance <= FX_CLUSTER_RADIUS then
			event.Count += 1
			return
		end
		if distance < nearestDistance then
			nearest, nearestDistance = event, distance
		end
	end

	if nearest and #events >= Destruction.MaxFxEventsPerAttack then
		nearest.Count += 1
		return
	end
	table.insert(events, {
		Position = position,
		Color = record.OriginalColor,
		Material = record.OriginalMaterial,
		Count = 1,
	})
end

local function hideOldestFaller()
	local faller = fallers[fallerHead]
	fallers[fallerHead] = nil
	fallerHead += 1
	-- A part that has regenerated since it fell is left alone
	if faller and faller.Record.Generation == faller.Generation then
		hidePart(faller.Record)
	end
end

local function addFaller(record: PartRecord)
	fallerTail += 1
	fallers[fallerTail] = {
		Record = record,
		Generation = record.Generation,
		ExpiresAt = os.clock() + Destruction.FallingBrickLifetime,
	}
	while fallerTail - fallerHead + 1 > MAX_FALLING_BRICKS do
		hideOldestFaller()
	end
end

local function expireFallers()
	local now = os.clock() + 0.1
	while fallerHead <= fallerTail and fallers[fallerHead].ExpiresAt <= now do
		hideOldestFaller()
	end
end

local function countBroken(attack: Attack, record: PartRecord)
	record.CurrentHealth = 0
	record.Generation += 1
	CollectionService:RemoveTag(record.Part, Constants.Tags.Destructible)

	local struct = record.Structure
	if struct then
		struct.DestroyedParts += 1
	end
	local zoneId = if struct then struct.ZoneId else DEFAULT_ZONE
	attack.DestroyedByZone[zoneId] = (attack.DestroyedByZone[zoneId] or 0) + 1
	attack.DestroyedCount += 1
	addFxEvent(attack.FxEvents, record)
end

local function breakHit(attack: Attack, record: PartRecord)
	countBroken(attack, record)
	attack.DirectDollars += record.DollarReward

	local part = record.Part
	if record.IsBrick then
		local count = math.min(Destruction.FragmentsPerBrick, attack.FragmentsLeft)
		if count > 0 then
			attack.FragmentsLeft -= count
			attack.SpawnedFragments = true
			spawnFragments(record, count, attack.HitPosition)
		end
		hidePart(record)
	elseif attack.FragmentsLeft > 0 then
		-- Other parts fly off whole, using one of the attack's fragment slots
		attack.FragmentsLeft -= 1
		releaseAsDebris(part)
		impulseAway(part, attack.HitPosition)
		table.insert(attack.Debris, { Record = record, Generation = record.Generation })
	else
		hidePart(record)
	end
end

local function collapse(attack: Attack, record: PartRecord)
	countBroken(attack, record)
	attack.CollapseDollars += record.DollarReward * Destruction.CollapseRewardFraction

	if attack.FallingLeft > 0 and record.Part.Parent then
		attack.FallingLeft -= 1
		releaseAsDebris(record.Part)
		attack.HasFallers = true
		addFaller(record)
	else
		hidePart(record)
	end
end

-- Drops every standing structural part that has lost its path to a support
local function checkStructuralIntegrity(attack: Attack, struct: StructureRecord)
	if struct.AdjacencyDirty then
		buildAdjacency(struct)
	end

	local visited: { [PartRecord]: boolean } = {}
	local queue: { PartRecord } = {}
	for _, record in struct.Records do
		if record.Supported and record.CurrentHealth > 0 then
			visited[record] = true
			table.insert(queue, record)
		end
	end

	local head = 1
	while head <= #queue do
		for _, neighbor in queue[head].Neighbors do
			if neighbor.CurrentHealth > 0 and not visited[neighbor] then
				visited[neighbor] = true
				table.insert(queue, neighbor)
			end
		end
		head += 1
	end

	for _, record in struct.Records do
		if record.IsBrick and record.CurrentHealth > 0 and not visited[record] then
			collapse(attack, record)
		end
	end
end

-- One timer per attack for everything that attack left flying
local function scheduleCleanup(attack: Attack)
	if attack.HasFallers then
		task.delay(Destruction.FallingBrickLifetime, expireFallers)
	end

	local debris = attack.Debris
	if #debris > 0 then
		local fadeTime = Constants.Settings.DebrisFadeTime
		task.delay(Constants.Settings.DebrisLifetime - fadeTime, function()
			local tweenInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Linear)
			for _, entry in debris do
				local record = entry.Record
				if record.Generation == entry.Generation and record.Part.Parent then
					local tween = TweenService:Create(record.Part, tweenInfo, { Transparency = 1 })
					record.Tween = tween
					tween:Play()
				end
			end

			task.delay(fadeTime, function()
				for _, entry in debris do
					if entry.Record.Generation == entry.Generation then
						entry.Record.Tween = nil
						hidePart(entry.Record)
					end
				end
			end)
		end)
	end

	if attack.SpawnedFragments then
		task.delay(Destruction.FragmentLifetime, expireFragments)
	end
end

-- For a part that was destroyed some other way, such as falling out of the world
local function rebuildPart(record: PartRecord): BasePart
	local className = record.ClassName
	if className ~= "WedgePart" and className ~= "CornerWedgePart" then
		className = "Part"
	end
	local part = Instance.new(className) :: BasePart
	part.Name = record.OriginalName
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for name, value in record.Attributes do
		part:SetAttribute(name, value)
	end

	registeredParts[record.Part] = nil
	record.Part = part
	registeredParts[part] = record
	return part
end

local function restoreRecord(record: PartRecord)
	record.Generation += 1
	local tween = record.Tween
	if tween then
		tween:Cancel()
		record.Tween = nil
	end

	local part = record.Part
	if not part.Parent then
		part = rebuildPart(record)
	end

	part.Anchored = true
	part.AssemblyLinearVelocity = Vector3.zero
	part.AssemblyAngularVelocity = Vector3.zero
	part.Size = record.OriginalSize
	part.CFrame = record.OriginalCFrame
	part.Color = record.OriginalColor
	part.Material = record.OriginalMaterial
	part.Transparency = record.OriginalTransparency
	part.CanCollide = record.OriginalCanCollide
	part.CanQuery = record.OriginalCanQuery
	part.CanTouch = record.OriginalCanTouch
	CollisionManager.SetPartCollisionGroup(part, Constants.CollisionGroups.Destructibles)
	CollectionService:RemoveTag(part, Constants.Tags.Debris)
	CollectionService:AddTag(part, Constants.Tags.Destructible)
	local home = record.Parent
	part.Parent = if home and home.Parent then home else workspace
	record.CurrentHealth = record.MaxHealth
end

local function isOccupied(struct: StructureRecord): boolean
	local low = struct.MinBound - OCCUPIED_MARGIN
	local high = struct.MaxBound + OCCUPIED_MARGIN
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if not character then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			continue
		end
		local position = root.Position
		if
			position.X < low.X
			or position.X > high.X
			or position.Y < low.Y
			or position.Y > high.Y
			or position.Z < low.Z
			or position.Z > high.Z
		then
			continue
		end
		-- Near the structure. Its box can be huge and mostly empty, so test the missing parts that are coming back.
		for _, record in struct.Records do
			if not record.OriginalCanCollide or (record.CurrentHealth > 0 and record.Part.Parent) then
				continue
			end
			local reach = worldHalfExtent(record.OriginalCFrame, record.OriginalSize) + OCCUPIED_MARGIN
			local offset = position - record.OriginalCFrame.Position
			if math.abs(offset.X) <= reach.X and math.abs(offset.Y) <= reach.Y and math.abs(offset.Z) <= reach.Z then
				return true
			end
		end
	end
	return false
end

-- Runs on its own thread. The structure cannot be attacked while it is being restored.
local function regenerateStructure(struct: StructureRecord)
	while isOccupied(struct) do
		task.wait(Destruction.RegenBlockedRetryDelay)
	end

	struct.IsRestoring = true
	local restored = 0
	for _, record in struct.Records do
		if record.CurrentHealth < record.MaxHealth or not record.Part.Parent then
			restoreRecord(record)
			restored += 1
			if restored % Destruction.RegenBatchSize == 0 then
				task.wait()
			end
		end
	end

	struct.DestroyedParts = 0
	struct.Levelled = false
	struct.IsRestoring = false
	print(string.format("[DestructionEngine] %s regenerated", struct.Name))
end

-- True the first time in this life that the structure passes the threshold
local function checkRegenThreshold(struct: StructureRecord): boolean
	local total = #struct.Records
	if struct.Levelled or total == 0 or struct.DestroyedParts / total < Destruction.RegenThreshold then
		return false
	end
	struct.Levelled = true
	print(
		string.format(
			"[DestructionEngine] %s reached %d%% destroyed, regenerating in %d s",
			struct.Name,
			math.floor(struct.DestroyedParts / total * 100 + 0.5),
			Destruction.StructureRestoreDelay
		)
	)
	task.delay(Destruction.StructureRestoreDelay, regenerateStructure, struct)
	return true
end

-- One payment, one FX batch and one event for everything the attack broke
local function resolveAttack(
	player: Player,
	source: DamageSource,
	attack: Attack,
	levelled: { string },
	damageDealt: number
)
	local hitPosition = attack.HitPosition
	local summary: Types.AttackSummary? = nil

	if attack.DestroyedCount > 0 then
		local baseDollars = math.floor(attack.DirectDollars + attack.CollapseDollars)
		local result: Types.AttackSummary = {
			WeaponId = source.Id,
			Position = hitPosition,
			DestroyedCount = attack.DestroyedCount,
			BaseDollars = baseDollars,
			Dollars = baseDollars,
			DestroyedByZone = attack.DestroyedByZone,
			LevelledStructures = levelled,
		}

		local modifier = rewardModifier
		if modifier then
			local ok, value = pcall(modifier, player, result)
			if ok and type(value) == "number" and value >= 0 and value < math.huge then
				result.Dollars = math.floor(value)
			else
				warn(string.format("[DestructionEngine] reward modifier failed: %s", tostring(value)))
			end
		end

		EconomyManager.RecordDestruction(player, result.DestroyedCount, result.Dollars)
		summary = result
	end

	local fxRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.PlayDestructionFX) :: RemoteEvent?
	if fxRemote and (#attack.FxEvents > 0 or source.AlwaysFx) then
		fxRemote:FireAllClients(attack.FxEvents, hitPosition, source.Id, player.UserId)
	end

	local damageRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.DamageDealt) :: RemoteEvent?
	if damageRemote then
		if summary then
			damageRemote:FireClient(player, hitPosition, summary.Dollars, true)
		elseif damageDealt > 0 then
			damageRemote:FireClient(player, hitPosition, damageDealt, false)
		end
	end

	if summary then
		attackResolved:Fire(player, summary)
	end
end

-- The client's tool has to be in hand and match the weapon the server thinks is equipped
local function isHoldingWeapon(character: Model, weaponId: string): boolean
	for _, child in character:GetChildren() do
		if
			child:IsA("Tool")
			and child:GetAttribute("IsDestructionWeapon") == true
			and child:GetAttribute("WeaponId") == weaponId
		then
			return true
		end
	end
	return false
end

-- Where a shot from origin towards target really lands: the first solid thing in the way
local function traceShot(origin: Vector3, target: Vector3): Vector3
	local offset = target - origin
	if offset.Magnitude < 0.01 then
		return target
	end

	local excluded: { Instance } = { getDebrisFolder() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	-- Skips broken (hidden) parts and anything else that can be walked through
	params.RespectCanCollide = true

	local result = workspace:Raycast(origin, offset + offset.Unit * SHOT_OVERSHOOT, params)
	return if result then result.Position else target
end

function DestructionEngine.ProcessAttack(player: Player, impactCFrame: CFrame)
	if typeof(impactCFrame) ~= "CFrame" then
		return
	end

	local char = player.Character
	if not char then
		return
	end

	local rootPart = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid or not (humanoid.Health > 0) then
		return
	end
	-- A siege engine or vehicle gun fires instead, and balloon pilots have their hands full
	local seatPart = humanoid.SeatPart
	if seatPart then
		for _, attribute in DRIVING_SEATS do
			if seatPart:GetAttribute(attribute) == true then
				return
			end
		end
	end

	local playerData = EconomyManager.GetPlayerData(player)
	local weaponId = if playerData then playerData.EquippedWeapon else "sledgehammer"
	local weapon = WeaponData[weaponId] or WeaponData["sledgehammer"]

	if not isHoldingWeapon(char, weapon.Id) then
		return
	end

	-- Rate limit
	local now = os.clock()
	local lastAttack = playerCooldowns[player] or 0
	if (now - lastAttack) < (weapon.Cooldown * 0.85) then
		return
	end

	local hitPosition = impactCFrame.Position
	local distance = (hitPosition - rootPart.Position).Magnitude

	if weapon.AimMode == "Melee" then
		-- Written so that NaN positions are rejected too
		if not (distance <= Constants.Combat.MeleeReach + Constants.Combat.MeleeServerSlack) then
			return
		end

		local toStrike = hitPosition - rootPart.Position
		local flatToStrike = Vector3.new(toStrike.X, 0, toStrike.Z)
		local look = rootPart.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)

		if flatLook.Magnitude == 0 or flatToStrike.Magnitude == 0 then
			return
		end

		-- Reject strikes behind the character or outside the facing cone
		if not (flatLook.Unit:Dot(flatToStrike.Unit) >= math.cos(math.rad(Constants.Combat.MeleeFacingDegrees))) then
			return
		end
	elseif not (distance <= Constants.Combat.LauncherReach + Constants.Combat.LauncherServerSlack) then
		return
	end

	-- Stamp the cooldown only after the type, reach and facing checks pass
	playerCooldowns[player] = now

	if weapon.AimMode == "Mouse" then
		hitPosition = traceShot(rootPart.Position, hitPosition)
	end

	DestructionEngine.Strike(player, {
		Id = weapon.Id,
		Damage = weapon.Damage,
		Radius = weapon.Radius,
		AlwaysFx = weapon.AimMode == "Mouse",
	}, hitPosition)
end

function DestructionEngine.AddDamageTarget(target: DamageTarget)
	table.insert(damageTargets, target)
end

-- The point on a part, taken as a box, that is closest to a position
local function closestPoint(cframe: CFrame, size: Vector3, position: Vector3): Vector3
	local offset = cframe:PointToObjectSpace(position)
	local half = size / 2
	return cframe:PointToWorldSpace(offset:Max(-half):Min(half))
end

-- Damages everything around a point and pays the player. Callers have already checked that the hit is allowed.
function DestructionEngine.Strike(player: Player, source: DamageSource, hitPosition: Vector3)
	local hitParts: { BasePart } = {}
	if #roots > 0 then
		hitParts = workspace:GetPartBoundsInRadius(hitPosition, source.Radius, overlapParams)
	end
	if #hitParts >= Destruction.MaxBricksPerAttack then
		warn("[DestructionEngine] attack hit the brick limit")
	end

	local attack: Attack = {
		HitPosition = hitPosition,
		DestroyedCount = 0,
		DirectDollars = 0,
		CollapseDollars = 0,
		DestroyedByZone = {},
		FxEvents = {},
		FragmentsLeft = Destruction.MaxFragmentsPerAttack,
		FallingLeft = MAX_FALLING_PER_ATTACK,
		HasFallers = false,
		Debris = {},
		SpawnedFragments = false,
	}
	local radius = math.max(0.1, source.Radius)
	local damageDealt = 0
	-- The closest part that took damage and survived, shown if nothing breaks
	local struck: Types.DestructionFxEvent? = nil
	local struckDistance = math.huge
	local hitStructures: { [StructureRecord]: boolean } = {}
	local dirtyStructures: { [StructureRecord]: boolean } = {}

	for _, part in hitParts do
		local record = registeredParts[part]
		if not record or record.CurrentHealth <= 0 then
			continue
		end
		local struct = record.Structure
		if struct and struct.IsRestoring then
			continue
		end

		local fraction = math.clamp((part.Position - hitPosition).Magnitude / radius, 0, 1)
		local falloff = 1 - (1 - Destruction.FalloffMin) * fraction
		local damage = math.max(1, math.floor(source.Damage * falloff + 0.5))

		damageDealt += math.min(damage, record.CurrentHealth)
		record.CurrentHealth -= damage

		if record.CurrentHealth <= 0 then
			if struct then
				hitStructures[struct] = true
				if record.IsBrick then
					dirtyStructures[struct] = true
				end
			end
			breakHit(attack, record)
		else
			updatePartDamageVisual(record)
			local point = closestPoint(part.CFrame, part.Size, hitPosition)
			local away = (point - hitPosition).Magnitude
			if away < struckDistance then
				struckDistance = away
				struck = {
					Position = point,
					Color = record.OriginalColor,
					Material = record.OriginalMaterial,
					Count = 0,
				}
			end
		end
	end

	for struct in dirtyStructures do
		checkStructuralIntegrity(attack, struct)
	end

	local levelled: { string } = {}
	for struct in hitStructures do
		if checkRegenThreshold(struct) and #struct.Records >= MIN_LEVELLED_PARTS then
			table.insert(levelled, struct.Name)
		end
	end

	-- A hit that only damaged still has to be heard and seen
	if struck and attack.DestroyedCount == 0 then
		table.insert(attack.FxEvents, struck)
	end

	scheduleCleanup(attack)
	resolveAttack(player, source, attack, levelled, damageDealt)

	for _, target in damageTargets do
		-- On its own thread, so an error in one can't undo or block an attack
		task.spawn(target, player, source, hitPosition)
	end
end

return DestructionEngine
