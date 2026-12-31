--!strict
-- What every client sees of the weapons' moves: the slam and its crack, the grapple chain, powder barrels and the
-- dragon. The parts that break are shown by VFXController from PlayDestructionFX.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local Dragon = require(script.Parent.Dragon)
local EffectKit = require(script.Parent.EffectKit)
local SoundController = require(script.Parent.SoundController)
local VFXController = require(script.Parent.VFXController)

local GRAVITY = Vector3.new(0, -90, 0) -- WeaponService throws barrels along the same arc
local CRACK_SECONDS = 2.6
local MAX_LINKS = 48
local LINK_LENGTH = 1.5
local MAX_SHAKING = 14
local BARREL_EXPIRES = 63

local STONE = Color3.fromRGB(128, 115, 98)
local DARK = Color3.fromRGB(32, 26, 22)
local EMBER = Color3.fromRGB(255, 140, 40)
local IRON = Color3.fromRGB(70, 70, 78)
local WOOD = Color3.fromRGB(140, 92, 50)

local WeaponEffects = {}

local slabs = EffectKit.Pool(80, function()
	return EffectKit.Part(Vector3.one, DARK, Enum.Material.Slate)
end)
local glows = EffectKit.Pool(80, function()
	return EffectKit.Part(Vector3.one, EMBER, Enum.Material.Neon)
end)
local links = EffectKit.Pool(160, function()
	return EffectKit.Part(Vector3.one, IRON, Enum.Material.Metal)
end)
local waves = EffectKit.Pool(8, function()
	return EffectKit.Part(Vector3.one, STONE, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
end)

local function own(userId: number): boolean
	return userId == Players.LocalPlayer.UserId
end

local function fromUser(userId: number, pitch: number?, volume: number?): SoundController.PlayOptions
	return { Source = tostring(userId), Own = own(userId), Pitch = pitch, Volume = volume }
end

---- War Hammer ----

-- A flat ring racing out from where something heavy landed
local function shockwave(position: Vector3, radius: number)
	local wave = waves.Take()
	local started = workspace:GetServerTimeNow()
	EffectKit.Run(function(now)
		local t = (now - started) / 0.35
		if t >= 1 then
			waves.Give(wave)
			return true
		end
		local width = 3 + radius * 2.4 * (1 - (1 - t) * (1 - t))
		wave.Size = Vector3.new(0.4, width, width)
		wave.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
		wave.Transparency = 0.35 + 0.65 * t
		return false
	end)
end

-- The hammer meeting the ground. The thrower's own is shown as they land, without waiting for the server.
function WeaponEffects.SlamImpact(position: Vector3, radius: number, userId: number)
	local ground = Vector3.new(position.X, EffectKit.Ground(position, 3) + 0.4, position.Z)
	shockwave(ground, radius)
	for index = 1, 6 do
		local angle = index * math.pi / 3
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.6
		VFXController.Puff(ground + offset, STONE, Enum.Material.Slate, 5)
	end
	VFXController.Puff(ground + Vector3.yAxis, EMBER, Enum.Material.Metal, 12)
	SoundController.Play("SlamBoom", ground, fromUser(userId))
	SoundController.Play("Collapse", ground, fromUser(userId, 1.2, 0.8))
	VFXController.ShakeAt(ground, if own(userId) then 1.4 else 1.1, 90, 0.55)
	VFXController.Flash(ground, 0.3, 60)
end

-- One stretch of the crack: three jagged slabs with light coming up through them
local function crackSegment(from: Vector3, to: Vector3, seed: number)
	local random = Random.new(seed)
	local offset = to - from
	local side = offset:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local darks: { Part } = {}
	local lights: { Part } = {}
	local previous = from
	for index = 1, 3 do
		local point = from + offset * (index / 3)
		if index < 3 then
			point += side * random:NextNumber(-1.3, 1.3)
		end
		local length = (point - previous).Magnitude + 0.3
		local facing = CFrame.lookAt(previous:Lerp(point, 0.5), point)
		local slab = slabs.Take()
		slab.Size = Vector3.new(random:NextNumber(1.1, 1.9), 0.3, length)
		slab.CFrame = facing
		slab.Transparency = 0
		local glow = glows.Take()
		glow.Size = Vector3.new(0.4, 0.34, length)
		glow.CFrame = facing * CFrame.new(0, 0.06, 0)
		glow.Transparency = 0
		table.insert(darks, slab)
		table.insert(lights, glow)
		previous = point
	end
	local started = workspace:GetServerTimeNow()
	EffectKit.Run(function(now)
		local age = now - started
		if age >= CRACK_SECONDS then
			for _, part in darks do
				slabs.Give(part)
			end
			for _, part in lights do
				glows.Give(part)
			end
			return true
		end
		for _, part in darks do
			part.Transparency = math.clamp((age - 1.2) / (CRACK_SECONDS - 1.2), 0, 1)
		end
		-- The light dies first, leaving the scar
		for _, part in lights do
			part.Transparency = math.clamp(age / 1.4, 0, 1)
		end
		return false
	end)
end

local function crack(effect: Types.WeaponEffect)
	local points = effect.Points
	local interval = effect.Interval
	if not points or not interval then
		return
	end
	local previous = effect.Origin
	previous = Vector3.new(previous.X, EffectKit.Ground(previous, 3) + 0.15, previous.Z)
	local index = 1
	EffectKit.Run(function(now)
		while index <= #points and now >= effect.StartAt + index * interval do
			local point = points[index]
			local ground = Vector3.new(point.X, EffectKit.Ground(point, 2) + 0.15, point.Z)
			crackSegment(previous, ground, index + effect.UserId)
			VFXController.Puff(ground + Vector3.yAxis, STONE, Enum.Material.Slate, 3)
			if index % 2 == 1 then
				SoundController.Play("CrackBurst", ground, fromUser(effect.UserId))
			end
			VFXController.ShakeAt(ground, 0.4, 45, 0.25)
			previous = ground
			index += 1
		end
		return index > #points
	end)
end

---- Grapple Chain ----

type Chain = { TornAt: number?, Cancelled: boolean }

local chains: { [number]: Chain } = {}

local function characterTool(userId: number): (Model?, Tool?)
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	return character, tool
end

local function handPosition(userId: number, fallback: Vector3): Vector3
	local character, tool = characterTool(userId)
	local start = tool and tool:FindFirstChild("ChainStart", true)
	if start and start:IsA("Attachment") then
		return start.WorldPosition
	end
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	return if hand and hand:IsA("BasePart") then hand.Position else fallback
end

-- The hook on the thrower's tool is out on the end of the chain
local function hideHeldHook(userId: number, hidden: boolean)
	local _, tool = characterTool(userId)
	if tool then
		for _, part in tool:GetChildren() do
			if part.Name == "Hook" and part:IsA("BasePart") then
				part.LocalTransparencyModifier = if hidden then 1 else 0
			end
		end
	end
end

local function hookHead(): { Part }
	local head = {
		EffectKit.Part(Vector3.new(0.6, 0.6, 1.8), IRON, Enum.Material.Metal),
		EffectKit.Part(Vector3.new(3, 0.35, 0.45), IRON, Enum.Material.Metal),
		EffectKit.Part(Vector3.new(0.45, 3, 0.35), IRON, Enum.Material.Metal),
	}
	for _, part in head do
		part.Parent = EffectKit.Folder()
	end
	return head
end

local function placeHead(head: { Part }, facing: CFrame)
	head[1].CFrame = facing
	head[2].CFrame = facing * CFrame.new(0, 0, -0.8)
	head[3].CFrame = facing * CFrame.new(0, 0, -0.5)
end

-- Links along a sagging curve from the hand to the hook
local function drawChain(used: { BasePart }, from: Vector3, to: Vector3, sag: number)
	local length = (to - from).Magnitude
	local count = math.clamp(math.ceil(length / LINK_LENGTH), 2, MAX_LINKS)
	while #used < count do
		table.insert(used, links.Take())
	end
	while #used > count do
		links.Give(table.remove(used) :: any)
	end
	local frames: { CFrame } = {}
	local previous = from
	local size = length / count
	for index, link in used do
		local share = index / count
		local point = from:Lerp(to, share) - Vector3.new(0, sag * 4 * share * (1 - share), 0)
		local middle = previous:Lerp(point, 0.5)
		if (point - previous).Magnitude > 0.01 then
			frames[index] = CFrame.lookAt(middle, point)
				* CFrame.Angles(0, 0, if index % 2 == 0 then 0 else math.pi / 2)
		else
			frames[index] = CFrame.new(middle)
		end
		link.Size = Vector3.new(0.16, 0.5, size * 1.2)
		previous = point
	end
	workspace:BulkMoveTo(used, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

type Shaking = { Source: BasePart, Ghost: Part }

-- Copies of the bricks round the hook rattle while the real ones are hidden from this client
local function grabBricks(position: Vector3, radius: number): { Shaking }
	local grabbed: { Shaking } = {}
	for _, part in workspace:GetPartBoundsInRadius(position, radius) do
		if #grabbed >= MAX_SHAKING then
			break
		end
		if CollectionService:HasTag(part, Constants.Tags.Destructible) and part:IsA("Part") then
			local ghost = EffectKit.Part(part.Size, part.Color, part.Material, part.Shape)
			ghost.Transparency = part.Transparency
			ghost.CFrame = part.CFrame
			ghost.Parent = EffectKit.Folder()
			part.LocalTransparencyModifier = 1
			table.insert(grabbed, { Source = part, Ghost = ghost })
		end
	end
	return grabbed
end

local function releaseBricks(grabbed: { Shaking })
	for _, entry in grabbed do
		entry.Source.LocalTransparencyModifier = 0
		entry.Ghost:Destroy()
	end
	table.clear(grabbed)
end

local function rattle(grabbed: { Shaking }, strength: number)
	for _, entry in grabbed do
		-- Broken by someone else in the meantime
		if not CollectionService:HasTag(entry.Source, Constants.Tags.Destructible) then
			entry.Ghost.Transparency = 1
			continue
		end
		local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * strength
		entry.Ghost.CFrame = entry.Source.CFrame + jitter
	end
end

local function throwChain(effect: Types.WeaponEffect, miss: boolean)
	local userId = effect.UserId
	local previous = chains[userId]
	if previous then
		previous.Cancelled = true
	end
	local chain: Chain = { TornAt = nil, Cancelled = false }
	chains[userId] = chain

	local flight = math.max(if miss then effect.Duration else effect.Interval or 0, 0.05)
	local used: { BasePart } = {}
	local head = hookHead()
	local grabbed: { Shaking } = {}
	local bitten = false
	local nextDust = 0
	local toward = CFrame.lookAt(effect.Origin, effect.Target)
	SoundController.Play("ChainThrow", effect.Origin, fromUser(userId))

	local function finish(): boolean
		releaseBricks(grabbed)
		-- A newer throw keeps the held hook hidden and the creak to itself
		if chains[userId] == chain then
			chains[userId] = nil
			hideHeldHook(userId, false)
			SoundController.StopLoop("chain" .. userId)
		end
		for _, part in used do
			links.Give(part :: Part)
		end
		for _, part in head do
			part:Destroy()
		end
		return true
	end

	EffectKit.Run(function(now)
		local age = now - effect.StartAt
		local hand = handPosition(userId, effect.Origin)
		local tip = effect.Target
		local sag = 0
		local torn = chain.TornAt
		local expires = if miss then flight + 0.3 else effect.Duration + 0.6
		if chain.Cancelled or (torn and now - torn > 0.35) or (not torn and age > expires) then
			return finish()
		end
		hideHeldHook(userId, true)
		if torn then
			-- Whipped back to the hand
			local t = math.clamp((now - torn) / 0.35, 0, 1)
			tip = effect.Target:Lerp(hand, t)
			sag = 3 * math.sin(t * math.pi)
		elseif age < flight then
			local t = age / flight
			tip = hand:Lerp(effect.Target, t)
			sag = (tip - hand).Magnitude * 0.12
		elseif miss then
			local t = math.clamp((age - flight) / 0.3, 0, 1)
			tip = effect.Target:Lerp(hand, t)
			sag = (tip - hand).Magnitude * 0.25
		else
			if not bitten then
				bitten = true
				grabbed = grabBricks(effect.Target, effect.Radius * 0.7)
				SoundController.Play("ChainBite", effect.Target, fromUser(userId))
				SoundController.StartLoop("chain" .. userId, "ChainCreakLoop", head[1])
				VFXController.Puff(effect.Target, STONE, Enum.Material.Slate, 6)
			end
			local strain = math.clamp((age - flight) / math.max(effect.Duration - flight, 0.1), 0, 1)
			-- The slack is taken up, then the chain hums
			sag = (tip - hand).Magnitude * 0.08 * math.max(1 - strain * 4, 0)
			rattle(grabbed, 0.08 + 0.45 * strain)
			tip += Vector3.new(0, math.sin(now * 70) * 0.12 * strain, 0)
			if now >= nextDust then
				nextDust = now + 0.16 - 0.09 * strain
				local spread = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
				VFXController.Puff(effect.Target + spread * effect.Radius, STONE, Enum.Material.Slate, 1)
			end
			if own(userId) then
				VFXController.Shake(0.05 + 0.15 * strain, 0.1)
			end
		end
		if (tip - hand).Magnitude > 0.1 then
			toward = CFrame.lookAt(tip, tip + (tip - hand))
		end
		placeHead(head, toward.Rotation + tip)
		drawChain(used, hand, tip, sag)
		return false
	end)
end

local function tearChain(effect: Types.WeaponEffect)
	local chain = chains[effect.UserId]
	if chain then
		chain.TornAt = workspace:GetServerTimeNow()
	end
	SoundController.Play("ChainTear", effect.Target, fromUser(effect.UserId))
	SoundController.Play("BreakMetal", effect.Target, fromUser(effect.UserId, 0.8))
	local toward = effect.Origin - effect.Target
	toward = if toward.Magnitude > 1 then toward.Unit else Vector3.zAxis
	for index = 0, 3 do
		VFXController.Puff(effect.Target + toward * index * 3, STONE, Enum.Material.Slate, 10 - index * 2)
	end
	VFXController.ShakeAt(effect.Target, 1, 90, 0.5)
end

---- Powder Barrels ----

type Barrel = { Model: Model, Spark: Part, Position: Vector3, Alive: boolean }

local barrels: { [number]: { [string]: Barrel } } = {}
local cleared: { [number]: number } = {} -- bumped to stop a lit sequence

local function barrelModel(): (Model, Part)
	local model = Instance.new("Model")
	model.Name = "PowderBarrel"
	local function add(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local part = EffectKit.Part(size, color, material, shape)
		part.CFrame = offset
		part.Parent = model
		return part
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local cylinder = Enum.PartType.Cylinder
	local body = add(Vector3.new(2.4, 1.9, 1.9), upright, WOOD, Enum.Material.WoodPlanks, cylinder)
	add(Vector3.new(1.2, 2.15, 2.15), upright, WOOD, Enum.Material.WoodPlanks, cylinder)
	for _, y in { -0.9, 0.9 } do
		add(Vector3.new(0.22, 2.1, 2.1), CFrame.new(0, y, 0) * upright, IRON, Enum.Material.Metal, cylinder)
	end
	local fuse = CFrame.new(0.2, 1.55, 0) * CFrame.Angles(0, 0, math.rad(-30))
	add(Vector3.new(0.12, 0.8, 0.12), fuse, STONE, Enum.Material.Fabric)
	local spark = add(Vector3.one * 0.4, CFrame.new(0.45, 1.95, 0), EMBER, Enum.Material.Neon, Enum.PartType.Ball)

	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 230, 140), EMBER)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.45, 0)
	sparks.Lifetime = NumberRange.new(0.2, 0.45)
	sparks.Speed = NumberRange.new(3, 9)
	sparks.SpreadAngle = Vector2.new(80, 80)
	sparks.Rate = 25
	sparks.Parent = spark
	-- The body's own axis is X; the model is placed by an upright frame at its middle
	body.PivotOffset = upright:Inverse()
	model.PrimaryPart = body
	return model, spark
end

local function removeBarrel(userId: number, id: string)
	local mine = barrels[userId]
	local barrel = mine and mine[id]
	if not mine or not barrel then
		return
	end
	barrel.Alive = false
	mine[id] = nil
	barrel.Model:Destroy()
	if next(mine) == nil then
		SoundController.StopLoop("fuse" .. userId)
		barrels[userId] = nil
	end
end

local function stickBarrel(effect: Types.WeaponEffect)
	local userId, id = effect.UserId, effect.Id
	if not id then
		return
	end
	local model, spark = barrelModel()
	local barrel: Barrel = { Model = model, Spark = spark, Position = effect.Target, Alive = true }
	local mine = barrels[userId] or {}
	barrels[userId] = mine
	mine[id] = barrel

	local flight = math.max(effect.Duration, 0.05)
	local velocity = (effect.Target - effect.Origin - GRAVITY * (flight * flight / 2)) / flight
	local normal = effect.Normal or Vector3.yAxis
	-- Upright on a floor, on its side against a wall
	local right = normal:Cross(if math.abs(normal.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis).Unit
	local resting = CFrame.fromMatrix(effect.Target, right, normal)
	local landed = false
	SoundController.Play("ChainThrow", effect.Origin, fromUser(userId, 0.8, 0.7))
	model:PivotTo(CFrame.new(effect.Origin))
	model.Parent = EffectKit.Folder()

	EffectKit.Run(function(now)
		if not barrel.Alive then
			return true
		end
		local age = now - effect.StartAt
		if age > BARREL_EXPIRES then
			removeBarrel(userId, id)
			return true
		end
		if age < flight then
			local position = effect.Origin + velocity * age + GRAVITY * (age * age / 2)
			model:PivotTo(CFrame.new(position) * CFrame.Angles(age * 9, age * 3, 0))
		elseif not landed then
			landed = true
			model:PivotTo(resting)
			SoundController.Play("BarrelStick", effect.Target, fromUser(userId))
			SoundController.StartLoop("fuse" .. userId, "FuseLoop", spark)
			VFXController.Puff(effect.Target - normal, WOOD, Enum.Material.Wood, 1)
		else
			-- Sputtering
			spark.Size = Vector3.one * (0.25 + math.random() * 0.4)
		end
		return false
	end)
end

local function lightBarrels(effect: Types.WeaponEffect)
	local points, interval = effect.Points, effect.Interval
	if not points or not interval then
		return
	end
	local userId = effect.UserId
	local generation = cleared[userId]
	local index = 1
	EffectKit.Run(function(now)
		if cleared[userId] ~= generation then
			return true
		end
		while index <= #points and now >= effect.StartAt + (index - 1) * interval do
			local point = points[index]
			local mine = barrels[userId]
			if mine then
				for id, barrel in mine do
					if (barrel.Position - point).Magnitude < 0.5 then
						removeBarrel(userId, id)
						break
					end
				end
			end
			VFXController.Explosion(point, EMBER, effect.Radius, "Explosion", userId)
			VFXController.Flash(point, 0.2, 70)
			index += 1
		end
		return index > #points
	end)
end

local function clearBarrels(userId: number)
	cleared[userId] = (cleared[userId] or 0) + 1
	local mine = barrels[userId]
	if mine then
		for id, barrel in mine do
			VFXController.Puff(barrel.Position, WOOD, Enum.Material.Wood, 2)
			removeBarrel(userId, id)
		end
	end
end

---- Dispatch ----

local function onEffect(effect: Types.WeaponEffect)
	if type(effect) ~= "table" then
		return
	end
	local kind = effect.Kind
	if kind == "Slam" then
		if not own(effect.UserId) then
			WeaponEffects.SlamImpact(effect.Origin, effect.Radius, effect.UserId)
		end
		crack(effect)
	elseif kind == "HookThrown" then
		throwChain(effect, false)
	elseif kind == "HookTorn" then
		tearChain(effect)
	elseif kind == "HookMissed" then
		-- No flight time: the throw was called off
		if effect.Duration > 0 then
			throwChain(effect, true)
		elseif chains[effect.UserId] then
			chains[effect.UserId].Cancelled = true
		end
	elseif kind == "BarrelStuck" then
		stickBarrel(effect)
	elseif kind == "BarrelsLit" then
		lightBarrels(effect)
	elseif kind == "BarrelsCleared" then
		clearBarrels(effect.UserId)
	elseif kind == "Dragon" then
		Dragon.Start(effect)
	end
end

function WeaponEffects.Init()
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.WeaponEffect) :: RemoteEvent
		remote.OnClientEvent:Connect(onEffect)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearBarrels(player.UserId)
		cleared[player.UserId] = nil
	end)
end

return WeaponEffects
