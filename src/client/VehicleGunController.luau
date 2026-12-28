--!strict
-- The driver's side of the cart and boat guns: aiming, holding to fire, the crosshair and the barrel. It also runs
-- the rowboat's HUD and camera; RailController does the same for the cart. Driving stays with the VehicleSeat.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local RailData = require(Shared:WaitForChild("RailData"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local Panel = require(script.Parent.UI.Panel)
local State = require(script.Parent.UI.State)
local Theme = require(script.Parent.UI.Theme)
local VehicleHUD = require(script.Parent.UI.VehicleHUD)
local VehicleCamera = require(script.Parent.VehicleCamera)
local VehicleGunEffects = require(script.Parent.VehicleGunEffects)
local VehicleState = require(script.Parent.VehicleState)

local FIRE_ACTION = "VehicleGunFire"
local AIM_STEP = "VehicleGunAim"
local BOAT_CAMERA_DISTANCE = 24
local RETICLE_HEIGHT = 0.35 -- share of the screen height that touch and gamepad aim through
local BARREL_FOLLOW = 20 -- how quickly the barrel catches up with the aim

type Mounted = { Id: VehicleData.VehicleId, Model: Model, Seat: VehicleSeat }
type Pointer = "Mouse" | "Touch" | "Gamepad"

local VehicleGunController = {}

local player = Players.LocalPlayer
local mounted: Mounted? = nil
local pointer: Pointer = "Mouse"
-- A tapped spot on the screen, not in the world, which a moving vehicle would soon pass
local tapPoint: Vector2? = nil
local barrel: Vector3? = nil
local lastShot = 0
local mouseHeld = false
local triggerHeld = false
local buttonHeld: InputObject? = nil
local fireRemote: RemoteEvent? = nil
local crosshair: Frame
local boatPosition: Vector3? = nil
local boatSpeed = 0

local function ownSeat(): Mounted?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local seat = humanoid.SeatPart
	if not seat or not seat:IsA("VehicleSeat") or not seat:IsDescendantOf(workspace) then
		return nil
	end
	local model = seat:FindFirstAncestorOfClass("Model")
	if seat:GetAttribute(VehicleData.Gun.BoatHelmAttribute) == true then
		return if model then { Id = "Boat", Model = model, Seat = seat } else nil
	end
	if seat:GetAttribute(RailData.SeatAttribute) ~= true then
		return nil
	end
	while model and model:GetAttribute(RailData.OwnerAttribute) == nil do
		model = model:FindFirstAncestorOfClass("Model")
	end
	-- The server puts anyone but the owner straight back out of the driving seat
	if not model or model:GetAttribute(RailData.OwnerAttribute) ~= player.UserId then
		return nil
	end
	return { Id = "Cart", Model = model, Seat = seat }
end

-- The first solid thing along the offset, ignoring our own vehicle and all characters
local function cast(origin: Vector3, offset: Vector3, vehicle: Model): RaycastResult?
	local ignore: { Instance } = { vehicle }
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
	return workspace:Raycast(origin, offset, params)
end

local function screenPoint(camera: Camera): Vector2
	-- A mouse holding the Fire button is over the HUD, so it aims through the reticle instead
	if pointer == "Mouse" and not buttonHeld then
		return UserInputService:GetMouseLocation()
	elseif pointer == "Touch" and tapPoint then
		return tapPoint
	end
	local size = camera.ViewportSize
	return Vector2.new(size.X / 2, size.Y * RETICLE_HEIGHT)
end

-- The world point under the crosshair, looking past anything between the camera and the gun
local function aimTarget(camera: Camera, point: Vector2, pivot: Vector3, vehicle: Model): Vector3
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local origin = ray.Origin + ray.Direction * math.max((pivot - ray.Origin):Dot(ray.Direction), 0)
	local reach = ray.Direction * VehicleData.Gun.Range
	local hit = cast(origin, reach, vehicle)
	return if hit then hit.Position else origin + reach
end

-- From the swivel's centre to the target, as the server takes it, no further below level than the barrel can dip
local function direct(pivot: Vector3, target: Vector3, vehicle: Model): Vector3
	local offset = target - pivot
	local wanted = if offset.Magnitude > 0.1 then offset.Unit else vehicle:GetPivot().LookVector
	local dip = math.rad(VehicleData.Gun.MaxPitchDown)
	if wanted.Y >= -math.sin(dip) then
		return wanted
	end
	local flat = Vector3.new(wanted.X, 0, wanted.Z)
	local ahead = if flat.Magnitude > 0.001 then flat else vehicle:GetPivot().LookVector * Vector3.new(1, 0, 1)
	return ahead.Unit * math.cos(dip) - Vector3.yAxis * math.sin(dip)
end

local function releaseTriggers()
	mouseHeld = false
	triggerHeld = false
	buttonHeld = nil
end

local function menuOpen(): boolean
	return Panel.Current() ~= nil or GuiService.MenuIsOpen
end

local function fire()
	local current = mounted
	local remote = fireRemote
	local camera = workspace.CurrentCamera
	if not current or not remote or not camera or menuOpen() then
		return
	end
	local data = State.Data
	local rate = VehicleData.GetValue(data and data.VehicleUpgrades, current.Id, "FireRate")
	local now = os.clock()
	if now - lastShot < 1 / rate then
		return
	end
	local gun = VehicleGunEffects.Find(current.Model)
	if not gun then
		return
	end
	lastShot = now

	local pivot = gun.Swivel.Position
	local target = aimTarget(camera, screenPoint(camera), pivot, current.Model)
	local direction = direct(pivot, target, current.Model)
	barrel = direction
	VehicleGunEffects.Turn(gun, direction)
	remote:FireServer(target)

	-- Shown at once, without waiting for the server
	local length = gun.Muzzle.Position.Magnitude
	local from = pivot + direction * length
	-- Traced from the swivel, like the server, so a wall the barrel pokes into still stops the shot
	local hit = cast(pivot, direction * (length + VehicleData.Gun.Range), current.Model)
	local impact = if hit then hit.Position else from + direction * VehicleData.Gun.Range
	local struck = if hit then { Color = (hit.Instance :: BasePart).Color, Material = hit.Material } else nil
	local flight = (impact - from).Magnitude / VehicleData.Gun.BallSpeed
	VehicleGunEffects.Shot(gun.Muzzle, from, impact, flight, struck, player.UserId)
end

-- After the camera has moved, so the crosshair, barrel and shot agree at full speed
local function aimStep(delta: number)
	local current = mounted
	local camera = workspace.CurrentCamera
	if not current or not camera then
		return
	end
	local blocked = menuOpen()
	if blocked then
		releaseTriggers()
	end
	local point = screenPoint(camera)
	crosshair.Position = UDim2.fromOffset(point.X, point.Y)
	crosshair.Visible = not blocked

	local gun = VehicleGunEffects.Find(current.Model)
	if gun and not blocked then
		local pivot = gun.Swivel.Position
		local wanted = direct(pivot, aimTarget(camera, point, pivot, current.Model), current.Model)
		local from = barrel or gun.Swivel.CFrame.LookVector
		local turned = from:Lerp(wanted, 1 - math.exp(-BARREL_FOLLOW * delta))
		local direction = if turned.Magnitude > 0.01 then turned.Unit else wanted
		barrel = direction
		VehicleGunEffects.Turn(gun, direction)
	end
	if mouseHeld or triggerHeld or buttonHeld then
		fire()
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
	local current = mounted
	if not current then
		return
	end
	mounted = nil
	releaseTriggers()
	RunService:UnbindFromRenderStep(AIM_STEP)
	ContextActionService:UnbindAction(FIRE_ACTION)
	crosshair.Visible = false
	if current.Id == "Boat" then
		VehicleState.Leave("Boat")
		VehicleCamera.Leave()
		VehicleHUD.Hide("Boat")
	end
end

local function enter(current: Mounted)
	mounted = current
	releaseTriggers()
	tapPoint = nil
	barrel = nil
	-- Sitting down only sometimes empties the hands. WeaponMemory gives the weapon back afterwards.
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:UnequipTools()
	end
	ContextActionService:BindActionAtPriority(
		FIRE_ACTION,
		onFireAction,
		false,
		Enum.ContextActionPriority.High.Value + 1,
		Enum.KeyCode.ButtonR2
	)
	RunService:BindToRenderStep(AIM_STEP, Enum.RenderPriority.Camera.Value + 1, aimStep)
	if current.Id == "Boat" then
		boatPosition, boatSpeed = nil, 0
		current.Seat.HeadsUpDisplay = false
		VehicleState.Enter("Boat")
		VehicleCamera.Enter(BOAT_CAMERA_DISTANCE)
		VehicleHUD.Show("Boat")
	end
end

-- The server moves the boat without giving it a velocity, so its speed is worked out from where it has been
local function updateBoatSpeed(current: Mounted, delta: number)
	local position = current.Seat.Position
	if boatPosition then
		local moved = (position - boatPosition) * Vector3.new(1, 0, 1)
		boatSpeed += (moved.Magnitude / delta - boatSpeed) * math.min(delta * 4, 1)
	end
	boatPosition = position
	VehicleHUD.Get().Boat.Speed.Text = tostring(math.floor(boatSpeed + 0.5)) .. " studs/s"
end

local function updatePointer(inputType: Enum.UserInputType)
	local name = inputType.Name
	if string.sub(name, 1, 7) == "Gamepad" then
		pointer = "Gamepad"
	elseif inputType == Enum.UserInputType.Touch then
		pointer = "Touch"
	elseif string.sub(name, 1, 5) == "Mouse" or inputType == Enum.UserInputType.Keyboard then
		pointer = "Mouse"
	end
end

local function buildCrosshair()
	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleGunCrosshair"
	screen.ResetOnSpawn = false
	-- Placed in viewport pixels, which include the top bar
	screen.IgnoreGuiInset = true

	crosshair = Instance.new("Frame")
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(16, 16)
	crosshair.BackgroundTransparency = 1
	crosshair.Visible = false
	crosshair.Parent = screen
	Theme.corner(crosshair, 8)
	Theme.stroke(crosshair, Theme.Gold, 1.5)

	local dot = Theme.frame(crosshair, Theme.Parchment)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)

	screen.Parent = player:WaitForChild("PlayerGui")
end

function VehicleGunController.Init()
	VehicleGunEffects.Init()
	buildCrosshair()

	local hud = VehicleHUD.Get()
	for _, button in { hud.Cart.Fire, hud.Boat.Fire } do
		button.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				buttonHeld = input
				fire()
			end
		end)
	end
	hud.Boat.Leave.Activated:Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Jump = true
		end
	end)

	updatePointer(UserInputService:GetLastInputType())
	UserInputService.LastInputTypeChanged:Connect(updatePointer)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and mounted and input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not menuOpen() then
				mouseHeld = true
				fire()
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

	-- A tap on the world moves the crosshair there; drags still turn the camera
	UserInputService.TouchTapInWorld:Connect(function(position: Vector2, processed: boolean)
		if not processed and mounted and not menuOpen() then
			tapPoint = position
		end
	end)

	task.spawn(function()
		fireRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.FireVehicleGun) :: RemoteEvent
	end)

	-- Polled, like the other vehicles, so a seat that streams in late is still picked up
	RunService.Heartbeat:Connect(function(delta)
		local seated = ownSeat()
		if (seated and seated.Seat) ~= (mounted and mounted.Seat) then
			leave()
			if seated then
				enter(seated)
			end
		end
		local current = mounted
		if current and current.Id == "Boat" then
			updateBoatSpeed(current, delta)
		end
	end)
end

return VehicleGunController
