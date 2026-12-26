--!strict
-- Destruction effects from the batched FX event: dust, chips, explosions, tracers, shake and damage numbers.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local SoundController = require(script.Parent.SoundController)

local POOL_SIZE = 24
local MAX_FLOATING_TEXTS = 8
local SHAKE_RANGE = 120

local VFXController = {}

type Puff = { Attachment: Attachment, Dust: ParticleEmitter, Chips: ParticleEmitter }
local puffs: { Puff } = {}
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

	local scale = math.clamp(math.sqrt(count), 1, 4)
	puff.Chips:Emit(math.floor(7 * scale))
	if not glassy and not metal then
		puff.Dust:Emit(math.floor((if wood then 3 else 6) * scale))
	end
end

local function hitSound(material: Enum.Material): string
	if material == Enum.Material.Wood or material == Enum.Material.WoodPlanks or material == Enum.Material.Grass then
		return "WoodHit"
	elseif material == Enum.Material.Glass then
		return "GlassBreak"
	elseif
		material == Enum.Material.Metal
		or material == Enum.Material.DiamondPlate
		or material == Enum.Material.CorrodedMetal
	then
		return "MetalHit"
	end
	return "StoneHit"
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

function VFXController.Tracer(from: Vector3, to: Vector3, color: Color3)
	local offset = to - from
	if offset.Magnitude < 1 then
		return
	end
	local streak =
		effectPart(Vector3.new(0.2, 0.2, offset.Magnitude), CFrame.lookAt(from:Lerp(to, 0.5), to), color, 0.35)
	TweenService
		:Create(streak, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.05, 0.05, offset.Magnitude) })
		:Play()
	local shot = effectPart(Vector3.one * 0.9, CFrame.new(from), color, 0)
	shot.Shape = Enum.PartType.Ball
	TweenService:Create(shot, TweenInfo.new(0.12, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) }):Play()
	task.delay(0.13, function()
		shot:Destroy()
	end)
	task.delay(0.3, function()
		streak:Destroy()
	end)
end

local function explosion(position: Vector3, color: Color3, radius: number)
	local wave = effectPart(Vector3.one * 2, CFrame.new(position), color, 0.3)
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

	burst(position, color, Enum.Material.Metal, 16)
	burst(position, Color3.fromRGB(80, 70, 65), Enum.Material.Slate, 16)
	SoundController.Play("Explosion", position)

	local camera = workspace.CurrentCamera
	if camera then
		local closeness = 1 - (camera.CFrame.Position - position).Magnitude / SHAKE_RANGE
		if closeness > 0 then
			VFXController.Shake(0.9 * closeness, 0.45)
		end
	end
end

-- The FX event does not say who attacked, so use the nearest other player holding that weapon
local function otherShooter(weaponId: string, hitPosition: Vector3): Vector3?
	local best: Vector3? = nil
	local bestDistance = Constants.Combat.LauncherReach + Constants.Combat.LauncherServerSlack
	for _, other in Players:GetPlayers() do
		local character = other ~= Players.LocalPlayer and other.Character
		local tool = character and character:FindFirstChildOfClass("Tool")
		local handle = tool and tool:FindFirstChild("Handle")
		if tool and handle and handle:IsA("BasePart") and tool:GetAttribute("WeaponId") == weaponId then
			local distance = (handle.Position - hitPosition).Magnitude
			if distance < bestDistance then
				best, bestDistance = handle.Position, distance
			end
		end
	end
	return best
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

local function onDestructionFx(events: { Types.DestructionFxEvent }, hitPosition: Vector3, weaponId: string)
	local played: { [string]: boolean } = {}
	for _, event in events do
		burst(event.Position, event.Color, event.Material, event.Count)
		local sound = hitSound(event.Material)
		if not played[sound] then
			played[sound] = true
			SoundController.Play(sound, event.Position)
		end
	end

	local weapon = WeaponData[weaponId]
	if weapon and weapon.AimMode == "Mouse" then
		local color = weapon.ModelColor or Color3.fromRGB(255, 140, 40)
		if weaponId == "dynamite_launcher" then
			color = Color3.fromRGB(255, 140, 40)
		end
		explosion(hitPosition, color, weapon.Radius)
		-- Our own tracer is drawn when we fire, so only draw other players' here
		local from = otherShooter(weaponId, hitPosition)
		if from then
			VFXController.Tracer(from, hitPosition, color)
		end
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
