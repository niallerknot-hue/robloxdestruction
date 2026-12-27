--!strict
-- The balloon blowing up: flash, layered fireballs, shockwave, embers, sparks, burning scraps and a smoke column.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local SoundController = require(script.Parent.SoundController)
local VFXController = require(script.Parent.VFXController)

local SCRAPS = 18
local SHAKE_RANGE = 600

local BalloonEffects = {}

local random = Random.new()

local function neon(folder: Instance, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Shape = shape
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = folder
	return part
end

local function tween(target: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(target, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), goal):Play()
end

local function emitter(part: BasePart, properties: { [string]: any }): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Enabled = false
	made.Rotation = NumberRange.new(0, 360)
	made.SpreadAngle = Vector2.new(180, 180)
	local settable = made :: any
	for name, value in properties do
		settable[name] = value
	end
	made.Parent = part
	return made
end

local function fireball(folder: Instance, position: Vector3, color: Color3, size: number, delay: number, life: number)
	task.delay(delay, function()
		if not folder.Parent then
			return
		end
		local ball = neon(folder, Enum.PartType.Ball, Vector3.one * size * 0.3, CFrame.new(position), color)
		ball.Transparency = 0.1
		tween(ball, life, { Size = Vector3.one * size, Color = Color3.fromRGB(90, 30, 10) }, Enum.EasingStyle.Quart)
		tween(ball, life, { Transparency = 1 }, Enum.EasingStyle.Cubic)
		Debris:AddItem(ball, life + 0.1)
	end)
end

-- Scraps of the envelope falling and burning
local function scraps(folder: Instance, position: Vector3, colors: { Color3 })
	for index = 1, SCRAPS do
		local color = if #colors > 0 then colors[(index - 1) % #colors + 1] else Color3.fromRGB(190, 50, 40)
		local size = Vector3.new(random:NextNumber(2, 5), 0.3, random:NextNumber(2, 6))
		local velocity = random:NextUnitVector() * random:NextNumber(20, 55) + Vector3.new(0, 15, 0)
		local start = CFrame.new(position + random:NextUnitVector() * 10)
		local scrap = neon(folder, Enum.PartType.Block, size, start, color)
		scrap.Material = Enum.Material.Fabric
		scrap.Anchored = false
		scrap.AssemblyLinearVelocity = velocity
		scrap.AssemblyAngularVelocity = random:NextUnitVector() * 6
		local flame = Instance.new("Fire")
		flame.Size = random:NextNumber(3, 6)
		flame.Heat = 4
		flame.Parent = scrap
		-- Cloth falls slowly
		local drag = Instance.new("VectorForce")
		local anchor = Instance.new("Attachment")
		anchor.Parent = scrap
		drag.Attachment0 = anchor
		drag.RelativeTo = Enum.ActuatorRelativeTo.World
		drag.ApplyAtCenterOfMass = true
		drag.Force = Vector3.new(0, scrap.AssemblyMass * workspace.Gravity * 0.75, 0)
		drag.Parent = scrap
		task.delay(random:NextNumber(2.2, 2.8), function()
			flame.Enabled = false
			tween(scrap, 0.5, { Transparency = 1 })
		end)
		Debris:AddItem(scrap, 3.6)
	end
end

local function sounds(position: Vector3)
	local options = { Source = "balloon", Strike = true }
	SoundController.Play("BalloonExplode", position, options)
	SoundController.Play("BalloonExplodeTear", position, options)
	task.delay(0.18, function()
		SoundController.Play("BalloonExplodeBoom", position, options)
	end)
	task.delay(1.2, function()
		SoundController.Play("BalloonBurning", position)
	end)
end

function BalloonEffects.Explode(position: Vector3, colors: { Color3 })
	local folder = Instance.new("Folder")
	folder.Name = "BalloonBlast"
	folder.Parent = workspace
	Debris:AddItem(folder, 7)
	sounds(position)

	local centre = position -- the server sends the middle of the envelope

	local flash = neon(folder, Enum.PartType.Ball, Vector3.one * 18, CFrame.new(centre), Color3.fromRGB(255, 250, 220))
	tween(flash, 0.25, { Size = Vector3.one * 80, Transparency = 1 })
	Debris:AddItem(flash, 0.3)
	local source = neon(folder, Enum.PartType.Ball, Vector3.one, CFrame.new(centre), Color3.new())
	source.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 80)
	light.Range = 60
	light.Brightness = 12
	light.Parent = source
	tween(light, 2, { Brightness = 0 })

	local camera = workspace.CurrentCamera
	local away = if camera then (camera.CFrame.Position - centre).Magnitude else 0
	local closeness = math.clamp(1 - away / SHAKE_RANGE, 0, 1)
	if closeness > 0 then
		VFXController.Shake(2.2 * closeness, 1.4)
		local glare = Instance.new("ColorCorrectionEffect")
		glare.Brightness = 0.35 * closeness
		glare.TintColor = Color3.fromRGB(255, 225, 190)
		glare.Parent = Lighting
		tween(glare, 0.6, { Brightness = 0, TintColor = Color3.new(1, 1, 1) })
		Debris:AddItem(glare, 0.7)
	end

	fireball(folder, centre, Color3.fromRGB(255, 220, 120), 56, 0, 0.9)
	fireball(folder, centre, Color3.fromRGB(255, 130, 30), 70, 0.08, 1.4)
	for index = 1, 6 do
		local offset = random:NextUnitVector() * random:NextNumber(10, 22)
		local color = if index % 2 == 0 then Color3.fromRGB(255, 90, 20) else Color3.fromRGB(255, 170, 40)
		fireball(folder, centre + offset, color, random:NextNumber(20, 34), 0.1 + index * 0.12, 1.1)
	end

	local ring = neon(
		folder,
		Enum.PartType.Cylinder,
		Vector3.new(1, 12, 12),
		CFrame.new(centre) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 230, 190)
	)
	ring.Transparency = 0.45
	tween(ring, 0.8, { Size = Vector3.new(0.3, 170, 170), Transparency = 1 })
	Debris:AddItem(ring, 0.9)

	local fire = ColorSequence.new(Color3.fromRGB(255, 220, 110), Color3.fromRGB(220, 60, 10))
	local embers = emitter(source, {
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Color = fire,
		LightEmission = 1,
		Lifetime = NumberRange.new(1.5, 3),
		Speed = NumberRange.new(20, 60),
		Drag = 1.5,
		Acceleration = Vector3.new(0, -18, 0),
		Size = NumberSequence.new(2.5, 0),
	})
	embers:Emit(140)
	local sparks = emitter(source, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 170)),
		LightEmission = 1,
		Lifetime = NumberRange.new(0.6, 1.4),
		Speed = NumberRange.new(60, 120),
		Drag = 3,
		Acceleration = Vector3.new(0, -50, 0),
		Size = NumberSequence.new(1.4, 0),
	})
	sparks:Emit(120)

	local smoke = emitter(source, {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(70, 60, 55), Color3.fromRGB(35, 33, 32)),
		Lifetime = NumberRange.new(2.2, 3.4),
		Speed = NumberRange.new(6, 18),
		SpreadAngle = Vector2.new(35, 35),
		Drag = 0.6,
		Acceleration = Vector3.new(0, 7, 0),
		Size = NumberSequence.new(9, 26),
		Transparency = NumberSequence.new(0.25, 1),
		Rate = 26,
	})
	smoke.Enabled = true
	task.delay(1.8, function()
		smoke.Enabled = false
	end)

	scraps(folder, centre, colors)
end

return BalloonEffects
