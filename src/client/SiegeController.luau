--!strict
-- Sitting on a siege engine: aiming, the landing ring, firing, the touch button and the camera.
-- Driving stays with Roblox's own VehicleSeat controls, so W/A/S/D and the thumbstick are never taken.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local SiegeEffects = require(script.Parent.SiegeEffects)
local SiegeState = require(script.Parent.SiegeState)
local SoundController = require(script.Parent.SoundController)
local VehicleCamera = require(script.Parent.VehicleCamera)
local Panel = require(script.Parent.UI.Panel)
local Theme = require(script.Parent.UI.Theme)
local Toasts = require(script.Parent.UI.Toasts)

local FIRE_ACTION = "SiegeFire"
local AIM_INTERVAL = 0.05
local ARC_STEP = 0.06
local ARC_SECONDS = 8
local RELOAD_MARGIN = 0.05 -- so a shot is never a hair early on the server
local RETICLE_HEIGHT = 0.35 -- share of the screen height that touch and gamepad aim through
local RING_SEGMENTS = 32
local ZOOM = { battering_ram = 24, ballista = 28, catapult = 34, trebuchet = 48 }

local SiegeController = {}

local player = Players.LocalPlayer

type Aim = { Target: Vector3, Landing: Vector3, Normal: Vector3, TooClose: boolean, InRange: boolean }
type Pointer = "Mouse" | "Touch" | "Gamepad"

local pointer: Pointer = "Mouse"
local tapTarget: Vector3? = nil
local lastShot = 0
local mouseHeld = false
local triggerHeld = false
local buttonHeld: InputObject? = nil

local fireRemote: RemoteEvent? = nil
local screen: ScreenGui
local fireButton: TextButton
local reticle: Frame
local marker: Folder -- the landing ring and its centre dot, on this client only
local ringParts: { BasePart } = {}
local dot: Part
local loop: RBXScriptConnection? = nil
local lastAim = 0
local lastPosition = Vector3.zero
local movedAt = -math.huge

-- Where the muzzle sits relative to each engine's pivot, read while its arm is at rest
local muzzles: { [Model]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any

local function engineOf(seat: BasePart): Model?
	local model = seat:FindFirstAncestorOfClass("Model")
	while model and model:GetAttribute("SiegeEngineId") == nil do
		model = model:FindFirstAncestorOfClass("Model")
	end
	return model
end

local function ownSeat(): SiegeState.Seated?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local seat = humanoid.SeatPart
	if not seat or not seat:GetAttribute("SiegeSeat") then
		return nil
	end
	local model = engineOf(seat)
	if not model or model:GetAttribute("OwnerUserId") ~= player.UserId then
		return nil
	end
	local id = model:GetAttribute("SiegeEngineId")
	if typeof(id) ~= "string" or not SiegeData.Engines[id] then
		return nil
	end
	return { Id = id, Model = model, Seat = seat }
end

local function muzzlePosition(model: Model): Vector3
	local pivot = model:GetPivot()
	local relative = muzzles[model]
	local muzzle = model:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("Attachment") and (not relative or not SiegeEffects.IsAnimating(model)) then
		local measured = pivot:PointToObjectSpace(muzzle.WorldPosition)
		muzzles[model] = measured
		relative = measured
	end
	return pivot:PointToWorldSpace(relative or Vector3.new(0, 8, 0))
end

local function raycastParams(): RaycastParams
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local debris = workspace:FindFirstChild("DestructionDebris")
	if debris then
		table.insert(ignore, debris)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true -- same rule as the server
	return params
end

-- Launch velocity from origin to target. High or low arc; out of reach gives the throw that gets nearest.
local function solve(origin: Vector3, target: Vector3, speed: number, high: boolean): Vector3
	local offset = target - origin
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local x = math.max(flat.Magnitude, 0.1)
	local direction = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(0, 0, -1)
	local gravity = Constants.Siege.Gravity
	local squared = speed * speed
	local discriminant = squared * squared - gravity * (gravity * x * x + 2 * offset.Y * squared)
	local root = if discriminant > 0 then math.sqrt(discriminant) else 0
	local angle = math.atan((squared + (if high then root else -root)) / (gravity * x))
	return direction * (speed * math.cos(angle)) + Vector3.new(0, speed * math.sin(angle), 0)
end

-- The first solid thing along the arc, and the surface direction there
local function land(origin: Vector3, velocity: Vector3, params: RaycastParams): (Vector3, Vector3)
	local gravity = Vector3.new(0, Constants.Siege.Gravity, 0)
	local previous = origin
	for index = 1, math.ceil(ARC_SECONDS / ARC_STEP) do
		local t = index * ARC_STEP
		local position = origin + velocity * t - gravity * (t * t / 2)
		local hit = workspace:Raycast(previous, position - previous, params)
		if hit then
			return hit.Position, hit.Normal
		end
		previous = position
	end
	return previous, Vector3.yAxis
end

local function reticlePoint(camera: Camera): Vector2
	local size = camera.ViewportSize
	return Vector2.new(size.X / 2, size.Y * RETICLE_HEIGHT)
end

-- The world point the player is pointing at
local function pointedAt(pivot: CFrame, params: RaycastParams): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	if pointer == "Touch" and tapTarget then
		return tapTarget
	end
	local screenPoint = if pointer == "Mouse" then UserInputService:GetMouseLocation() else reticlePoint(camera)
	local ray = camera:ViewportPointToRay(screenPoint.X, screenPoint.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if hit then
		return hit.Position
	end
	-- Pointing at the sky: far off that way, at the engine's height
	local far = ray.Origin + ray.Direction * 600
	return Vector3.new(far.X, pivot.Position.Y, far.Z)
end

local function computeAim(seated: SiegeState.Seated): Aim?
	local info = SiegeData.Engines[seated.Id]
	local model = seated.Model
	local pivot = model:GetPivot()
	local params = raycastParams()

	if info.MaxRange <= 0 then
		-- The ram strikes just ahead of its head, so mark the ground there
		local target = muzzlePosition(model) + pivot.LookVector * 2
		local ground = workspace:Raycast(target, Vector3.new(0, -30, 0), params)
		return {
			Target = target,
			Landing = if ground then ground.Position else target,
			Normal = if ground then ground.Normal else Vector3.yAxis,
			TooClose = false,
			InRange = true,
		}
	end

	local target = pointedAt(pivot, params)
	if not target then
		return nil
	end
	local offset = Vector3.new(target.X - pivot.Position.X, 0, target.Z - pivot.Position.Z)
	local distance = offset.Magnitude
	local aimed = target
	if distance > info.MaxRange then
		local edge = pivot.Position + offset.Unit * info.MaxRange
		aimed = Vector3.new(edge.X, target.Y, edge.Z)
	end
	local origin = muzzlePosition(model)
	local velocity = solve(origin, aimed, info.LaunchSpeed, seated.Id ~= "ballista")
	local landing, normal = land(origin, velocity, params)
	return {
		Target = target,
		Landing = landing,
		Normal = normal,
		TooClose = distance < info.MinRange,
		InRange = distance >= info.MinRange and distance <= info.MaxRange,
	}
end

local function setMarkerShown(shown: boolean)
	marker.Parent = if shown then workspace else nil
end

local function showAim(seated: SiegeState.Seated)
	local aim = computeAim(seated)
	setMarkerShown(aim ~= nil)
	if not aim then
		return
	end
	local info = SiegeData.Engines[seated.Id]
	local color = if aim.InRange then Color3.fromRGB(255, 214, 110) else Color3.fromRGB(235, 60, 45)
	local params = raycastParams()
	local centre = aim.Landing
	local width = math.max(info.Radius * 0.05, 0.5)
	local length = 2 * math.pi * info.Radius / RING_SEGMENTS * 0.7
	for index, part in ringParts do
		local angle = index / RING_SEGMENTS * 2 * math.pi
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local spot = centre + out * info.Radius
		-- Lay each segment on whatever is below it, which may be far down beside a tower top
		local hit = workspace:Raycast(spot + Vector3.new(0, 12, 0), Vector3.new(0, -262, 0), params)
		part.Transparency = if hit then 0.15 else 1
		local normal = if hit then hit.Normal else Vector3.yAxis
		local position = (if hit then hit.Position else spot) + normal * 0.2
		local along = out:Cross(Vector3.yAxis)
		part.Size = Vector3.new(width, 0.2, length)
		part.CFrame = CFrame.lookAt(position, position + along, normal)
		part.Color = color
	end
	dot.CFrame = CFrame.new(centre)
	dot.Color = color
end

local function fire()
	local seated = SiegeState.Seated
	local remote = fireRemote
	if not seated or not remote or Panel.Current() or not seated.Model.Parent then
		return
	end
	local info = SiegeData.Engines[seated.Id]
	local now = os.clock()
	if now - lastShot < info.Cooldown + RELOAD_MARGIN or SiegeState.ReloadFraction() < 1 then
		return
	end
	if SiegeState.Remaining(seated.Id) <= 0 then
		return
	end
	local aim = computeAim(seated)
	if not aim then
		return
	end
	if aim.TooClose then
		Toasts.Show("Too close. Aim further away.", "info")
		return
	end
	lastShot = now
	SiegeState.StartReload(info.Cooldown)
	remote:FireServer(aim.Target)
	if info.MaxRange <= 0 then
		SiegeEffects.RamStrike(seated.Model, aim.Target, player.UserId)
	end
end

local function releaseTriggers()
	mouseHeld = false
	triggerHeld = false
	buttonHeld = nil
end

local function updateControls()
	local seated = SiegeState.Seated
	local aimed = seated ~= nil and SiegeData.Engines[seated.Id].MaxRange > 0
	fireButton.Visible = seated ~= nil and UserInputService.TouchEnabled
	reticle.Visible = aimed and (pointer == "Gamepad" or (pointer == "Touch" and tapTarget == nil))
end

-- Quiet timber creaking while our engine is on the move
local function creak(seated: SiegeState.Seated, now: number)
	local position = seated.Model:GetPivot().Position
	if (position - lastPosition).Magnitude > 0.05 then
		movedAt = now
	end
	lastPosition = position
	if now - movedAt < 0.3 then
		SoundController.StartLoop("creak", "SiegeCreakLoop", seated.Seat)
	else
		SoundController.StopLoop("creak")
	end
end

local function step()
	local seated = SiegeState.Seated
	if not seated then
		return
	end
	local camera = workspace.CurrentCamera
	if camera and reticle.Visible then
		local point = reticlePoint(camera)
		reticle.Position = UDim2.fromOffset(point.X, point.Y)
	end
	if mouseHeld or triggerHeld or buttonHeld then
		fire()
	end
	local now = os.clock()
	if now - lastAim >= AIM_INTERVAL then
		lastAim = now
		showAim(seated)
		creak(seated, now)
	end
end

local function onFireAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if Panel.Current() then
		return Enum.ContextActionResult.Pass
	end
	triggerHeld = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	if state == Enum.UserInputState.Begin then
		fire()
	end
	-- Sunk, because Roblox also drives vehicle seats with R2
	return Enum.ContextActionResult.Sink
end

local function leave()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	ContextActionService:UnbindAction(FIRE_ACTION)
	SoundController.StopLoop("creak")
	releaseTriggers()
	tapTarget = nil
	setMarkerShown(false)
	VehicleCamera.Leave()
end

local function enter(seated: SiegeState.Seated)
	releaseTriggers()
	tapTarget = nil
	lastShot = 0
	lastAim = 0
	lastPosition = seated.Model:GetPivot().Position
	movedAt = -math.huge
	ContextActionService:BindActionAtPriority(
		FIRE_ACTION,
		onFireAction,
		false,
		Enum.ContextActionPriority.High.Value + 1,
		Enum.KeyCode.ButtonR2
	)
	VehicleCamera.Enter(ZOOM[seated.Id] or 30)
	loop = RunService.RenderStepped:Connect(step)
end

local function checkSeat()
	local seated = ownSeat()
	local previous = SiegeState.Seated
	if (seated and seated.Seat) == (previous and previous.Seat) then
		return
	end
	if previous then
		leave()
	end
	SiegeState.SetSeated(seated)
	if seated then
		enter(seated)
	end
	updateControls()
end

local function updatePointer(inputType: Enum.UserInputType)
	local name = inputType.Name
	local new: Pointer = pointer
	if string.sub(name, 1, 7) == "Gamepad" then
		new = "Gamepad"
	elseif inputType == Enum.UserInputType.Touch then
		new = "Touch"
	elseif string.sub(name, 1, 5) == "Mouse" or inputType == Enum.UserInputType.Keyboard then
		new = "Mouse"
	end
	if new ~= pointer then
		pointer = new
		updateControls()
	end
end

local function markerPart(size: Vector3): Part
	local part = Instance.new("Part")
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.15
	part.Parent = marker
	return part
end

local function buildScreen()
	screen = Instance.new("ScreenGui")
	screen.Name = "SiegeControls"
	screen.ResetOnSpawn = false
	-- The reticle is placed in viewport pixels, which include the top bar
	screen.IgnoreGuiInset = true

	marker = Instance.new("Folder")
	marker.Name = "SiegeAimMarker"
	for index = 1, RING_SEGMENTS do
		ringParts[index] = markerPart(Vector3.one)
	end
	dot = markerPart(Vector3.new(1.6, 1.6, 1.6))
	dot.Shape = Enum.PartType.Ball

	reticle = Instance.new("Frame")
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(18, 18)
	reticle.BackgroundTransparency = 1
	reticle.Visible = false
	reticle.Parent = screen
	Theme.corner(reticle, 9)
	Theme.stroke(reticle, Theme.Gold, 2)

	-- Same place as the swing button, which is hidden while seated
	fireButton = Instance.new("TextButton")
	fireButton.Name = "FireButton"
	fireButton.AnchorPoint = Vector2.new(1, 1)
	fireButton.Size = UDim2.fromOffset(68, 68)
	fireButton.BackgroundColor3 = Theme.Red
	fireButton.BackgroundTransparency = 0.1
	fireButton.TextColor3 = Theme.Parchment
	fireButton.Font = Theme.TitleFont
	fireButton.TextSize = 22
	fireButton.Text = "FIRE"
	fireButton.Selectable = false
	fireButton.Visible = false
	fireButton.Parent = screen
	Theme.corner(fireButton, 34)
	Theme.stroke(fireButton, Theme.Brass, 3)

	local function place()
		local size = screen.AbsoluteSize
		local large = math.min(size.X, size.Y) > 500
		fireButton.Position = if large then UDim2.new(1, -60, 1, -230) else UDim2.new(1, -24, 1, -112)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	screen.Parent = player:WaitForChild("PlayerGui")
	place()

	fireButton.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			buttonHeld = input
			fire()
		end
	end)
end

function SiegeController.Init()
	SiegeState.Init()
	SiegeEffects.Init()
	buildScreen()

	updatePointer(UserInputService:GetLastInputType())
	UserInputService.LastInputTypeChanged:Connect(updatePointer)

	UserInputService.InputBegan:Connect(function(input, processed)
		if
			not processed
			and SiegeState.Seated
			and input.UserInputType == Enum.UserInputType.MouseButton1
			and not Panel.Current()
		then
			mouseHeld = true
			fire()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
		end
		if rawequal(input, buttonHeld) then
			buttonHeld = nil
		end
	end)
	UserInputService.WindowFocusReleased:Connect(releaseTriggers)

	-- A tap on the world sets the aim point; drags still turn the camera
	UserInputService.TouchTapInWorld:Connect(function(position: Vector2, processed: boolean)
		local camera = workspace.CurrentCamera
		if processed or not SiegeState.Seated or not camera or Panel.Current() then
			return
		end
		local ray = camera:ViewportPointToRay(position.X, position.Y)
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, raycastParams())
		if hit then
			tapTarget = hit.Position
			updateControls()
		end
	end)

	task.spawn(function()
		fireRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.FireSiege) :: RemoteEvent
	end)

	-- Polled, so a seat or engine that streams in after the Seated event is still picked up
	RunService.Heartbeat:Connect(checkSeat)
end

return SiegeController
