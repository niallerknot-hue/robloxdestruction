--!strict
-- Destruction effects from the batched FX event: dust, chips, explosions, shake, flashes and damage numbers.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local WorkerData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorkerData"))
local SoundController = require(script.Parent.SoundController)
local Strikes = require(script.Parent.Strikes)

local POOL_SIZE = 24
local BLAST_POOL_SIZE = 6
local MAX_FLOATING_TEXTS = 8
local SHAKE_RANGE = 120
local WORKER_HEARING_RANGE = 55 -- a hired worker's breakages are heard only this close to the camera
local WORKER_VOLUME = 0.4

local VFXController = {}

type Puff = { Attachment: Attachment, Dust: ParticleEmitter, Chips: ParticleEmitter }
type Blast = { Attachment: Attachment, Fire: ParticleEmitter, Smoke: ParticleEmitter }
local puffs: { Puff } = {}
local blasts: { Blast } = {}
local nextBlast = 1
local nextPuff = 1
local floatingTexts = 0
local shakeStrength = 0
local shakeDecay = 0

local function effectPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	part.Parent = workspace
	return part
end

local function createPuff(): Puff
	local attachment = Instance.new("Attachment")
	attachment.Parent = workspace.Terrain

	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Enabled = false
	dust.Lifetime = NumberRange.new(0.6, 1.3)
	dust.Speed = NumberRange.new(4, 12)
	dust.Drag = 3
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Rotation = NumberRange.new(0, 360)
	dust.Size = NumberSequence.new(1.5, 4.5)
	dust.Transparency = NumberSequence.new(0.35, 1)
	dust.Parent = attachment

	local chips = Instance.new("ParticleEmitter")
	chips.Enabled = false
	chips.Lifetime = NumberRange.new(0.5, 1)
	chips.Speed = NumberRange.new(14, 30)
	chips.Acceleration = Vector3.new(0, -70, 0)
	chips.SpreadAngle = Vector2.new(180, 180)
	chips.Rotation = NumberRange.new(0, 360)
	chips.RotSpeed = NumberRange.new(-300, 300)
	chips.Parent = attachment

	return { Attachment = attachment, Dust = dust, Chips = chips }
end

local function burst(position: Vector3, color: Color3, material: Enum.Material, count: number)
	local puff = puffs[nextPuff]
	if not puff then
		puff = createPuff()
		puffs[nextPuff] = puff
	end
	nextPuff = nextPuff % POOL_SIZE + 1
	puff.Attachment.Position = position

	local glassy = material == Enum.Material.Glass
	local metal = material == Enum.Material.Metal
		or material == Enum.Material.DiamondPlate
		or material == Enum.Material.CorrodedMetal
	local wood = material == Enum.Material.Wood or material == Enum.Material.WoodPlanks

	if glassy or metal then
		puff.Chips.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		puff.Chips.LightEmission = 0.8
		puff.Chips.Size = NumberSequence.new(0.7, 0.1)
	else
		puff.Chips.Texture = "rbxasset://textures/particles/smoke_main.dds"
		puff.Chips.LightEmission = 0
		puff.Chips.Size = NumberSequence.new(if wood then 0.75 else 0.55, 0.3)
	end
	local chipColor = if glassy then Color3.fromRGB(200, 235, 255) else color
	puff.Chips.Color = ColorSequence.new(chipColor:Lerp(Color3.new(0, 0, 0), if glassy then 0 else 0.15))
	puff.Dust.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(190, 180, 165), 0.5))

	-- A count of 0 is a strike that broke nothing: a small chip puff
	local scale = if count > 0 then math.clamp(math.sqrt(count), 1, 4) else 0.45
	puff.Chips:Emit(math.floor(7 * scale))
	if not glassy and not metal then
		puff.Dust:Emit(math.floor((if wood then 3 else 6) * scale))
	end
end

VFXController.Puff = burst

local function createBlast(): Blast
	local attachment = Instance.new("Attachment")
	attachment.Parent = workspace.Terrain

	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Enabled = false
	fire.Lifetime = NumberRange.new(0.35, 0.7)
	fire.Drag = 4
	fire.SpreadAngle = Vector2.new(180, 180)
	fire.Rotation = NumberRange.new(0, 360)
	fire.RotSpeed = NumberRange.new(-90, 90)
	fire.LightEmission = 0.9
	fire.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	fire.ZOffset = 1
	fire.Parent = attachment

	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Enabled = false
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 64, 60), Color3.fromRGB(125, 120, 115))
	smoke.Lifetime = NumberRange.new(1, 1.8)
	smoke.Drag = 3
	smoke.Acceleration = Vector3.new(0, 7, 0)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Parent = attachment

	return { Attachment = attachment, Fire = fire, Smoke = smoke }
end

-- A ball of flame in the weapon's colour, then smoke. Both grow with the blast radius.
local function fireball(position: Vector3, color: Color3, radius: number)
	local blast = blasts[nextBlast]
	if not blast then
		blast = createBlast()
		blasts[nextBlast] = blast
	end
	nextBlast = nextBlast % BLAST_POOL_SIZE + 1
	blast.Attachment.Position = position

	local fire, smoke = blast.Fire, blast.Smoke
	fire.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.45), color)
	fire.Size = NumberSequence.new(radius * 0.35, radius * 0.75)
	fire.Speed = NumberRange.new(radius * 0.8, radius * 2.4)
	fire:Emit(14)
	smoke.Size = NumberSequence.new(radius * 0.4, radius * 0.9)
	smoke.Speed = NumberRange.new(radius * 0.6, radius * 1.6)
	smoke:Emit(8)
end

-- Shakes through Humanoid.CameraOffset, which always returns to zero, so the camera cannot drift
function VFXController.Shake(strength: number, duration: number)
	if strength <= shakeStrength then
		return
	end
	shakeStrength = strength
	shakeDecay = strength / math.max(duration, 0.05)
end

local function stepShake(delta: number)
	if shakeStrength <= 0 then
		return
	end
	shakeStrength = math.max(shakeStrength - shakeDecay * delta, 0)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * shakeStrength
		humanoid.CameraOffset = if shakeStrength > 0 then offset else Vector3.zero
	end
end

-- Shake that fades with distance from the camera, gone beyond range
function VFXController.ShakeAt(position: Vector3, strength: number, range: number, duration: number)
	local camera = workspace.CurrentCamera
	if camera then
		local closeness = 1 - (camera.CFrame.Position - position).Magnitude / range
		if closeness > 0 then
			VFXController.Shake(strength * closeness, duration)
		end
	end
end

local flash: ColorCorrectionEffect? = nil

-- A blink of light for an impact close by
function VFXController.Flash(position: Vector3, strength: number, range: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local closeness = 1 - (camera.CFrame.Position - position).Magnitude / range
	if closeness <= 0 then
		return
	end
	local existing = flash
	local shown: ColorCorrectionEffect = if existing and existing.Parent
		then existing
		else Instance.new("ColorCorrectionEffect")
	shown.Name = "ImpactFlash"
	shown.Parent = Lighting
	flash = shown
	shown.Brightness = strength * closeness
	shown.Contrast = strength * closeness * 0.6
	TweenService:Create(shown, TweenInfo.new(0.3), { Brightness = 0, Contrast = 0 }):Play()
end

local function explosion(
	position: Vector3,
	color: Color3,
	radius: number,
	sound: string,
	userId: number?,
	volume: number?,
	pitch: number?
)
	local wave = effectPart(Vector3.one * 2, CFrame.new(position), color, 0.55)
	wave.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = math.min(radius * 2.5, 60)
	light.Brightness = 8
	light.Parent = wave
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(wave, info, { Size = Vector3.one * radius * 1.6, Transparency = 1 }):Play()
	TweenService:Create(light, info, { Brightness = 0 }):Play()
	task.delay(0.4, function()
		wave:Destroy()
	end)

	fireball(position, color, radius)
	burst(position, color, Enum.Material.Metal, 16)
	burst(position, Color3.fromRGB(80, 70, 65), Enum.Material.Slate, 16)
	SoundController.Play(sound, position, {
		Source = tostring(userId),
		Own = userId == Players.LocalPlayer.UserId,
		Strike = true,
		Volume = volume,
		Pitch = pitch,
	})

	VFXController.ShakeAt(position, 0.9, SHAKE_RANGE, 0.45)
end

VFXController.Explosion = explosion

-- Where a siege shot comes down, whether or not anything breaks. Radius is the engine's blast radius.
function VFXController.Impact(position: Vector3, radius: number, heavy: boolean, sound: string?, userId: number?)
	local stone = Color3.fromRGB(125, 112, 96)
	burst(position, stone, Enum.Material.Slate, math.ceil(radius / 2))
	if heavy then
		for index = 1, 4 do
			local angle = index * math.pi / 2
			local offset = Vector3.new(math.cos(angle), 0.1, math.sin(angle)) * radius * 0.4
			burst(position + offset, stone, Enum.Material.Slate, math.ceil(radius / 3))
		end

		local wave = effectPart(Vector3.one * 2, CFrame.new(position), Color3.fromRGB(215, 195, 160), 0.45)
		wave.Shape = Enum.PartType.Ball
		wave.Material = Enum.Material.SmoothPlastic
		local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(wave, info, { Size = Vector3.one * radius * 1.5, Transparency = 1 }):Play()
		task.delay(0.45, function()
			wave:Destroy()
		end)
	end
	if sound then
		SoundController.Play(sound, position, {
			Volume = math.clamp(radius / 18, 0.7, 1.5),
			Source = tostring(userId),
			Own = userId == Players.LocalPlayer.UserId,
			Strike = true,
		})
	end

	local camera = workspace.CurrentCamera
	if camera and heavy then
		local closeness = 1 - (camera.CFrame.Position - position).Magnitude / (SHAKE_RANGE + radius * 2)
		if closeness > 0 then
			VFXController.Shake(closeness * math.clamp(radius / 28, 0.3, 1), 0.45)
		end
	end
end

local function floatingText(position: Vector3, text: string, color: Color3)
	if floatingTexts >= MAX_FLOATING_TEXTS then
		return
	end
	floatingTexts += 1
	local start = position + Vector3.new(math.random() * 2 - 1, 1.5, math.random() * 2 - 1)
	local part = effectPart(Vector3.one * 0.1, CFrame.new(start), color, 1)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(140, 36)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 200
	billboard.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextStrokeTransparency = 0.2
	label.Parent = billboard

	TweenService:Create(part, TweenInfo.new(1, Enum.EasingStyle.Quad), { Position = start + Vector3.new(0, 3.5, 0) })
		:Play()
	local fade = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.1, function()
		floatingTexts -= 1
		part:Destroy()
	end)
end

-- The material of the entry closest to the hit, which is what the weapon struck
local function struckMaterial(events: { Types.DestructionFxEvent }, hitPosition: Vector3): Enum.Material?
	local best: Enum.Material? = nil
	local bestDistance = math.huge
	for _, event in events do
		local distance = (event.Position - hitPosition).Magnitude
		if distance < bestDistance then
			best, bestDistance = event.Material, distance
		end
	end
	return best
end

local function onDestructionFx(
	events: { Types.DestructionFxEvent },
	hitPosition: Vector3,
	weaponId: string,
	attackerUserId: number?
)
	-- Only the hammer's swing is predicted here. Slams, hooks, barrels and dragon fire are drawn by WeaponEffects.
	local melee = weaponId == "war_hammer"
	local own = attackerUserId == Players.LocalPlayer.UserId
	-- Melee replies are matched to their swing by position; shots and the ram only by weapon
	local swing = if own then Strikes.Claim(weaponId, hitPosition, not melee) else nil

	local function show()
		for _, event in events do
			if not (event.Count == 0 and swing and swing.Puffed) then
				burst(event.Position, event.Color, event.Material, event.Count)
			end
		end
		-- Siege strikes are heard from the projectile or the ram, and our own swing has usually struck already
		local material = struckMaterial(events, hitPosition)
		if melee and material and not (swing and swing.Struck) then
			Strikes.PlayStrike(material, hitPosition, attackerUserId)
			if swing then
				swing.Struck = true
			end
		end
		-- A worker's blow itself is CrewController's to play; only what breaks is added, quietly and nearby
		if weaponId ~= WorkerData.SourceId then
			Strikes.PlayBreaks(events, hitPosition, attackerUserId)
			return
		end
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - hitPosition).Magnitude <= WORKER_HEARING_RANGE then
			Strikes.PlayBreaks(events, hitPosition, attackerUserId, WORKER_VOLUME)
		end
	end

	-- Nothing of our own attack shows before the weapon lands. Another ram's waits for its log.
	local delay = 0
	if swing then
		delay = swing.ContactAt - os.clock()
	elseif weaponId == "battering_ram" then
		delay = Strikes.RamContact
	end
	if delay > 0 then
		task.delay(delay, show)
	else
		show()
	end
end

function VFXController.Init()
	RunService.RenderStepped:Connect(stepShake)

	task.spawn(function()
		local damageRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.DamageDealt) :: RemoteEvent
		damageRemote.OnClientEvent:Connect(function(position: Vector3, amount: number, isKill: boolean)
			if isKill then
				floatingText(position, "+$" .. tostring(math.floor(amount)), Color3.fromRGB(255, 214, 90))
			else
				floatingText(position, "-" .. tostring(math.floor(amount)), Color3.fromRGB(255, 130, 70))
			end
		end)
	end)

	task.spawn(function()
		local fxRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.PlayDestructionFX) :: RemoteEvent
		fxRemote.OnClientEvent:Connect(onDestructionFx)
	end)
end

return VFXController
