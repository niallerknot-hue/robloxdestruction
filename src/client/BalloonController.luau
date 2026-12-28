--!strict
-- The client's side of the hot air balloon: piloting it, its health bar, its sounds and its explosion.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local Constants = require(Shared:WaitForChild("Constants"))
local BalloonEffects = require(script.Parent.BalloonEffects)
local BalloonWeaponController = require(script.Parent.BalloonWeaponController)
local BalloonWeaponEffects = require(script.Parent.BalloonWeaponEffects)
local SoundController = require(script.Parent.SoundController)
local Theme = require(script.Parent.UI.Theme)
local VehicleCamera = require(script.Parent.VehicleCamera)
local VehicleHUD = require(script.Parent.UI.VehicleHUD)
local VehicleState = require(script.Parent.VehicleState)

local CAMERA_DISTANCE = 100
local REPEAT_SECONDS = 0.5 -- a held lift button is sent again this often

local CONTROLS = {
	Keyboard = "WASD fly, E/Q up and down, click or F drop, R weapon, Space off",
	Gamepad = "Stick fly, Y/X up and down, R2 drop, L1 weapon, A off",
	Touch = "Stick to fly, hold Up/Down/Drop, Jump off",
}

local BalloonController = {}

local player = Players.LocalPlayer
local model: Model? = nil
local helm: BasePart? = nil
local health: number? = nil
local overhead: BillboardGui? = nil
local overheadFill: Frame? = nil
local piloting = false
local held: { [string]: number? } = {} -- what is holding the lift, and which way
local lift = 0
local sinceSent = 0
local touches: { [InputObject]: string } = {}
local last: Vector3? = nil
local climb, drift = 0, 0

local function send(value: number)
	lift = value
	sinceSent = 0
	local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.BalloonLift) :: RemoteEvent
	remote:FireServer(value)
end

local function setHeld(source: string, way: number?)
	held[source] = way
	local total = 0
	for _, value in held do
		total += value :: number
	end
	total = math.clamp(total, -1, 1)
	if total ~= lift and piloting then
		send(total)
	end
	local hud = VehicleHUD.Get().Balloon
	hud.Up.BackgroundTransparency = if total > 0 then 0 else 0.3
	hud.Down.BackgroundTransparency = if total < 0 then 0 else 0.3
end

local LIFT_ACTIONS: { [string]: { Way: number, Keys: { Enum.KeyCode } } } = {
	BalloonUp = { Way = 1, Keys = { Enum.KeyCode.E, Enum.KeyCode.ButtonY } },
	BalloonDown = { Way = -1, Keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonX } },
}

local function startPiloting(seat: BasePart)
	piloting = true
	VehicleState.Enter("Balloon")
	VehicleCamera.Enter(CAMERA_DISTANCE)
	if seat:IsA("VehicleSeat") then
		seat.HeadsUpDisplay = false
	end
	VehicleHUD.Show("Balloon")
	setHeld("none", nil)
	BalloonWeaponController.Enter()
	for name, action in LIFT_ACTIONS do
		ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
			local down = state == Enum.UserInputState.Begin
			setHeld(name, if down then action.Way else nil)
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, table.unpack(action.Keys))
	end
end

local function stopPiloting()
	for name in LIFT_ACTIONS do
		ContextActionService:UnbindAction(name)
	end
	table.clear(held)
	table.clear(touches)
	if lift ~= 0 then
		send(0)
	end
	piloting = false
	BalloonWeaponController.Leave()
	VehicleState.Leave("Balloon")
	VehicleCamera.Leave()
	VehicleHUD.Hide("Balloon")
end

local function humanoidSeat(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local seat = humanoid.SeatPart
	return if seat and seat:IsDescendantOf(workspace) then seat else nil
end

local function checkSeat()
	local seat = humanoidSeat()
	local atHelm = seat ~= nil and seat:GetAttribute(BalloonData.HelmAttribute) == true
	if atHelm ~= piloting then
		if piloting then
			stopPiloting()
		elseif seat then
			startPiloting(seat)
		end
	end
end

local function dropBalloon()
	if overhead then
		overhead:Destroy()
		overhead, overheadFill = nil, nil
	end
	SoundController.StopLoop("burner")
	SoundController.StopLoop("balloonWind")
	model, helm, health, last = nil, nil, nil, nil
	climb, drift = 0, 0
end

local function findHelm(balloon: Model): BasePart?
	for _, item in balloon:GetDescendants() do
		if item:IsA("BasePart") and item:GetAttribute(BalloonData.HelmAttribute) == true then
			return item
		end
	end
	return nil
end

-- The balloon is destroyed and built again after each explosion, so it is looked for, never kept
local function findBalloon()
	local found = workspace:FindFirstChild(BalloonData.ModelName)
	if found ~= model or (helm and not helm.Parent) then
		dropBalloon()
		model = if found and found:IsA("Model") then found else nil
	end
	if model and not helm then
		helm = findHelm(model)
	end
end

local function updateOverhead(balloon: Model, seat: BasePart, share: number)
	local wanted = share < 1 and share > 0 and not piloting
	if not wanted then
		if overhead then
			overhead.Enabled = false
		end
		return
	end
	if not overhead or not overheadFill then
		local gui = Instance.new("BillboardGui")
		gui.Name = "BalloonHealth"
		gui.Size = UDim2.fromOffset(110, 12)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 700
		gui.ResetOnSpawn = false
		local track, made = Theme.bar(gui, Theme.Green)
		track.Size = UDim2.fromScale(1, 1)
		Theme.stroke(track, Theme.Brass, 1.5)
		gui.Parent = player:WaitForChild("PlayerGui")
		overhead, overheadFill = gui, made
	end
	local gui, fill = overhead :: BillboardGui, overheadFill :: Frame
	local box, size = balloon:GetBoundingBox()
	gui.StudsOffsetWorldSpace = Vector3.new(0, box.Position.Y + size.Y / 2 - seat.Position.Y + 4, 0)
	gui.Adornee = seat
	gui.Enabled = true
	fill.Size = UDim2.fromScale(share, 1)
	fill.BackgroundColor3 = if share > 0.35 then Theme.Green else Theme.Red
end

local function altitude(balloon: Model, seat: BasePart): number
	local ignored: { Instance } = { balloon }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(seat.Position, Vector3.new(0, -500, 0), params)
	return if hit then math.max(hit.Distance - 3, 0) else math.max(seat.Position.Y, 0)
end

local function aboard(seat: BasePart): boolean
	local character = player.Character
	local body = character and character:FindFirstChild("HumanoidRootPart")
	if not body or not body:IsA("BasePart") then
		return false
	end
	local offset = body.Position - seat.Position
	return math.abs(offset.Y) < 14 and Vector2.new(offset.X, offset.Z).Magnitude < 18
end

local function update(delta: number)
	findBalloon()
	local balloon, seat = model, helm
	if not balloon or not seat then
		return
	end
	local current = balloon:GetAttribute(BalloonData.HealthAttribute)
	local maximum = balloon:GetAttribute(BalloonData.MaxHealthAttribute)
	local now = if typeof(current) == "number" then current else BalloonData.MaxHealth
	local full = if typeof(maximum) == "number" and maximum > 0 then maximum else BalloonData.MaxHealth
	if health and now < health and now > 0 then
		local envelope = seat.Position + Vector3.new(0, 25, 0)
		SoundController.Play("BalloonHit", envelope)
		SoundController.Play("BalloonHitSnap", envelope)
	end
	health = now
	local share = math.clamp(now / full, 0, 1)
	updateOverhead(balloon, seat, share)

	local position = seat.Position
	if last then
		local moved = position - last
		-- Smoothed, as the replicated position arrives in steps
		local blend = math.min(delta * 4, 1)
		climb += (moved.Y / delta - climb) * blend
		drift += (Vector2.new(moved.X, moved.Z).Magnitude / delta - drift) * blend
	end
	last = position

	if climb > 2 or lift > 0 then
		SoundController.StartLoop("burner", "BurnerLoop", seat)
	else
		SoundController.StopLoop("burner")
	end
	local height = altitude(balloon, seat)
	if aboard(seat) and (height > 12 or drift > 3) then
		SoundController.StartLoop("balloonWind", "BalloonWindLoop")
		local strength = height / BalloonData.MaxHeight + drift / BalloonData.ForwardSpeed
		SoundController.SetLoopLevel("balloonWind", math.clamp(strength, 0.25, 1))
	else
		SoundController.StopLoop("balloonWind")
	end

	if piloting then
		local hud = VehicleHUD.Get().Balloon
		hud.Height.Text = "Height " .. math.floor(height + 0.5)
		hud.Health.Size = UDim2.fromScale(share, 1)
		hud.Health.BackgroundColor3 = if share > 0.35 then Theme.Green else Theme.Red
		hud.HealthText.Text = Theme.formatNumber(math.max(now, 0)) .. " / " .. Theme.formatNumber(full)
		hud.Controls.Text = CONTROLS[VehicleHUD.InputKind()]
	end
end

-- Up and Down work while held, with a mouse or a finger. The keys and gamepad buttons are bound while piloting.
local function holdButton(button: TextButton, source: string, way: number)
	button.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			touches[input] = source
			setHeld(source, way)
		end
	end)
end

local function release(input: InputObject)
	local source = touches[input]
	if source then
		touches[input] = nil
		setHeld(source, nil)
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		-- The mouse's release is a different object from its press
		for pressed, name in touches do
			if pressed.UserInputType == Enum.UserInputType.MouseButton1 then
				touches[pressed] = nil
				setHeld(name, nil)
			end
		end
	end
end

function BalloonController.Init()
	local hud = VehicleHUD.Get().Balloon
	holdButton(hud.Up, "buttonUp", 1)
	holdButton(hud.Down, "buttonDown", -1)
	UserInputService.InputEnded:Connect(release)
	BalloonWeaponEffects.Init()
	BalloonWeaponController.Init()

	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.BalloonExploded) :: RemoteEvent
		remote.OnClientEvent:Connect(function(position: unknown, colors: unknown)
			if typeof(position) == "Vector3" then
				BalloonEffects.Explode(position, if typeof(colors) == "table" then colors :: any else {})
			end
		end)
	end)

	local sinceUpdate = 0
	RunService.Heartbeat:Connect(function(delta)
		checkSeat()
		if lift ~= 0 then
			sinceSent += delta
			if sinceSent >= REPEAT_SECONDS then
				send(lift)
			end
		end
		sinceUpdate += delta
		if sinceUpdate >= 0.1 then
			update(sinceUpdate)
			sinceUpdate = 0
		end
	end)
end

return BalloonController
