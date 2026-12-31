--!strict
-- The Dragon Horn's spectacle: the call, a shadow and a roar, then a dragon built from parts sweeps along the line
-- breathing fire and flies away. Damage is the server's; its strike times are the same ones used here.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local EffectKit = require(script.Parent.EffectKit)
local SoundController = require(script.Parent.SoundController)
local VFXController = require(script.Parent.VFXController)

local DELAY = 2.2 -- from the call to the first strike, as the server has it
local APPEAR = 0.35
local ROAR_AT = 1.15
local LEAVE_SECONDS = 2.4
local ALTITUDE = 30
local TRAIL = 26 -- how far the body flies behind the fire
local FLAP_RATE = 7
local BURN_SECONDS = 3
local BURN_PATCHES = 24
local SCORCH_SECONDS = 12
local STREAM = 7

local HIDE = Color3.fromRGB(122, 30, 28)
local BACK = Color3.fromRGB(72, 16, 20)
local BELLY = Color3.fromRGB(214, 160, 84)
local WING = Color3.fromRGB(168, 52, 32)
local HORN = Color3.fromRGB(230, 214, 176)
local EYE = Color3.fromRGB(255, 220, 60)
local FIRE = Color3.fromRGB(255, 130, 30)
local SOOT = Color3.fromRGB(24, 18, 14)

type Piece = { Joint: string, Offset: CFrame }
type Beast = {
	Model: Model,
	Pieces: { Piece },
	Parts: { BasePart }, -- in the order of Pieces
	Head: BasePart,
	Glow: PointLight,
	Shadow: { Part },
	Stream: { Part },
	Breath: ParticleEmitter,
	Mouth: Attachment,
}

local Dragon = {}

local free: { Beast } = {}

-- The head, wings, body and tail. The dragon faces -Z, and each piece hangs from a joint that pose() moves.
local function build(): Beast
	local model = Instance.new("Model")
	model.Name = "Dragon"
	local pieces: { Piece } = {}
	local parts: { BasePart } = {}
	local function add(part: BasePart, joint: string, offset: CFrame)
		part.Parent = model
		table.insert(pieces, { Joint = joint, Offset = offset })
		table.insert(parts, part)
	end
	local function block(
		joint: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		shape: Enum.PartType?,
		material: Enum.Material?
	): Part
		local part = EffectKit.Part(size, color, material or Enum.Material.SmoothPlastic, shape)
		add(part, joint, offset)
		return part
	end
	local function wedge(joint: string, size: Vector3, offset: CFrame, color: Color3)
		local part = Instance.new("WedgePart")
		EffectKit.Inert(part, size, color, Enum.Material.SmoothPlastic)
		add(part, joint, offset)
	end
	local ball = Enum.PartType.Ball

	block("body", Vector3.new(7, 7, 7), CFrame.new(0, 0, -3.5), HIDE, ball)
	block("body", Vector3.new(6, 5.5, 9), CFrame.new(0, 0, 0), HIDE)
	block("body", Vector3.new(5.5, 5.5, 5.5), CFrame.new(0, -0.2, 4.5), HIDE, ball)
	block("body", Vector3.new(4, 1.4, 11), CFrame.new(0, -2.7, 0), BELLY)
	for index = 0, 4 do
		wedge("body", Vector3.new(0.6, 2.2, 2), CFrame.new(0, 3.5, -4 + index * 2.2), HORN)
	end
	for _, x in { -2.8, 2.8 } do
		for _, z in { -2.5, 3.5 } do
			local thigh = CFrame.new(x, -3, z) * CFrame.Angles(math.rad(35), 0, 0)
			block("body", Vector3.new(1.6, 3.6, 2), thigh, BACK)
			block("body", Vector3.new(1.1, 1, 3.2), CFrame.new(x, -4.4, z + 2), BACK)
			for _, toe in { -0.4, 0.4 } do
				wedge("body", Vector3.new(0.35, 0.5, 1.1), CFrame.new(x + toe, -4.8, z + 0.4), HORN)
			end
		end
	end

	for index = 1, 4 do
		local joint = "neck" .. index
		local width = 4.4 - index * 0.4
		block(joint, Vector3.new(width, width, 3.4), CFrame.new(0, 0, -1.4), HIDE)
		block(joint, Vector3.new(width * 0.7, 0.8, 3.2), CFrame.new(0, -width / 2, -1.4), BELLY)
		wedge(joint, Vector3.new(0.5, 1.4, 1.6), CFrame.new(0, width / 2 + 0.6, -1.4), HORN)
	end

	local head = block("head", Vector3.new(3.6, 3, 3.6), CFrame.new(0, 0, -1.6), HIDE)
	block("head", Vector3.new(2.6, 1.6, 4), CFrame.new(0, 0, -5), HIDE)
	for _, x in { -1, 1 } do
		block("head", Vector3.one * 0.8, CFrame.new(x * 1.7, 0.7, -2.8), EYE, ball, Enum.Material.Neon)
		local horn = CFrame.new(x * 1.2, 2.2, 0.8) * CFrame.Angles(math.rad(55), 0, math.rad(-x * 15))
		block("head", Vector3.new(0.7, 4, 0.7), horn, HORN)
		block("head", Vector3.new(0.45, 0.6, 0.45), CFrame.new(x * 0.7, 1, -6.6), BACK)
		for tooth = 0, 2 do
			local at = CFrame.new(x, -1, -4.2 - tooth * 1.1) * CFrame.Angles(math.rad(180), 0, 0)
			wedge("head", Vector3.new(0.3, 0.7, 0.4), at, HORN)
		end
	end
	block("jaw", Vector3.new(2.3, 0.8, 5), CFrame.new(0, -0.4, -2.6), BACK)
	block("jaw", Vector3.new(1.6, 0.2, 4), CFrame.new(0, 0.1, -2.6), FIRE, nil, Enum.Material.Neon)

	for _, side in { -1, 1 } do
		local letter = if side < 0 then "L" else "R"
		local turn = CFrame.Angles(0, 0, math.rad(-90 * side))
		local inner, outer = "wing" .. letter .. "1", "wing" .. letter .. "2"
		block(inner, Vector3.new(12, 1.1, 1.1), CFrame.new(side * 6, 0, 0), BACK)
		block(inner, Vector3.new(12, 0.2, 9), CFrame.new(side * 6, -0.2, 4.6), WING)
		wedge(inner, Vector3.new(0.6, 1, 2.4), CFrame.new(side * 12, 0.3, -1.2), HORN)
		block(outer, Vector3.new(15, 0.8, 0.8), CFrame.new(side * 7.5, 0, 0), BACK)
		-- Triangles of skin, broad at the elbow and running out to the tip
		wedge(outer, Vector3.new(0.2, 15, 9), CFrame.new(side * 7.5, -0.2, 4.6) * turn, WING)
		local finger = CFrame.new(side * 5, 0, 4.4) * CFrame.Angles(0, side * 0.25, 0)
		block(outer, Vector3.new(0.45, 0.45, 9), finger, BACK)
	end

	for index = 1, 7 do
		local joint = "tail" .. index
		local width = 4 - index * 0.45
		block(joint, Vector3.new(width, width, 3.6), CFrame.new(0, 0, 1.6), HIDE)
		wedge(joint, Vector3.new(0.35, 1.2, 1.4), CFrame.new(0, width / 2 + 0.5, 1.6), HORN)
	end
	local spade = CFrame.new(0, 0, 5) * CFrame.Angles(0, 0, math.rad(90))
	wedge("tail7", Vector3.new(0.3, 2.6, 2.8), spade * CFrame.new(0, 1.3, 0), WING)
	wedge("tail7", Vector3.new(0.3, 2.6, 2.8), spade * CFrame.new(0, -1.3, 0) * CFrame.Angles(0, 0, math.pi), WING)

	local glow = Instance.new("PointLight")
	glow.Color = FIRE
	glow.Range = 45
	glow.Brightness = 1.4
	glow.Enabled = false
	glow.Parent = head

	local mouth = Instance.new("Attachment")
	mouth.Parent = workspace.Terrain
	local breath = Instance.new("ParticleEmitter")
	breath.Texture = "rbxasset://textures/particles/fire_main.dds"
	breath.Color = ColorSequence.new(Color3.fromRGB(255, 235, 150), Color3.fromRGB(235, 70, 20))
	breath.LightEmission = 0.9
	breath.Size = NumberSequence.new(2.5, 9)
	breath.Transparency = NumberSequence.new(0.1, 1)
	breath.Lifetime = NumberRange.new(0.35, 0.5)
	breath.Speed = NumberRange.new(65, 90)
	breath.SpreadAngle = Vector2.new(9, 9)
	breath.Rotation = NumberRange.new(0, 360)
	breath.Rate = 110
	breath.EmissionDirection = Enum.NormalId.Front
	breath.Enabled = false
	breath.Parent = mouth

	local stream: { Part } = {}
	for index = 1, STREAM do
		stream[index] = EffectKit.Part(Vector3.one, FIRE, Enum.Material.Neon, ball)
		stream[index].Transparency = 1
		stream[index].Parent = model
	end
	local shadow: { Part } = {}
	for index, size in { Vector3.new(9, 0.1, 30), Vector3.new(48, 0.1, 9), Vector3.new(24, 0.1, 15) } do
		shadow[index] = EffectKit.Part(size, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic)
		shadow[index].Parent = model
	end

	return {
		Model = model,
		Pieces = pieces,
		Parts = parts,
		Head = head,
		Glow = glow,
		Shadow = shadow,
		Stream = stream,
		Breath = breath,
		Mouth = mouth,
	}
end

-- Where every joint is for this moment's wingbeat. `dip` bends the neck down to breathe.
local function pose(root: CFrame, age: number, dip: number, gape: number): { [string]: CFrame }
	local joints: { [string]: CFrame } = {}
	local beat = age * FLAP_RATE
	local body = root * CFrame.new(0, -math.sin(beat) * 0.9, 0)
	joints.body = body

	local neck = body * CFrame.new(0, 1, -5.5)
	for index = 1, 4 do
		local bend = math.rad(14 - index * 3) - dip * math.rad(13)
		neck = neck * CFrame.Angles(bend, math.sin(age * 2.3 - index * 0.5) * 0.06, 0)
		joints["neck" .. index] = neck
		neck *= CFrame.new(0, 0, -2.7)
	end
	local head = neck * CFrame.Angles(-math.rad(6) - dip * math.rad(8), 0, 0)
	joints.head = head
	joints.jaw = head * CFrame.new(0, -1.1, -1) * CFrame.Angles(-gape * math.rad(34), 0, 0)

	local flap = math.sin(beat)
	for _, side in { -1, 1 } do
		local letter = if side < 0 then "L" else "R"
		local shoulder = body * CFrame.new(side * 2.6, 1.8, -2.5) * CFrame.Angles(0, 0, side * (flap * 0.62 + 0.12))
		joints["wing" .. letter .. "1"] = shoulder
		joints["wing" .. letter .. "2"] = shoulder
			* CFrame.new(side * 12, 0, 0)
			* CFrame.Angles(0, -side * 0.12, side * math.sin(beat - 0.9) * 0.55)
	end

	local tail = body * CFrame.new(0, 0, 5.5)
	for index = 1, 7 do
		local sway = math.sin(age * 3.2 - index * 0.7) * 0.13
		tail = tail * CFrame.Angles(math.sin(beat - index * 0.6) * 0.06, sway, 0)
		joints["tail" .. index] = tail
		tail *= CFrame.new(0, 0, 3.1)
	end
	return joints
end

---- Fire left on the ground ----

type Burn = { Attachment: Attachment, Flames: ParticleEmitter, Smoke: ParticleEmitter, Token: number }

local burns: { Burn } = {}
local nextBurn = 1
local scorches = EffectKit.Pool(48, function()
	return EffectKit.Part(Vector3.one, SOOT, Enum.Material.Slate, Enum.PartType.Cylinder)
end)

local function newBurn(): Burn
	local attachment = Instance.new("Attachment")
	attachment.Parent = workspace.Terrain
	local flames = Instance.new("ParticleEmitter")
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(220, 60, 15))
	flames.LightEmission = 0.85
	flames.Size = NumberSequence.new(3.5, 0.5)
	flames.Transparency = NumberSequence.new(0.15, 1)
	flames.Lifetime = NumberRange.new(0.5, 1.1)
	flames.Speed = NumberRange.new(4, 13)
	flames.SpreadAngle = Vector2.new(60, 60)
	flames.Rotation = NumberRange.new(0, 360)
	flames.Rate = 22
	flames.Enabled = false
	flames.Parent = attachment
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(55, 48, 44))
	smoke.Size = NumberSequence.new(3, 9)
	smoke.Transparency = NumberSequence.new(0.45, 1)
	smoke.Lifetime = NumberRange.new(1.5, 2.5)
	smoke.Speed = NumberRange.new(5, 9)
	smoke.SpreadAngle = Vector2.new(25, 25)
	smoke.Rate = 4
	smoke.Enabled = false
	smoke.Parent = attachment
	return { Attachment = attachment, Flames = flames, Smoke = smoke, Token = 0 }
end

local function burnAt(position: Vector3, radius: number)
	local burn = burns[nextBurn]
	if not burn then
		burn = newBurn()
		burns[nextBurn] = burn
	end
	nextBurn = nextBurn % BURN_PATCHES + 1
	burn.Token += 1
	local token = burn.Token
	burn.Attachment.Position = position + Vector3.yAxis
	burn.Flames.Enabled = true
	burn.Smoke.Enabled = true
	burn.Flames:Emit(14)
	task.delay(BURN_SECONDS, function()
		if burn.Token == token then
			burn.Flames.Enabled = false
			burn.Smoke.Enabled = false
		end
	end)

	local scorch = scorches.Take()
	local width = radius * (0.8 + math.random() * 0.3)
	scorch.Size = Vector3.new(0.15, width, width)
	scorch.CFrame = CFrame.new(position + Vector3.new(0, 0.05 + math.random() * 0.08, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	scorch.Transparency = 0.25
	TweenService:Create(scorch, TweenInfo.new(SCORCH_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
		Transparency = 1,
	}):Play()
	task.delay(SCORCH_SECONDS, scorches.Give, scorch)
end

---- The flight ----

local function glowSky(position: Vector3, seconds: number)
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - position).Magnitude > 260 then
		return
	end
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "DragonGlow"
	tint.Parent = Lighting
	local warm = { TintColor = Color3.fromRGB(255, 200, 165), Contrast = 0.12 }
	TweenService:Create(tint, TweenInfo.new(1.2), warm):Play()
	task.delay(seconds, function()
		TweenService:Create(tint, TweenInfo.new(1.5), { TintColor = Color3.new(1, 1, 1), Contrast = 0 }):Play()
		task.wait(1.6)
		tint:Destroy()
	end)
end

local function casterDown(userId: number): boolean
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return true
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health <= 0
end

local function release(beast: Beast)
	beast.Breath.Enabled = false
	beast.Glow.Enabled = false
	for _, part in beast.Stream do
		part.Transparency = 1
	end
	beast.Model.Parent = nil
	if #free < 2 then
		table.insert(free, beast)
	else
		beast.Mouth:Destroy()
		beast.Model:Destroy()
	end
end

function Dragon.Start(effect: Types.WeaponEffect)
	local points, interval = effect.Points, effect.Interval
	if not points or not interval or #points < 2 then
		return
	end
	local first, last = points[1], points[#points]
	local span = Vector3.new(last.X - first.X, 0, last.Z - first.Z)
	if span.Magnitude < 0.1 then
		return
	end
	local direction = span.Unit
	local speed = span.Magnitude / ((#points - 1) * interval)
	local fireEnds = DELAY + (#points - 1) * interval
	local height = first.Y
	for _, point in points do
		height = math.max(height, point.Y)
	end
	height += ALTITUDE

	-- The body's place at a time after the call: it swoops down, runs level over the fire, then climbs away
	local function flight(age: number): Vector3
		local along = speed * (age - DELAY) - TRAIL
		local rise = 0
		if age < DELAY then
			local early = DELAY - age
			along -= 16 * early * early
			rise = 13 * early * early
		elseif age > fireEnds then
			local late = age - fireEnds
			rise = 14 * late * late
		end
		return Vector3.new(first.X, height + rise, first.Z) + direction * along
	end

	-- The fire's point on the ground at a time
	local function firePoint(age: number): Vector3
		local index = math.clamp((age - DELAY) / interval + 1, 1, #points)
		local low = math.floor(index)
		return points[low]:Lerp(points[math.min(low + 1, #points)], index - low)
	end

	SoundController.Play("HornCall", effect.Origin, { Source = tostring(effect.UserId) })
	SoundController.Play("HornFanfare", effect.Origin, { Source = tostring(effect.UserId) })
	glowSky(first, fireEnds)

	local beast: Beast? = nil
	local stopped = false
	local roared = false
	local breathing = false
	local nextStrike = 1
	local lastBeat = 0
	local loopKey = "dragon" .. effect.UserId

	EffectKit.Run(function(now)
		local age = now - effect.StartAt
		if age > fireEnds + LEAVE_SECONDS then
			if beast then
				release(beast)
			end
			SoundController.StopLoop(loopKey)
			return true
		end
		if not stopped and age < fireEnds and casterDown(effect.UserId) then
			stopped = true
		end
		if age < APPEAR then
			return false
		end
		local dragon: Beast = beast or table.remove(free) or build()
		beast = dragon
		dragon.Model.Parent = EffectKit.Folder()

		local position = flight(age)
		local root = CFrame.lookAt(position, flight(age + 0.05))
		local firing = not stopped and age >= DELAY - 0.15 and age <= fireEnds + 0.1
		local dip = math.clamp((age - DELAY + 0.6) / 0.5, 0, 1) * math.clamp((fireEnds + 0.5 - age) / 0.5, 0, 1)
		local gape = if firing then 1 elseif age > ROAR_AT and age < ROAR_AT + 0.7 then 0.8 else 0.1
		local joints = pose(root, age, dip, gape)
		local frames: { CFrame } = table.create(#dragon.Pieces)
		for index, piece in dragon.Pieces do
			frames[index] = joints[piece.Joint] * piece.Offset
		end
		workspace:BulkMoveTo(dragon.Parts, frames, Enum.BulkMoveMode.FireCFrameChanged)

		-- The shadow crosses the ground ahead of the fire
		local under = Vector3.new(position.X, firePoint(age + TRAIL / speed).Y + 0.3, position.Z)
		local heading = CFrame.lookAt(under, under + direction)
		local darkness = 0.45 * math.clamp((age - APPEAR) / 0.6, 0, 1) * math.clamp((fireEnds + 1.2 - age) / 0.8, 0, 1)
		for _, part in dragon.Shadow do
			part.CFrame = heading
			part.Transparency = 1 - darkness
		end

		local beat = math.floor(age * FLAP_RATE / (2 * math.pi) + 0.25)
		if beat ~= lastBeat then
			lastBeat = beat
			SoundController.Play("DragonWing", position, { Source = loopKey })
		end
		if not roared and age >= ROAR_AT then
			roared = true
			SoundController.Play("DragonRoar", nil, { Source = loopKey, Parent = dragon.Head })
			SoundController.Play("DragonGrowl", nil, { Source = loopKey, Parent = dragon.Head })
			VFXController.ShakeAt(position, 0.6, 220, 0.9)
		end

		local mouth = (joints.head * CFrame.new(0, -0.8, -7)).Position
		local target = firePoint(age + 0.05)
		dragon.Mouth.WorldCFrame = CFrame.lookAt(mouth, target)
		dragon.Breath.Enabled = firing
		dragon.Glow.Enabled = firing
		for index, part in dragon.Stream do
			-- Balls of flame running down the breath
			local share = (index / STREAM + age * 4) % 1
			part.Size = Vector3.one * (1.2 + share * 5)
			part.CFrame = CFrame.new(mouth:Lerp(target, share))
			part.Color = EYE:Lerp(FIRE, share)
			part.Transparency = if firing then 0.2 + share * 0.55 else 1
		end
		if firing ~= breathing then
			breathing = firing
			if firing then
				SoundController.StartLoop(loopKey, "DragonFireLoop", dragon.Head)
			else
				SoundController.StopLoop(loopKey)
				SoundController.Play("DragonGrowl", nil, { Source = loopKey, Parent = dragon.Head })
			end
		end

		while not stopped and nextStrike <= #points and age >= DELAY + (nextStrike - 1) * interval do
			local point = points[nextStrike]
			burnAt(point, effect.Radius)
			-- Flames to either side, so the whole swathe burns
			local side = direction:Cross(Vector3.yAxis) * effect.Radius * 0.55
			local beside = point + (if nextStrike % 2 == 0 then side else -side)
			burnAt(Vector3.new(beside.X, EffectKit.Ground(beside, 3), beside.Z), effect.Radius * 0.6)
			VFXController.Puff(point + Vector3.new(0, 2, 0), FIRE, Enum.Material.Metal, 12)
			if nextStrike % 3 == 1 then
				SoundController.Play("FireImpact", point, { Source = loopKey .. nextStrike })
				VFXController.Flash(point, 0.18, 110)
			end
			VFXController.ShakeAt(point, 1, 150, 0.4)
			nextStrike += 1
		end
		return false
	end)
end

return Dragon
