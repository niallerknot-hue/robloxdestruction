--!strict
-- What every client sees of the balloon's weapons: each one falling, then its thud or explosion. The parts that break
-- are shown by VFXController from PlayDestructionFX, which adds no impact of its own for these weapon ids.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local Constants = require(Shared:WaitForChild("Constants"))
local DropPath = require(Shared:WaitForChild("DropPath"))
local Types = require(Shared:WaitForChild("Types"))
local SoundController = require(script.Parent.SoundController)
local VFXController = require(script.Parent.VFXController)

local MAX_DROPS = 12
local MAX_FIRES = 4
local FIRE_SECONDS = 2.5
-- DropPath gives up after this long, so a flight this long met nothing
local NO_HIT_SECONDS = 4.999
local MAX_FLIGHT_SECONDS = 6

local STONE = Color3.fromRGB(112, 104, 94)
local WOOD = Color3.fromRGB(128, 88, 50)
local IRON = Color3.fromRGB(52, 54, 60)
local BRASS = Color3.fromRGB(196, 154, 70)
local FLAME = Color3.fromRGB(255, 130, 40)
local BLAST = Color3.fromRGB(255, 150, 50)

type Piece = { Part: Part, Offset: CFrame }
type Drop = {
	Model: Model,
	Pieces: { Piece },
	Origin: Vector3,
	Velocity: Vector3,
	Impact: Vector3,
	Started: number,
	Flight: number,
	Spin: number, -- radians a second
	Weapon: number,
	Pilot: number,
}

local BalloonWeaponEffects = {}

local drops: { Drop } = {}
local folder: Folder? = nil
local fires = 0

local function dropFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "BalloonDrops"
	created.Parent = workspace
	folder = created
	return created
end

local function inert(): Part
	local part = Instance.new("Part")
	part.Name = "Drop"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

local function piece(
	model: Model,
	pieces: { Piece },
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = inert()
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.Color = color
	part.Material = material
	part.Parent = model
	table.insert(pieces, { Part = part, Offset = offset })
	return part
end

local function addTrail(part: BasePart, halfWidth: number, color: Color3, lifetime: number)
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
	trail.Lifetime = lifetime
	trail.FaceCamera = true
	trail.Parent = part
end

local function addFire(part: BasePart, size: number)
	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = 8
	fire.Parent = part
end

-- A barrel lies along X, as cylinders do, with a band near each end
local function barrel(model: Model, pieces: { Piece }, length: number, width: number, bands: Color3): Part
	local shape = Enum.PartType.Cylinder
	local size = Vector3.new(length, width, width)
	local body = piece(model, pieces, size, CFrame.identity, WOOD, Enum.Material.Wood, shape)
	for _, side in { -0.3, 0.3 } do
		local band = Vector3.new(0.3, width + 0.2, width + 0.2)
		piece(model, pieces, band, CFrame.new(length * side, 0, 0), bands, Enum.Material.Metal, shape)
	end
	return body
end

-- An iron ball with a neck and a lit fuse
local function bomb(model: Model, pieces: { Piece }, width: number): Part
	local ball = Enum.PartType.Ball
	local body = piece(model, pieces, Vector3.one * width, CFrame.identity, IRON, Enum.Material.Metal, ball)
	local neck = Vector3.new(width * 0.3, 0.5, width * 0.3)
	piece(model, pieces, neck, CFrame.new(0, width / 2, 0), IRON, Enum.Material.Metal)
	local fuse = CFrame.new(0, width / 2 + 0.7, 0)
	local spark = piece(model, pieces, Vector3.one * 0.6, fuse, BLAST, Enum.Material.Neon, ball)
	addTrail(spark, 0.25, Color3.fromRGB(255, 200, 90), 0.3)
	return body
end

-- The parts of each weapon, and how fast it tumbles
local function build(weapon: number): (Model, { Piece }, number)
	local model = Instance.new("Model")
	model.Name = "BalloonDrop"
	local pieces: { Piece } = {}
	local id = BalloonData.Weapons[weapon].Id
	local spin = 3
	if id == "balloon_rocks" then
		spin = 5
		local spots = {
			Vector3.new(0, 0, 0),
			Vector3.new(1.6, 0.7, 0.4),
			Vector3.new(-1.4, 0.3, 0.9),
			Vector3.new(0.3, -1.1, -1.5),
			Vector3.new(-0.6, 1.4, -0.7),
		}
		for index, spot in spots do
			local size = Vector3.new(1.2, 0.9, 1) * (1 + (index % 3) * 0.2)
			local turned = CFrame.new(spot) * CFrame.Angles(index, index * 2, index * 3)
			piece(model, pieces, size, turned, STONE, Enum.Material.Slate)
		end
	elseif id == "balloon_boulder" then
		local ball = Enum.PartType.Ball
		local stone = piece(model, pieces, Vector3.one * 4, CFrame.identity, STONE, Enum.Material.Slate, ball)
		-- A lump, so the tumbling can be seen
		piece(model, pieces, Vector3.one * 2.2, CFrame.new(1, 0.7, 0.5), STONE, Enum.Material.Slate)
		addTrail(stone, 1.2, Color3.fromRGB(190, 178, 160), 0.3)
	elseif id == "balloon_keg" then
		barrel(model, pieces, 3.2, 2.6, BRASS)
	elseif id == "balloon_fire" then
		local body = barrel(model, pieces, 3.6, 2.8, IRON)
		addFire(body, 5)
		addTrail(body, 1, FLAME, 0.4)
	elseif id == "balloon_bomb" then
		spin = 1.5
		bomb(model, pieces, 3.4)
	else
		spin = 1.2
		local body = bomb(model, pieces, 5)
		for _, turn in { 0, math.pi / 2 } do
			local band = Vector3.new(0.4, 5.15, 5.15)
			piece(model, pieces, band, CFrame.Angles(0, turn, 0), BRASS, Enum.Material.Metal, Enum.PartType.Cylinder)
		end
		addTrail(body, 1.5, Color3.fromRGB(90, 85, 80), 0.5)
	end
	model.Parent = dropFolder()
	return model, pieces, spin
end

-- Flames left where the fire barrel broke
local function burn(position: Vector3)
	if fires >= MAX_FIRES then
		return
	end
	fires += 1
	local model = Instance.new("Model")
	model.Name = "BalloonFire"
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3
		local part = inert()
		part.Transparency = 1
		part.Size = Vector3.one
		part.Position = position + Vector3.new(math.cos(angle) * 4, 0.5, math.sin(angle) * 4)
		addFire(part, 9)
		part.Parent = model
	end
	model.Parent = dropFolder()
	task.delay(FIRE_SECONDS, function()
		fires -= 1
		model:Destroy()
	end)
end

local function land(position: Vector3, weapon: number, pilot: number)
	local info = BalloonData.Weapons[weapon]
	local radius = info.Radius
	if info.Id == "balloon_rocks" or info.Id == "balloon_boulder" then
		VFXController.Impact(position, radius, info.Id == "balloon_boulder", "SiegeImpactStone", pilot)
		return
	end
	-- Louder and deeper the bigger the blast
	local volume = math.clamp(radius / 16, 0.7, 1.4)
	local pitch = math.clamp(14 / radius, 0.7, 1.15)
	VFXController.Explosion(position, BLAST, radius, "Explosion", pilot, volume, pitch)
	if radius >= 14 then
		VFXController.Impact(position, radius, true, nil, pilot)
	end
	if info.Id == "balloon_fire" then
		burn(position)
	elseif info.Id == "balloon_thunder" then
		SoundController.Play("BalloonExplodeBoom", position, { Source = tostring(pilot), Volume = 0.4 })
	end
end

local function place(drop: Drop, t: number)
	local turned = CFrame.new(DropPath.At(drop.Origin, drop.Velocity, t))
		* CFrame.Angles(t * drop.Spin, t * drop.Spin * 0.4, t * drop.Spin * 0.7)
	for _, item in drop.Pieces do
		item.Part.CFrame = turned * item.Offset
	end
end

local function step()
	local now = os.clock()
	for index = #drops, 1, -1 do
		local drop = drops[index]
		local t = now - drop.Started
		if t < drop.Flight then
			place(drop, t)
		else
			table.remove(drops, index)
			drop.Model:Destroy()
			if drop.Flight < NO_HIT_SECONDS then
				land(drop.Impact, drop.Weapon, drop.Pilot)
			end
		end
	end
end

local function isFinite(value: any): boolean
	return typeof(value) == "Vector3" and value == value and value.Magnitude < math.huge
end

local function onDropped(payload: Types.BalloonDrop)
	if type(payload) ~= "table" then
		return
	end
	local weapon, pilot, flight = payload.Weapon, payload.Pilot, payload.FlightTime
	if type(weapon) ~= "number" or not BalloonData.Weapons[weapon] or type(pilot) ~= "number" then
		return
	end
	if type(flight) ~= "number" or not (flight > 0 and flight <= MAX_FLIGHT_SECONDS) then
		return
	end
	if not isFinite(payload.Origin) or not isFinite(payload.Velocity) or not isFinite(payload.Impact) then
		return
	end

	SoundController.Play("SwingDemolisher", payload.Origin, { Source = tostring(pilot), Volume = 1.6 })
	if #drops >= MAX_DROPS then
		if flight < NO_HIT_SECONDS then
			task.delay(flight, land, payload.Impact, weapon, pilot)
		end
		return
	end
	local model, pieces, spin = build(weapon)
	local drop: Drop = {
		Model = model,
		Pieces = pieces,
		Origin = payload.Origin,
		Velocity = payload.Velocity,
		Impact = payload.Impact,
		Started = os.clock(),
		Flight = flight,
		Spin = spin,
		Weapon = weapon,
		Pilot = pilot,
	}
	place(drop, 0)
	table.insert(drops, drop)
	-- Travels with the fall; iron bombs whistle higher
	local carrier = pieces[1].Part
	local pitch = if carrier.Material == Enum.Material.Metal then 1.6 else 1
	SoundController.Play("SiegeWhoosh", nil, { Source = tostring(pilot), Parent = carrier :: BasePart, Pitch = pitch })
end

function BalloonWeaponEffects.Init()
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.BalloonWeaponDropped) :: RemoteEvent
		remote.OnClientEvent:Connect(onDropped)
	end)
end

return BalloonWeaponEffects
