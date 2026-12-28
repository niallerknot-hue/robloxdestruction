--!strict
-- The pilot's side of the balloon's weapons: choosing one, holding to drop, the Drop button's reload and the ring
-- showing where a drop would land. What falls is drawn by BalloonWeaponEffects, from the server's broadcast.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local Constants = require(Shared:WaitForChild("Constants"))
local DropPath = require(Shared:WaitForChild("DropPath"))
local Types = require(Shared:WaitForChild("Types"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local SoundController = require(script.Parent.SoundController)
local Panel = require(script.Parent.UI.Panel)
local State = require(script.Parent.UI.State)
local Theme = require(script.Parent.UI.Theme)
local VehicleHUD = require(script.Parent.UI.VehicleHUD)

local DROP_ACTION = "BalloonDrop"
local WEAPON_ACTION = "BalloonWeapon"
local CAST_LIFT = 0.5 -- the server's height check starts this far above the ground point
-- A refused drop gets no answer, so a held button asks again after this long
local RETRY_SECONDS = 0.5
local TRACE_SECONDS = 1 / 30
local MARKER_FOLLOW = 18 -- how quickly the ring catches up with the landing point
local MARKER_SNAP = 30 -- a jump further than this, such as off a roof, is not slid across
local MARKER_LIFT = 0.3
-- We see the balloon a little behind where the server has it, so the ring leads by this much, plus our ping
local MARKER_LEAD = 0.15
-- The camera looks at a point this share of the way down to the landing spot, or the ring would be off the screen
local VIEW_DROP = 0.65
local VIEW_PITCH = math.rad(-25)
local VIEW_FOLLOW = 1.5

local BalloonWeaponController = {}

local player = Players.LocalPlayer
local active = false
local chosen = 1
local knownLevel = 0
local lastSent = 0
-- The reload runs from the server's answer. Kept after leaving the helm, as the server's carries on.
local lastDrop = 0
local cooldown = 0
local mouseHeld = false
local triggerHeld = false
local buttonHeld: InputObject? = nil
local dropRemote: RemoteEvent? = nil
local stepper: RBXScriptConnection? = nil
local sinceTrace = 0
local tooLow = true
local landing: Vector3? = nil
local landingNormal = Vector3.yAxis
local drift = Vector3.zero -- the balloon's level velocity
local fallHeight = 0
local viewDrop = 0
local shownAt: Vector3? = nil
local shownNormal = Vector3.yAxis
local marker: Part? = nil
local ring: CylinderHandleAdornment? = nil

local function level(): number
	local data = State.Data
	return VehicleData.GetLevel(data and data.VehicleUpgrades, "Balloon", "Weapon")
end

local function owned(): number
	return math.min(level() + 1, #BalloonData.Weapons)
end

local function menuOpen(): boolean
	return Panel.Current() ~= nil or GuiService.MenuIsOpen
end

-- The balloon and the ground point under its basket. Looked up every time, as it is destroyed and built again.
local function find(): (Model?, Vector3, Vector3)
	local model = workspace:FindFirstChild(BalloonData.ModelName)
	if not model or not model:IsA("Model") or not model.PrimaryPart then
		return nil, Vector3.zero, Vector3.zero
	end
	return model, model:GetPivot().Position, model.PrimaryPart.AssemblyLinearVelocity
end

local function releasePoint(ground: Vector3): Vector3
	return ground + Vector3.new(0, BalloonData.DropOffset, 0)
end

-- The same rules as the server
local function castParams(balloon: Model): RaycastParams
	local ignore: { Instance } = { balloon }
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
	params.RespectCanCollide = true
	return params
end

local function clearBelow(ground: Vector3, params: RaycastParams): boolean
	-- From above the release point, which is inside the ground when the balloon has landed
	local top = ground + Vector3.new(0, CAST_LIFT, 0)
	local depth = top.Y - releasePoint(ground).Y + BalloonData.MinDropHeight
	return workspace:Raycast(top, Vector3.new(0, -depth, 0), params) == nil
end

local function drop()
	local remote = dropRemote
	if not active or not remote or menuOpen() then
		return
	end
	local now = os.clock()
	if now - lastDrop < cooldown or now - lastSent < RETRY_SECONDS then
		return
	end
	local balloon, ground = find()
	if not balloon or not clearBelow(ground, castParams(balloon)) then
		return
	end
	lastSent = now
	remote:FireServer(chosen)
end

-- The server accepted a drop of ours
local function onDropped(payload: Types.BalloonDrop)
	if type(payload) ~= "table" or payload.Pilot ~= player.UserId then
		return
	end
	local weapon = BalloonData.Weapons[payload.Weapon]
	if weapon then
		lastDrop = os.clock()
		cooldown = weapon.Cooldown
	end
end

local function showWeapon()
	local weapon = BalloonData.Weapons[chosen]
	VehicleHUD.Get().Balloon.Weapon.Text = weapon.Name
	if ring then
		ring.Radius = weapon.Radius
		ring.InnerRadius = math.max(weapon.Radius - 0.9, 0)
	end
end

local function cycle()
	if not active or menuOpen() then
		return
	end
	chosen = chosen % owned() + 1
	SoundController.Play("Click")
	showWeapon()
end

local function releaseTriggers()
	mouseHeld = false
	triggerHeld = false
	buttonHeld = nil
end

local function buildMarker()
	local part = Instance.new("Part")
	part.Name = "BalloonLandingMarker"
	part.Size = Vector3.one * 0.2
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	-- A cylinder adornment runs along its adornee's look vector, so it lies flat on the surface the part faces
	local made = Instance.new("CylinderHandleAdornment")
	made.Height = 0.2
	made.Color3 = Theme.Gold
	made.Transparency = 0.15
	made.Adornee = part
	made.Visible = false
	made.Parent = part
	part.Parent = workspace
	marker, ring = part, made
end

local function trace()
	local balloon, ground, velocity = find()
	if not balloon then
		tooLow, landing, fallHeight = true, nil, 0
		return
	end
	drift = velocity * Vector3.new(1, 0, 1)
	ground += drift * (MARKER_LEAD + player:GetNetworkPing())
	local params = castParams(balloon)
	tooLow = not clearBelow(ground, params)
	landing = nil
	if not tooLow then
		local point, _, hit = DropPath.Trace(releasePoint(ground), velocity, params)
		if hit then
			landing, landingNormal = point, hit.Normal
			fallHeight = ground.Y - point.Y
		end
	else
		fallHeight = 0
	end
end

local function updateButton()
	local hud = VehicleHUD.Get().Balloon
	local waited = if cooldown > 0 then math.min((os.clock() - lastDrop) / cooldown, 1) else 1
	hud.Reload.Visible = waited < 1
	hud.Reload.Size = UDim2.new(waited, 0, 0, 4)
	hud.Drop.Text = if tooLow then "Too low" else "Drop"
	hud.Drop.BackgroundColor3 = if tooLow then Theme.Grey else Theme.Red
	local held = mouseHeld or triggerHeld or buttonHeld ~= nil
	hud.Drop.BackgroundTransparency = if held and not tooLow then 0 else 0.3
end

local function updateMarker(delta: number)
	local part, made = marker, ring
	if not part or not made then
		return
	end
	local target = landing
	if not target or menuOpen() then
		made.Visible = false
		shownAt = nil
		return
	end
	local from = shownAt
	if from and (target - from).Magnitude < MARKER_SNAP then
		local blend = 1 - math.exp(-MARKER_FOLLOW * delta)
		-- Carried along with the balloon first, so smoothing doesn't make it trail
		shownAt = (from + drift * delta):Lerp(target, blend)
		local turned = shownNormal:Lerp(landingNormal, blend)
		shownNormal = if turned.Magnitude > 0.01 then turned.Unit else landingNormal
	else
		shownAt, shownNormal = target, landingNormal
	end
	part.CFrame = CFrame.lookAlong((shownAt :: Vector3) + shownNormal * MARKER_LIFT, shownNormal)
	made.Visible = true
end

local function setView(humanoid: Humanoid, value: number)
	viewDrop = value
	humanoid.CameraOffset = Vector3.new(0, -value, 0)
end

local function ownHumanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Once the helm has taken the camera, tilt it down towards the ground. The pilot can still turn it freely.
local function tiltView()
	task.delay(0.3, function()
		local camera = workspace.CurrentCamera
		if active and camera then
			local _, yaw = camera.CFrame:ToOrientation()
			camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.fromOrientation(VIEW_PITCH, yaw, 0)
		end
	end)
end

local function step(delta: number)
	local humanoid = ownHumanoid()
	if humanoid then
		local blend = 1 - math.exp(-VIEW_FOLLOW * delta)
		setView(humanoid, viewDrop + (fallHeight * VIEW_DROP - viewDrop) * blend)
	end
	if menuOpen() then
		releaseTriggers()
	end
	sinceTrace += delta
	if sinceTrace >= TRACE_SECONDS then
		sinceTrace = 0
		trace()
	end
	updateMarker(delta)
	if mouseHeld or triggerHeld or buttonHeld then
		drop()
	end
	updateButton()
end

local function onDropAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if Panel.Current() then
		return Enum.ContextActionResult.Pass
	end
	triggerHeld = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	if state == Enum.UserInputState.Begin then
		drop()
	end
	-- Sunk, because Roblox also drives vehicle seats with R2
	return Enum.ContextActionResult.Sink
end

local function onWeaponAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if Panel.Current() then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		cycle()
	end
	return Enum.ContextActionResult.Sink
end

-- The player has taken the helm
function BalloonWeaponController.Enter()
	active = true
	releaseTriggers()
	knownLevel = level()
	chosen = owned()
	tooLow, landing, shownAt = true, nil, nil
	sinceTrace = TRACE_SECONDS
	-- Sitting down only sometimes empties the hands. WeaponMemory gives the weapon back afterwards.
	local humanoid = ownHumanoid()
	if humanoid then
		humanoid:UnequipTools()
	end
	fallHeight, viewDrop = 0, 0
	tiltView()
	buildMarker()
	showWeapon()
	local priority = Enum.ContextActionPriority.High.Value + 1
	ContextActionService:BindActionAtPriority(
		DROP_ACTION,
		onDropAction,
		false,
		priority,
		Enum.KeyCode.F,
		Enum.KeyCode.ButtonR2
	)
	ContextActionService:BindActionAtPriority(
		WEAPON_ACTION,
		onWeaponAction,
		false,
		priority,
		Enum.KeyCode.R,
		Enum.KeyCode.ButtonL1
	)
	stepper = RunService.RenderStepped:Connect(step)
end

function BalloonWeaponController.Leave()
	active = false
	releaseTriggers()
	ContextActionService:UnbindAction(DROP_ACTION)
	ContextActionService:UnbindAction(WEAPON_ACTION)
	if stepper then
		stepper:Disconnect()
		stepper = nil
	end
	local humanoid = ownHumanoid()
	if humanoid then
		setView(humanoid, 0)
	end
	if marker then
		marker:Destroy()
		marker, ring = nil, nil
	end
end

function BalloonWeaponController.Init()
	local hud = VehicleHUD.Get().Balloon
	hud.Drop.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			buttonHeld = input
			drop()
		end
	end)
	hud.Weapon.Activated:Connect(cycle)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and active and input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not menuOpen() then
				mouseHeld = true
				drop()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			mouseHeld = false
			-- The mouse's release is a different object from its press
			if buttonHeld and buttonHeld.UserInputType == Enum.UserInputType.MouseButton1 then
				buttonHeld = nil
			end
		end
		if rawequal(input, buttonHeld) then
			buttonHeld = nil
		end
	end)
	UserInputService.WindowFocusReleased:Connect(releaseTriggers)

	-- A newly bought weapon is chosen at once
	State.onData(function()
		local now = level()
		if now > knownLevel then
			chosen = owned()
			if active then
				showWeapon()
			end
		end
		knownLevel = now
	end)

	task.spawn(function()
		dropRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.DropBalloonWeapon) :: RemoteEvent
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.BalloonWeaponDropped) :: RemoteEvent
		remote.OnClientEvent:Connect(onDropped)
	end)
end

return BalloonWeaponController
