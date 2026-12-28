--!strict
-- Sky, post effects, a 14 minute day and night cycle, lantern lights and the water loop. All client side.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local SoundController = require(script.Parent.SoundController)

local CYCLE_SECONDS = 840
local UPDATE_SECONDS = 0.25
local MAX_LANTERNS = 48
local LAMPS_LIT = 0.4 -- how dark it gets before the lamps come on, from 0 to 1
local WATER_HEARING = 56
local WATER_FULL = 16
local WATER_BOTTOM_Y = -8 -- the river and lake surfaces are at y = -2
local WATER_TOP_Y = 0

-- Share of the cycle, then the ClockTime reached at its end. Night runs past 24 and wraps.
local PHASES = {
	{ Until = 0.72, From = 7, To = 17.5 }, -- day
	{ Until = 0.82, From = 17.5, To = 19.5 }, -- dusk
	{ Until = 0.93, From = 19.5, To = 29 }, -- night
	{ Until = 1, From = 29, To = 31 }, -- dawn
}

local AmbienceController = {}

type Lantern = { Part: BasePart, Light: PointLight }
local lanterns: { Lantern } = {}

-- Glass lamps, which glow only while they are lit. Braziers and the hill beacon are fires and burn all day.
local LAMP_NAMES = { Lantern = true, StationLamp = true }
local lamps: { BasePart } = {}

local function effect<T>(className: string, name: string, parent: Instance): T
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return (existing :: any) :: T
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = parent
	return (created :: any) :: T
end

local function clockTimeAt(serverTime: number): number
	local t = (serverTime % CYCLE_SECONDS) / CYCLE_SECONDS
	local start = 0
	for _, phase in PHASES do
		if t <= phase.Until then
			local alpha = (t - start) / (phase.Until - start)
			return (phase.From + (phase.To - phase.From) * alpha) % 24
		end
		start = phase.Until
	end
	return 12
end

-- 0 in full daylight, 1 in the dead of night
local function nightAmount(clock: number): number
	if clock >= 7 and clock <= 17 then
		return 0
	elseif clock > 17 and clock < 19.5 then
		return (clock - 17) / 2.5
	elseif clock > 5 and clock < 7 then
		return (7 - clock) / 2
	end
	return 1
end

local function addLamp(instance: Instance)
	if LAMP_NAMES[instance.Name] and instance:IsA("BasePart") then
		table.insert(lamps, instance)
	end
end

local function addLantern(instance: Instance)
	if #lanterns >= MAX_LANTERNS or not string.find(instance.Name, "Lantern", 1, true) then
		return
	end
	-- Parts only: a "...Lantern" model would light its iron post and use up the cap
	if not instance:IsA("BasePart") or instance:FindFirstChild("LanternGlow") then
		return
	end
	local part: BasePart = instance
	local debris = workspace:FindFirstChild("DestructionDebris")
	if debris and part:IsDescendantOf(debris) then
		return
	end
	local light = Instance.new("PointLight")
	light.Name = "LanternGlow"
	light.Color = Color3.fromRGB(255, 180, 90)
	light.Range = 18
	light.Brightness = 1.6
	light.Enabled = false
	light.Parent = part
	table.insert(lanterns, { Part = part, Light = light })
end

-- 1 beside the river or lake, fading to 0 at WATER_HEARING studs, from the terrain water around the player
local function waterLevel(): number
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return 0
	end
	local position = root.Position
	local reach = Vector3.new(WATER_HEARING, 0, WATER_HEARING)
	local region = Region3.new(
		Vector3.new(position.X, WATER_BOTTOM_Y, position.Z) - reach,
		Vector3.new(position.X, WATER_TOP_Y, position.Z) + reach
	):ExpandToGrid(4)
	local materials = workspace.Terrain:ReadVoxels(region, 4)
	local corner = region.CFrame.Position - region.Size / 2
	local nearest = WATER_HEARING
	for x, plane in ipairs(materials) do -- ReadVoxels also returns a Size field
		for _, row in plane do
			for z, material in row do
				if material == Enum.Material.Water then
					local dx = corner.X + x * 4 - 2 - position.X
					local dz = corner.Z + z * 4 - 2 - position.Z
					nearest = math.min(nearest, math.sqrt(dx * dx + dz * dz))
				end
			end
		end
	end
	return math.clamp((WATER_HEARING - nearest) / (WATER_HEARING - WATER_FULL), 0, 1)
end

function AmbienceController.Init()
	local atmosphere: Atmosphere = effect("Atmosphere", "GameAtmosphere", Lighting)
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.2
	atmosphere.Haze = 1.2
	atmosphere.Glare = 0.2

	local bloom: BloomEffect = effect("BloomEffect", "GameBloom", Lighting)
	bloom.Intensity = 0.5
	bloom.Size = 20
	bloom.Threshold = 1.4

	local grade: ColorCorrectionEffect = effect("ColorCorrectionEffect", "GameColor", Lighting)
	grade.Contrast = 0.06
	grade.Saturation = 0.1

	local rays: SunRaysEffect = effect("SunRaysEffect", "GameSunRays", Lighting)
	rays.Intensity = 0.08
	rays.Spread = 0.7

	-- Night keeps its blue cast, but stays light enough to see the ground
	local dayAmbient = Lighting.Ambient
	local nightAmbient = Color3.fromRGB(92, 100, 132)

	local clouds: Clouds = effect("Clouds", "GameClouds", workspace.Terrain)
	clouds.Cover = 0.55
	clouds.Density = 0.6

	workspace.DescendantAdded:Connect(function(descendant)
		addLamp(descendant)
		addLantern(descendant)
	end)
	task.spawn(function()
		for index, descendant in workspace:GetDescendants() do
			addLamp(descendant)
			addLantern(descendant)
			if index % 2000 == 0 then
				task.wait()
			end
		end
	end)

	task.spawn(function()
		while true do
			local clock = clockTimeAt(workspace:GetServerTimeNow())
			local night = nightAmount(clock)
			Lighting.ClockTime = clock
			Lighting.Brightness = 2.4 - 0.7 * night
			Lighting.Ambient = dayAmbient:Lerp(nightAmbient, night)
			Lighting.OutdoorAmbient = Color3.fromRGB(135, 130, 125):Lerp(Color3.fromRGB(115, 126, 164), night)
			grade.Brightness = 0.03 * night
			atmosphere.Color = Color3.fromRGB(200, 205, 215):Lerp(Color3.fromRGB(65, 75, 110), night)
			atmosphere.Decay = Color3.fromRGB(150, 130, 110):Lerp(Color3.fromRGB(30, 35, 60), night)
			grade.TintColor = Color3.fromRGB(255, 248, 236):Lerp(Color3.fromRGB(205, 215, 255), night)

			local lampMaterial = if night > LAMPS_LIT then Enum.Material.Neon else Enum.Material.Glass
			for index = #lamps, 1, -1 do
				local lamp = lamps[index]
				if not lamp:IsDescendantOf(workspace) then
					table.remove(lamps, index)
				elseif lamp.Material ~= lampMaterial then
					lamp.Material = lampMaterial
				end
			end

			for index = #lanterns, 1, -1 do
				local lantern = lanterns[index]
				if not lantern.Part:IsDescendantOf(workspace) then
					lantern.Light:Destroy()
					table.remove(lanterns, index)
				else
					lantern.Light.Enabled = night > LAMPS_LIT and lantern.Part.Transparency < 1
				end
			end

			SoundController.SetLoop("Water", waterLevel())
			task.wait(UPDATE_SECONDS)
		end
	end)
end

return AmbienceController
