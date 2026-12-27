--!strict
-- What every client sees of siege engines: throwing arms, the ram's swing and projectiles in flight.
-- Arms are animated by writing part CFrames relative to the engine's pivot each frame, so a moving engine
-- carries its arm with it and the server's own updates can never build up drift.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local SiegeState = require(script.Parent.SiegeState)
local SoundController = require(script.Parent.SoundController)
local Strikes = require(script.Parent.Strikes)
local VFXController = require(script.Parent.VFXController)

local MAX_PROJECTILES = 24
local MAX_FLIGHT_SECONDS = 15
local RELEASE_SOUNDS: { [string]: string } = {
	ballista = "SiegeReleaseBallista",
	catapult = "SiegeReleaseCatapult",
	trebuchet = "SiegeReleaseTrebuchet",
}

local SiegeEffects = {}

-- Returns true when finished. Cancel puts things back and removes what the job made.
type Job = { Step: (now: number) -> boolean, Cancel: () -> () }

local jobs: { [any]: Job } = {}
local stepper: RBXScriptConnection? = nil
local folder: Folder? = nil
local projectiles = 0

local function stopStepperIfIdle()
	if stepper and next(jobs) == nil then
		stepper:Disconnect()
		stepper = nil
	end
end

local function step()
	local now = os.clock()
	for key, job in jobs do
		if job.Step(now) then
			job.Cancel()
			if jobs[key] == job then
				jobs[key] = nil
			end
		end
	end
	stopStepperIfIdle()
end

local function addJob(key: any, job: Job)
	local previous = jobs[key]
	if previous then
		previous.Cancel()
	end
	jobs[key] = job
	if not stepper then
		stepper = RunService.RenderStepped:Connect(step)
	end
end

-- True while the model's arm is away from its resting place
function SiegeEffects.IsAnimating(model: Model): boolean
	return jobs[model] ~= nil
end

local function ease(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

-- Rotation of a throwing arm that carries its far tip from where it rests to past the top
local function throwAngle(parts: { [BasePart]: CFrame }, hinge: Vector3, targetDegrees: number): number
	local furthest = 0
	local rest = 0
	for part, relative in parts do
		-- Both ends of the part's longest side, so a single long beam is measured by its tip
		local size = part.Size
		local axis = if size.X >= size.Y and size.X >= size.Z
			then relative.RightVector * size.X / 2
			elseif size.Y >= size.Z then relative.UpVector * size.Y / 2
			else relative.LookVector * size.Z / 2
		for _, tip in { relative.Position + axis, relative.Position - axis } do
			local offset = tip - hinge
			local length = Vector2.new(offset.Z, offset.Y).Magnitude
			if length > furthest then
				furthest = length
				rest = math.deg(math.atan2(offset.Y, offset.Z))
			end
		end
	end
	return math.rad(math.clamp(targetDegrees - rest, 40, 170))
end

function SiegeEffects.AnimateArm(model: Model, engineId: string)
	local info = SiegeData.Engines[engineId]
	local arm = model:FindFirstChild("Arm")
	if not info or not arm or not arm:IsA("Model") or not model.Parent then
		return
	end
	-- Put a running swing back first, so the resting offsets are read from resting parts
	local running = jobs[model]
	if running then
		running.Cancel()
		jobs[model] = nil
	end

	local pivot = model:GetPivot()
	local hinge = pivot:PointToObjectSpace(arm:GetPivot().Position)
	local parts: { [BasePart]: CFrame } = {}
	local count = 0
	local total = Vector3.zero
	for _, descendant in arm:GetDescendants() do
		if descendant:IsA("BasePart") then
			local relative = pivot:ToObjectSpace(descendant.CFrame)
			parts[descendant] = relative
			total += relative.Position
			count += 1
		end
	end
	if count == 0 then
		return
	end

	local function turned(angle: number): CFrame
		return CFrame.new(hinge) * CFrame.Angles(angle, 0, 0) * CFrame.new(-hinge)
	end

	local duration: number
	local pose: (t: number) -> CFrame
	if engineId == "battering_ram" then
		duration = 0.75
		local hangs = hinge.Y - (total / count).Y > 1.5
		local function swing(amount: number): CFrame
			-- amount: -1 drawn back, 1 struck forward
			if hangs then
				return turned(math.rad(14) * amount)
			end
			return CFrame.new(0, 0, -2.5 * amount)
		end
		pose = function(t: number)
			if t < 0.18 then
				return swing(-0.8 * ease(t / 0.18))
			elseif t < Strikes.RamContact then
				return swing(-0.8 + 2 * ease((t - 0.18) / (Strikes.RamContact - 0.18)))
			end
			return swing(1.2 * (1 - ease((t - Strikes.RamContact) / (duration - Strikes.RamContact))))
		end
	elseif engineId == "ballista" then
		duration = math.min(info.Cooldown * 0.85, 1.2)
		pose = function(t: number)
			local amount = if t < 0.06 then t / 0.06 else 1 - ease((t - 0.06) / (duration - 0.06))
			return CFrame.new(0, 0, -2.5 * amount)
		end
	else
		local heavy = engineId == "trebuchet"
		local release = if heavy then 0.5 else 0.22
		local hold = release + (if heavy then 0.8 else 0.4)
		duration = info.Cooldown * 0.85
		local angle = throwAngle(parts, hinge, if heavy then 115 else 100)
		-- A negative turn about X lifts the rear of the arm up and over towards the front (-Z)
		pose = function(t: number)
			if t < release then
				local alpha = t / release
				return turned(-angle * alpha * alpha)
			elseif t < hold then
				return turned(-angle)
			end
			return turned(-angle * (1 - ease((t - hold) / (duration - hold))))
		end
	end

	local function apply(offset: CFrame)
		local base = model:GetPivot()
		for part, relative in parts do
			if part.Parent then
				part.CFrame = base * offset * relative
			end
		end
	end

	local started = os.clock()
	addJob(model, {
		Step = function(now: number)
			local t = now - started
			if t >= duration or not model.Parent then
				return true
			end
			apply(pose(t))
			return false
		end,
		Cancel = function()
			if model.Parent then
				apply(CFrame.identity)
			end
		end,
	})
end

-- The ram has no projectile: swing, then a thud at the head when the log gets there
function SiegeEffects.RamStrike(model: Model, position: Vector3, userId: number)
	SiegeEffects.AnimateArm(model, "battering_ram")
	local own = userId == Players.LocalPlayer.UserId
	if own then
		Strikes.NoteSwing("battering_ram", position, Strikes.RamContact, true)
	end
	task.delay(Strikes.RamContact, function()
		SoundController.Play("RamThud", position, { Source = tostring(userId), Own = own, Strike = true })
		VFXController.Impact(position, 4, false)
	end)
end

local function projectileFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SiegeProjectiles"
	created.Parent = workspace
	folder = created
	return created
end

local function piece(parent: Instance, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = "Shot"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = size
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

local function addTrail(part: BasePart, halfWidth: number, color: Color3)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, halfWidth, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -halfWidth, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(color)
	trail.Transparency = NumberSequence.new(0.4, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.Lifetime = 0.35
	trail.FaceCamera = true
	trail.Parent = part
end

-- Returns the model and a function that places it along its flight
local function makeProjectile(engineId: string): (Model, (CFrame, number) -> ())
	local model = Instance.new("Model")
	model.Name = "SiegeProjectile"
	local parent = projectileFolder()
	if engineId == "ballista" then
		local shaft = piece(model, Vector3.new(0.4, 0.4, 5), Color3.fromRGB(110, 76, 46), Enum.Material.Wood)
		local head = piece(model, Vector3.new(0.75, 0.75, 1.1), Color3.fromRGB(70, 72, 78), Enum.Material.Metal)
		addTrail(shaft, 0.25, Color3.fromRGB(235, 225, 200))
		model.Parent = parent
		return model,
			function(facing: CFrame, _age: number)
				shaft.CFrame = facing
				head.CFrame = facing * CFrame.new(0, 0, -2.8)
			end
	end
	local heavy = engineId == "trebuchet"
	local diameter = if heavy then 5 else 2.8
	local stone = piece(
		model,
		Vector3.one * diameter,
		if heavy then Color3.fromRGB(120, 116, 108) else Color3.fromRGB(100, 92, 82),
		Enum.Material.Slate
	)
	stone.Shape = Enum.PartType.Ball
	-- The trail hangs off its own part, so the stone can tumble without twisting it
	local tail = piece(model, Vector3.one * 0.2, stone.Color, Enum.Material.SmoothPlastic)
	tail.Transparency = 1
	addTrail(tail, diameter * 0.35, Color3.fromRGB(190, 178, 160))
	model.Parent = parent
	return model,
		function(facing: CFrame, age: number)
			stone.CFrame = CFrame.new(facing.Position) * CFrame.Angles(age * 5, age * 2, 0)
			tail.CFrame = facing
		end
end

-- A boulder is heard by itself. A bolt's knock is layered with the sound of what it struck.
local function land(position: Vector3, radius: number, heavy: boolean, material: Enum.Material, userId: number?)
	if heavy then
		VFXController.Impact(position, radius, true, "SiegeImpactStone", userId)
		return
	end
	VFXController.Impact(position, radius, false, "SiegeImpactBolt", userId)
	Strikes.PlayStrike(material, position, userId, "ballista")
end

local function isFinite(vector: Vector3): boolean
	return vector == vector and vector.Magnitude < math.huge
end

local function launch(shot: Types.SiegeShot)
	local info = SiegeData.Engines[shot.EngineId]
	local flight = shot.FlightTime
	if not info or not (flight > 0 and flight <= MAX_FLIGHT_SECONDS) then
		return
	end
	if not isFinite(shot.Origin) or not isFinite(shot.Velocity) or not isFinite(shot.Impact) then
		return
	end

	local model = shot.Model
	if model and model.Parent then
		SiegeEffects.AnimateArm(model, shot.EngineId)
	end
	local owner = model and model:GetAttribute("OwnerUserId")
	local userId = if typeof(owner) == "number" then owner else nil
	local release = RELEASE_SOUNDS[shot.EngineId]
	if release then
		SoundController.Play(release, shot.Origin, { Source = tostring(userId) })
	end
	if shot.EngineId == "ballista" then
		SoundController.Play("SiegeReleaseBallistaString", shot.Origin, { Source = tostring(userId) })
		SoundController.Play("SiegeReleaseCatapult", shot.Origin, { Source = tostring(userId), Volume = 0.3 })
	end

	local heavy = shot.EngineId ~= "ballista"
	local impactAt = os.clock() + flight
	-- Looked up now, before the server can have broken it
	local target = if heavy then nil else Strikes.FindTarget(shot.Impact, 2)
	local material = if target then target.Material else Enum.Material.Slate
	if projectiles >= MAX_PROJECTILES then
		task.delay(flight, land, shot.Impact, info.Radius, heavy, material, userId)
		return
	end
	projectiles += 1
	local projectile, place = makeProjectile(shot.EngineId)
	local gravity = Vector3.new(0, Constants.Siege.Gravity, 0)
	local started = os.clock()
	local alive = true

	local function fly(now: number)
		local t = math.min(now - started, flight)
		local position = shot.Origin + shot.Velocity * t - gravity * (t * t / 2)
		local velocity = shot.Velocity - gravity * t
		local facing = CFrame.new(position)
		if velocity.Magnitude > 0.1 then
			facing = CFrame.lookAt(position, position + velocity)
		end
		place(facing, t)
	end
	fly(started)
	-- The whoosh travels with the shot
	local carrier = projectile:FindFirstChildOfClass("Part")
	if carrier then
		SoundController.Play("SiegeWhoosh", nil, { Source = tostring(userId), Parent = carrier :: BasePart })
	end

	addJob(projectile, {
		Step = function(now: number)
			if now >= impactAt then
				land(shot.Impact, info.Radius, heavy, material, userId)
				return true
			end
			fly(now)
			return false
		end,
		Cancel = function()
			if alive then
				alive = false
				projectiles -= 1
				projectile:Destroy()
			end
		end,
	})
end

-- Other players' rams have no launch event, so swing the ram nearest to what it broke
local function onDestructionFx(
	_events: { Types.DestructionFxEvent },
	hitPosition: Vector3,
	weaponId: string,
	attackerUserId: number
)
	-- Our own ram swings and thuds as soon as we fire
	if weaponId ~= "battering_ram" or attackerUserId == Players.LocalPlayer.UserId then
		return
	end
	local attacker = Players:GetPlayerByUserId(attackerUserId)
	local character = attacker and attacker.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local model = seat and seat:FindFirstAncestorOfClass("Model")
	while model and model:GetAttribute("SiegeEngineId") == nil do
		model = model:FindFirstAncestorOfClass("Model")
	end
	if model and model:GetAttribute("SiegeEngineId") == "battering_ram" then
		SiegeEffects.RamStrike(model, hitPosition, attackerUserId)
	else
		-- The engine hasn't streamed in, but the blow is still heard
		SoundController.Play("RamThud", hitPosition, { Source = tostring(attackerUserId), Strike = true })
	end
end

function SiegeEffects.Init()
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.SiegeLaunched) :: RemoteEvent
		remote.OnClientEvent:Connect(function(shot: Types.SiegeShot)
			if type(shot) ~= "table" then
				return
			end
			-- Our own reload runs from when the server accepted the shot
			local model = shot.Model
			local info = SiegeData.Engines[shot.EngineId]
			if info and model and model:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId then
				SiegeState.StartReload(info.Cooldown)
			end
			launch(shot)
		end)
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.PlayDestructionFX) :: RemoteEvent
		remote.OnClientEvent:Connect(onDestructionFx)
	end)
end

return SiegeEffects
