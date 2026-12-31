--!strict
-- Draws the wrecking crews of everyone in the server from what WorkerService sends: walking, working and idling,
-- names, chatter, quiet strikes and the employer's "+$". Nothing here decides anything.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local WorkerData = require(Shared:WaitForChild("WorkerData"))
local CrewRig = require(script.Parent.CrewRig)
local SoundController = require(script.Parent.SoundController)
local Strikes = require(script.Parent.Strikes)

-- Distances from the camera
local BUILD_DISTANCE = 200
local DROP_DISTANCE = 230
local SMOOTH_DISTANCE = 90 -- further than this, posed less often
local FAR_EVERY = 4 -- frames
local NAME_DISTANCE = 45
local HEAR_DISTANCE = 55
local SOUND_GAP = 0.2 -- between any two crew strikes

local CHAT_MIN, CHAT_MAX = 14, 40
local CHAT_SECONDS = 3.5
local MAX_BUBBLES = 3
local MAX_PAY_TEXTS = 8
local SNAP_DISTANCE = 15 -- a correction bigger than this jumps instead of sliding

local LINES: { [string]: { string } } = {
	peasant = {
		"I never liked that wall anyway.",
		"Is it lunch yet?",
		"My cudgel's called Susan.",
		"Sorry, Mrs Miller!",
		"Beats mucking out pigs.",
	},
	stonemason = {
		"I built that. Badly.",
		"Tap it just there...",
		"That was never level.",
		"Measure once, smash twice.",
	},
	blacksmith = {
		"Hammer time.",
		"Hot work, this.",
		"Call that a nail?",
		"I shoe horses on Tuesdays.",
	},
	sapper = {
		"Hee hee! Fire in the hole!",
		"Cover your ears!",
		"One lump or two?",
		"I still have both eyebrows. Mostly.",
	},
	ogre = {
		"OGRE HELPING!",
		"House go bye-bye.",
		"Ogre want pie.",
		"Oops. Ogre sneezed.",
	},
}

type Crew = {
	Key: number,
	Owner: number,
	Id: string,
	Level: number,
	Mode: string,
	Points: { Vector3 },
	Since: number,
	Speed: number,
	Face: Vector3?,
	Position: Vector3, -- as drawn
	Drift: Vector3, -- how far the drawing still is from where the server says
	Heading: Vector3,
	Stride: number,
	Phase: number, -- of the work swing
	NextChat: number,
	Rig: CrewRig.Rig?,
	Label: TextLabel?,
	Bubble: BillboardGui?,
	Pot: BasePart?,
}

local CrewController = {}

local crews: { [number]: Crew } = {}
local folder: Folder
local frame = 0
local bubbles = 0
local payTexts = 0
local lastSound = 0

local function billboard(parent: Instance, width: number, height: number, lift: number, reach: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width, height)
	gui.StudsOffsetWorldSpace = Vector3.new(0, lift, 0)
	gui.MaxDistance = reach
	gui.LightInfluence = 0
	gui.Parent = parent
	return gui
end

local function textLabel(parent: Instance, text: string, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

local function nameText(crew: Crew): string
	local info = WorkerData.Workers[crew.Id]
	local employer = Players:GetPlayerByUserId(crew.Owner)
	local whose = if employer then employer.DisplayName .. "'s crew" else "Crew"
	return string.format("%s  Lv %d\n%s", info.Name, crew.Level, whose)
end

local function build(crew: Crew)
	local rig = CrewRig.Build(crew.Id, WorkerData.Workers[crew.Id].Scale)
	local gui = billboard(rig.Head, 160, 34, 1.6 * rig.Scale, NAME_DISTANCE)
	crew.Label = textLabel(gui, nameText(crew), 13)
	rig.Model.Parent = folder
	crew.Rig = rig
end

local function hush(crew: Crew)
	local bubble = crew.Bubble
	if bubble then
		crew.Bubble = nil
		bubbles -= 1
		bubble:Destroy()
	end
end

local function unbuild(crew: Crew)
	hush(crew)
	if crew.Pot then
		crew.Pot:Destroy()
		crew.Pot = nil
	end
	if crew.Rig then
		crew.Rig.Model:Destroy()
		crew.Rig = nil
		crew.Label = nil
	end
end

local function chat(crew: Crew, rig: CrewRig.Rig)
	local lines = LINES[crew.Id]
	if not lines or bubbles >= MAX_BUBBLES then
		return
	end
	local gui = billboard(rig.Head, 170, 40, 3.4 * rig.Scale, NAME_DISTANCE)
	local label = textLabel(gui, lines[math.random(#lines)], 13)
	label.BackgroundTransparency = 0.1
	label.BackgroundColor3 = Color3.fromRGB(250, 245, 230)
	label.TextColor3 = Color3.fromRGB(45, 35, 25)
	label.TextStrokeTransparency = 1
	local corner = Instance.new("UICorner")
	corner.Parent = label
	crew.Bubble = gui
	bubbles += 1
	task.delay(CHAT_SECONDS, function()
		if crew.Bubble == gui then
			hush(crew)
		end
	end)
end

-- "+$12" floating up from the helper who earned it
local function showPay(crew: Crew, amount: number)
	if payTexts >= MAX_PAY_TEXTS then
		return
	end
	payTexts += 1
	local height = 6 * WorkerData.Workers[crew.Id].Scale
	local attachment = Instance.new("Attachment")
	attachment.Position = crew.Position + Vector3.new(0, height, 0)
	attachment.Parent = workspace.Terrain
	local gui = billboard(attachment, 90, 26, 0, 120)
	gui.AlwaysOnTop = true
	local label = textLabel(gui, "+$" .. tostring(math.floor(amount)), 18)
	label.TextColor3 = Color3.fromRGB(255, 214, 90)
	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.15, function()
		payTexts -= 1
		attachment:Destroy()
	end)
end

-- Heard only close by, and quieter than a player's strike
local function strikeSound(crew: Crew, distance: number)
	local face = crew.Face
	local now = os.clock()
	if not face or distance > HEAR_DISTANCE or now - lastSound < SOUND_GAP then
		return
	end
	lastSound = now
	local style = WorkerData.Workers[crew.Id].Style
	local name = "Explosion"
	local volume, pitch = 0.25, 1.4
	if style ~= "Throw" then
		local touched = Strikes.FindTarget(face, 1)
		name = if touched then "Strike" .. Strikes.FamilyOf(touched.Material) else "StrikeSoft"
		volume, pitch = 0.35, 1
		if style == "Smash" then
			volume, pitch = 0.65, 0.65
		end
	end
	SoundController.Play(name, face, { Source = "crew" .. tostring(crew.Key), Volume = volume, Pitch = pitch })
end

-- Where the server has the helper now, and which way they are going
local function serverPlace(crew: Crew, time: number): (Vector3, Vector3?)
	local points = crew.Points
	if crew.Mode ~= "walk" then
		return points[1], nil
	end
	local left = math.max(0, time - crew.Since) * crew.Speed
	for index = 2, #points do
		local step = points[index] - points[index - 1]
		local length = step.Magnitude
		if left < length then
			return points[index - 1] + step.Unit * left, step
		end
		left -= length
	end
	return points[#points], nil
end

-- Eases between keyframes { phase, value }
local function track(keys: { { number } }, phase: number): number
	for index = 2, #keys do
		local from, to = keys[index - 1], keys[index]
		if phase <= to[1] then
			local alpha = (phase - from[1]) / (to[1] - from[1])
			return from[2] + (to[2] - from[2]) * alpha * alpha * (3 - 2 * alpha)
		end
	end
	return keys[#keys][2]
end

-- The blow lands at phase 0
local SWING_ARM = { { 0, 0.8 }, { 0.15, 0.9 }, { 0.4, 0.4 }, { 0.6, 0.5 }, { 0.88, 3.1 }, { 1, 0.8 } }
local SWING_LEAN = { { 0, 0.35 }, { 0.2, 0.3 }, { 0.45, 0 }, { 0.88, -0.15 }, { 1, 0.35 } }
local SMASH_ARM = { { 0, 0.7 }, { 0.2, 0.7 }, { 0.5, 0.3 }, { 0.85, 3.0 }, { 0.93, 3.1 }, { 1, 0.7 } }
-- The pot leaves the hand at RELEASE and lands at phase 0
local RELEASE = 0.7
local THROW_ARM = { { 0, 0.3 }, { 0.45, 0.3 }, { 0.62, -1.1 }, { RELEASE, 2.2 }, { 0.82, 1.6 }, { 1, 0.3 } }

local function posed(crew: Crew, moving: boolean, time: number): CrewRig.Pose
	local pose = { ArmL = 0, ArmR = 0.25, LegL = 0, LegR = 0, Lean = 0, Bob = 0 }
	if moving then
		local swing = math.sin(crew.Stride) * 0.7
		pose.LegL, pose.LegR = swing, -swing
		pose.ArmL, pose.ArmR = -swing * 0.8, 0.25 + swing * 0.5
		pose.Bob = math.abs(math.cos(crew.Stride)) * 0.15
	elseif crew.Mode == "work" then
		local style = WorkerData.Workers[crew.Id].Style
		local phase = crew.Phase
		if style == "Throw" then
			pose.ArmR = track(THROW_ARM, phase)
			pose.ArmL = 0.5
		elseif style == "Smash" then
			pose.ArmR = track(SMASH_ARM, phase)
			pose.ArmL = pose.ArmR
			pose.Lean = track(SWING_LEAN, phase) * 1.4
		else
			pose.ArmR = track(SWING_ARM, phase)
			pose.ArmL = pose.ArmR * 0.7
			pose.Lean = track(SWING_LEAN, phase)
		end
		pose.LegL, pose.LegR = 0.25, -0.25
	else
		local breath = math.sin(time * 2 + crew.Key)
		pose.ArmL = breath * 0.06
		pose.ArmR = 0.25 - breath * 0.06
		pose.Bob = breath * 0.04
	end
	return pose
end

-- The sapper's powder pot in the air
local function flyPot(crew: Crew, rig: CrewRig.Rig)
	local face = crew.Face
	local flying = crew.Mode == "work" and face ~= nil and crew.Phase > RELEASE
	local pot = crew.Pot
	if not flying then
		if pot then
			pot.Parent = nil
		end
		return
	end
	if not pot then
		local made = Instance.new("Part")
		made.Shape = Enum.PartType.Ball
		made.Size = Vector3.one * 0.85
		made.Color = Color3.fromRGB(60, 45, 40)
		made.Anchored = true
		made.CanCollide = false
		made.CanQuery = false
		made.CanTouch = false
		made.CastShadow = false
		local spark = Instance.new("PointLight")
		spark.Color = Color3.fromRGB(255, 170, 60)
		spark.Range = 6
		spark.Parent = made
		crew.Pot = made
		pot = made
	end
	local alpha = (crew.Phase - RELEASE) / (1 - RELEASE)
	local from = crew.Position + Vector3.new(0, 4.5 * rig.Scale, 0)
	local arc = Vector3.new(0, math.sin(alpha * math.pi) * 3, 0);
	(pot :: BasePart).Position = from:Lerp(face :: Vector3, alpha) + arc;
	(pot :: BasePart).Parent = folder
end

local function update(crew: Crew, delta: number, time: number, parts: { BasePart }, frames: { CFrame })
	local target, going = serverPlace(crew, time)
	crew.Drift *= math.exp(-6 * delta)
	crew.Position = target + crew.Drift

	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local distance = (camera.CFrame.Position - crew.Position).Magnitude
	if distance > DROP_DISTANCE then
		unbuild(crew)
		return
	end
	local fresh = not crew.Rig and distance < BUILD_DISTANCE
	if fresh then
		build(crew)
	end
	local rig = crew.Rig
	if not rig then
		return
	end

	-- The swing wraps to 0 as the blow lands
	if crew.Mode == "work" then
		local phase = ((time - crew.Since) / WorkerData.Workers[crew.Id].Cooldown) % 1
		if time >= crew.Since - 0.1 and phase < crew.Phase - 0.5 then
			strikeSound(crew, distance)
		end
		crew.Phase = phase
	end

	local face = crew.Face
	local heading = going or (face and face - crew.Position)
	if heading then
		local level = Vector3.new(heading.X, 0, heading.Z)
		if level.Magnitude > 0.05 then
			local turned = crew.Heading:Lerp(level.Unit, math.min(1, delta * 10))
			crew.Heading = if turned.Magnitude > 0.05 then turned.Unit else level.Unit
		end
	end
	if going then
		crew.Stride += delta * crew.Speed * 0.9 / rig.Scale
	elseif os.clock() >= crew.NextChat then
		crew.NextChat = os.clock() + math.random(CHAT_MIN, CHAT_MAX)
		if distance < NAME_DISTANCE then
			chat(crew, rig)
		end
	end

	if fresh or distance < SMOOTH_DISTANCE or (frame + crew.Key) % FAR_EVERY == 0 then
		local root = CFrame.lookAt(crew.Position, crew.Position + crew.Heading)
		CrewRig.Pose(rig, root, posed(crew, going ~= nil, time), parts, frames)
	end
	if WorkerData.Workers[crew.Id].Style == "Throw" then
		flyPot(crew, rig)
	end
end

local function render(delta: number)
	frame += 1
	local time = workspace:GetServerTimeNow()
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for _, crew in crews do
		update(crew, delta, time, parts, frames)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function remove(key: number)
	local crew = crews[key]
	if crew then
		unbuild(crew)
		crews[key] = nil
	end
end

local function apply(record: any)
	local key: number = record.Key
	if record.Gone then
		remove(key)
		return
	end
	local crew = crews[key]
	if record.Paid then
		if crew then
			showPay(crew, record.Paid)
		end
		return
	end
	if not WorkerData.Workers[record.Worker] then
		return
	end
	if not crew then
		local made: Crew = {
			Key = key,
			Owner = record.Owner,
			Id = record.Worker,
			Level = record.Level,
			Mode = "idle",
			Points = record.Points,
			Since = 0,
			Speed = WorkerData.WalkSpeed,
			Face = nil,
			Position = record.Points[1],
			Drift = Vector3.zero,
			Heading = Vector3.new(0, 0, 1),
			Stride = 0,
			Phase = 0.5,
			NextChat = os.clock() + math.random(2, CHAT_MAX),
			Rig = nil,
			Label = nil,
			Bubble = nil,
			Pot = nil,
		}
		crews[key] = made
		crew = made
	end
	local known = crew :: Crew
	if known.Mode ~= record.Mode then
		known.Phase = 0.5
		if known.Pot then
			known.Pot.Parent = nil
		end
	end
	known.Level = record.Level
	known.Mode = record.Mode
	known.Points = record.Points
	known.Since = record.Since
	known.Speed = record.Speed
	known.Face = record.Face
	-- Slide from where it is drawn to where the server now says
	local drift = known.Position - (serverPlace(known, workspace:GetServerTimeNow()))
	known.Drift = if drift.Magnitude < SNAP_DISTANCE then drift else Vector3.zero
	if known.Label then
		known.Label.Text = nameText(known)
	end
end

function CrewController.Init()
	local made = Instance.new("Folder")
	made.Name = "WreckingCrew"
	made.Parent = workspace
	folder = made

	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.CrewChanged) :: RemoteEvent
		remote.OnClientEvent:Connect(function(records: { any })
			for _, record in records do
				apply(record)
			end
		end)
	end)
	RunService.RenderStepped:Connect(render)
end

return CrewController
