--!strict
-- The client's side of the railway: placing a cart, driving it, and what the carts sound like.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local RailData = require(Shared:WaitForChild("RailData"))
local RailTrack = require(Shared:WaitForChild("RailTrack"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local SiegeState = require(script.Parent.SiegeState)
local SoundController = require(script.Parent.SoundController)
local Theme = require(script.Parent.UI.Theme)
local Toasts = require(script.Parent.UI.Toasts)
local VehicleCamera = require(script.Parent.VehicleCamera)
local VehicleHUD = require(script.Parent.UI.VehicleHUD)
local VehicleState = require(script.Parent.VehicleState)
local WeaponMemory = require(script.Parent.WeaponMemory)

local CAMERA_DISTANCE = 28
local CART_SPEEDS = (VehicleData.GetUpgrade("Cart", "Speed") :: VehicleData.Upgrade).Values
local TOP_SPEED = CART_SPEEDS[#CART_SPEEDS] -- a fully upgraded cart
local AIM_REACH = 500
local CART_SPACING = 12 -- the server refuses a cart closer than this to another
local HEARD_DISTANCE = 220 -- carts further from the camera than this make no rolling sound
local ALLOWED_COLOR = Color3.fromRGB(80, 230, 90)
local REFUSED_COLOR = Color3.fromRGB(240, 70, 60)

type Cart = {
	Model: Model,
	Seat: VehicleSeat?,
	Speed: number,
	Distance: number?,
	Braked: number, -- when the brake last sounded
}

local RailController = {}

local player = Players.LocalPlayer
local carts: { [Model]: Cart } = {}
local loopKeys: { [Model]: string } = {}
local nextKey = 0
local driving: Cart? = nil
local latched: number? = nil -- the lit on-screen button
local direction = 1 -- the way the driver was last going
local placing: Tool? = nil
local ghost: Model? = nil
local marker: Part? = nil
local markerText: TextLabel? = nil
local aimed: number? = nil -- where on the track the ghost is
local allowed = false
local busy = false
local touchPosition: Vector2? = nil

local function remote(name: string): Instance
	return ReplicatedStorage:WaitForChild(name)
end

local function root(): BasePart?
	local character = player.Character
	local found = character and character:FindFirstChild("HumanoidRootPart")
	return if found and found:IsA("BasePart") then found else nil
end

local function cartSeat(model: Model): VehicleSeat?
	for _, item in model:GetDescendants() do
		if item:IsA("VehicleSeat") and item:GetAttribute(RailData.SeatAttribute) == true then
			return item
		end
	end
	return nil
end

local function ownCart(): Cart?
	for model, cart in carts do
		if model.Parent and model:GetAttribute(RailData.OwnerAttribute) == player.UserId then
			return cart
		end
	end
	return nil
end

-- The cart the player is sitting in, as driver or passenger
local function riding(): Cart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not seat then
		return nil
	end
	for model, cart in carts do
		if seat:IsDescendantOf(model) then
			return cart
		end
	end
	return nil
end

-- Throttle

-- Which on-screen button is lit. nil means none: the keys or the thumbstick are driving.
local function showThrottle(value: number?)
	latched = value
	local hud = VehicleHUD.Get().Cart
	hud.Forward.BackgroundTransparency = if value and value > 0 then 0 else 0.45
	hud.Back.BackgroundTransparency = if value and value < 0 then 0 else 0.45
	hud.Stop.BackgroundTransparency = if value == 0 then 0 else 0.45
end

local function setThrottle(value: number)
	showThrottle(value)
	if value ~= 0 then
		direction = math.sign(value)
	end
	local control = remote(Constants.Remotes.CartControl) :: RemoteEvent
	control:FireServer(value)
end

local function pickUp()
	if busy or not ownCart() then
		return
	end
	local removing = remote(Constants.Remotes.RemoveCart) :: RemoteEvent
	removing:FireServer()
end

local THROTTLE_ACTIONS: { [string]: { Value: number, Key: Enum.KeyCode } } = {
	RailForward = { Value = 1, Key = Enum.KeyCode.DPadUp },
	RailBack = { Value = -1, Key = Enum.KeyCode.DPadDown },
	RailStop = { Value = 0, Key = Enum.KeyCode.ButtonX },
}

local function startDriving(cart: Cart)
	driving = cart
	VehicleState.Enter("Cart")
	VehicleCamera.Enter(CAMERA_DISTANCE)
	local seat = cart.Seat
	if seat then
		seat.HeadsUpDisplay = false
	end
	VehicleHUD.Show("Cart")
	showThrottle(nil) -- a rolling cart keeps coasting until told otherwise
	for name, action in THROTTLE_ACTIONS do
		ContextActionService:BindAction(name, function(_, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				setThrottle(action.Value)
			end
			return Enum.ContextActionResult.Sink
		end, false, action.Key)
	end
end

local function stopDriving()
	driving = nil
	for name in THROTTLE_ACTIONS do
		ContextActionService:UnbindAction(name)
	end
	showThrottle(nil)
	VehicleState.Leave("Cart")
	VehicleCamera.Leave()
	VehicleHUD.Hide("Cart")
end

local function checkSeat()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local current: Cart? = nil
	if
		humanoid
		and humanoid.Health > 0
		and seat
		and seat:IsDescendantOf(workspace)
		and seat:GetAttribute(RailData.SeatAttribute) == true
	then
		local sat = riding()
		-- The server puts anyone but the owner straight back out of the driving seat
		if sat and sat.Model:GetAttribute(RailData.OwnerAttribute) == player.UserId then
			current = sat
		end
	end
	if current ~= driving then
		if driving then
			stopDriving()
		end
		if current then
			startDriving(current)
		end
	end
end

-- The next station the way the cart is going, and how far along the track it is
local function nextStation(distance: number, way: number): (string, number)
	local name, nearest = "", math.huge
	for _, station in RailTrack.Stations do
		local ahead = RailTrack.Wrap((station.Distance - distance) * way)
		if ahead > 8 and ahead < nearest then
			name, nearest = station.Name, ahead
		end
	end
	return name, nearest
end

local function updateDriverPanel()
	local cart = driving
	if not cart then
		return
	end
	local hud = VehicleHUD.Get().Cart
	if math.abs(cart.Speed) > 1 then
		direction = math.sign(cart.Speed)
	end
	hud.Speed.Text = tostring(math.floor(math.abs(cart.Speed) + 0.5)) .. " studs/s"
	local distance = cart.Distance
	if distance then
		local name, ahead = nextStation(distance, direction)
		hud.Next.Text = string.format("Next: %s - %d studs", name, math.floor(ahead + 0.5))
	else
		hud.Next.Text = ""
	end
end

-- Cart sounds, bells and the arrival banner

local function play(name: string, position: Vector3)
	SoundController.Play(name, position, { Source = name })
end

local function passedStations(cart: Cart, before: number, after: number)
	local moved = RailTrack.Between(before, after)
	-- A jump further than a cart can travel is a placement, not a journey
	if moved == 0 or math.abs(moved) > TOP_SPEED then
		return
	end
	for _, station in RailTrack.Stations do
		local toGo = RailTrack.Between(before, station.Distance)
		if toGo * moved > 0 and math.abs(toGo) <= math.abs(moved) then
			play("StationBell", RailTrack.PositionAt(station.Distance))
			if riding() == cart then
				VehicleHUD.Banner(station.Name)
			end
		end
	end
end

local function updateCart(cart: Cart, delta: number)
	local model = cart.Model
	local seat = cart.Seat
	if not seat or not seat.Parent then
		seat = cartSeat(model)
		cart.Seat = seat
	end
	local value = model:GetAttribute(RailData.SpeedAttribute)
	local speed = if typeof(value) == "number" then value else 0
	local distance = model:GetAttribute(RailData.DistanceAttribute)
	if typeof(distance) == "number" then
		if cart.Distance then
			passedStations(cart, cart.Distance, distance)
		end
		cart.Distance = distance
	end

	if seat then
		local now = os.clock()
		local slowing = (math.abs(cart.Speed) - math.abs(speed)) / delta
		if slowing > RailData.Braking * 0.55 and math.abs(cart.Speed) > 8 and now - cart.Braked > 1.5 then
			cart.Braked = now
			play("RailBrake", seat.Position)
		end
		local central = RailTrack.Stations[1]
		for _, station in RailTrack.Stations do
			if station.Id == "central" then
				central = station
			end
		end
		if
			math.abs(cart.Speed) < 0.5
			and math.abs(speed) >= 0.5
			and cart.Distance
			and math.abs(RailTrack.Between(cart.Distance, central.Distance)) < 30
		then
			play("StationWhistle", seat.Position)
		end

		local key = loopKeys[model]
		local camera = workspace.CurrentCamera
		local near = camera ~= nil and (camera.CFrame.Position - seat.Position).Magnitude < HEARD_DISTANCE
		if near and math.abs(speed) > 1 then
			local ratio = math.clamp(math.abs(speed) / RailData.MaxSpeed, 0, 1)
			SoundController.StartLoop(key, "RailRollLoop", seat)
			SoundController.SetLoopLevel(key, 0.2 + 0.8 * ratio, 0.65 + 0.55 * ratio)
		else
			SoundController.StopLoop(key)
		end
	end
	cart.Speed = speed
end

local function addCart(item: Instance, announce: boolean)
	if not item:IsA("Model") or carts[item] then
		return
	end
	nextKey += 1
	loopKeys[item] = "cart" .. nextKey
	carts[item] = { Model = item, Seat = cartSeat(item), Speed = 0, Distance = nil, Braked = 0 }
	if announce then
		task.defer(function()
			if item.Parent then
				local position = item:GetPivot().Position
				play("CartPlaced", position)
				play("CartPlacedClank", position)
			end
		end)
	end
end

local function removeCart(item: Instance)
	if not item:IsA("Model") or not carts[item] then
		return
	end
	-- Picked up or returned
	if item:GetAttribute(RailData.OwnerAttribute) == player.UserId then
		WeaponMemory.Restore()
	end
	SoundController.StopLoop(loopKeys[item])
	carts[item] = nil
	loopKeys[item] = nil
end

local function watchFolder(folder: Instance)
	for _, item in folder:GetChildren() do
		addCart(item, false)
	end
	folder.ChildAdded:Connect(function(item)
		addCart(item, true)
	end)
	folder.ChildRemoved:Connect(removeCart)
end

-- Placing

local function ghostPart(model: Model, size: Vector3, offset: CFrame): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.6
	part.Size = size
	part.CFrame = offset
	part.Parent = model
	return part
end

local function buildGhost(): Model
	local model = Instance.new("Model")
	model.Name = "CartPreview"
	local width, length = RailData.CartWidth, RailData.CartLength
	local floor = ghostPart(model, Vector3.new(width, 0.6, length), CFrame.new(0, 1, 0))
	for _, side in { -1, 1 } do
		ghostPart(model, Vector3.new(0.4, 2.2, length), CFrame.new(side * (width / 2 - 0.2), 2.4, 0))
		ghostPart(model, Vector3.new(width - 0.8, 2.2, 0.4), CFrame.new(0, 2.4, side * (length / 2 - 0.2)))
	end
	model.PrimaryPart = floor
	-- Moved as a whole, about the rail head under its middle
	model.WorldPivot = CFrame.identity
	floor.PivotOffset = floor.CFrame:Inverse()
	return model
end

local function buildMarker(): (Part, TextLabel)
	local part = Instance.new("Part")
	part.Name = "TrackPointer"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Theme.Gold
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(2, 2, 2)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 30)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = part
	local label = Theme.label(billboard, "", 16, Theme.Gold, Theme.NumberFont)
	label.Size = UDim2.fromScale(1, 1)
	label.TextStrokeTransparency = 0.2
	return part, label
end

local function aimPoint(): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local kind = VehicleHUD.InputKind()
	local screen: Vector2
	local ray: Ray
	if kind == "Keyboard" then
		screen = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(screen.X, screen.Y)
	elseif kind == "Touch" and touchPosition then
		ray = camera:ScreenPointToRay(touchPosition.X, touchPosition.Y)
	else
		ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	local ignored: { Instance } = {}
	if player.Character then
		table.insert(ignored, player.Character)
	end
	for _, made in { ghost :: Instance?, marker :: Instance?, workspace:FindFirstChild(RailData.Folder) } do
		if made then
			table.insert(ignored, made)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(ray.Origin, ray.Direction * AIM_REACH, params)
	return if hit then hit.Position else nil
end

local function clearPreview()
	if ghost then
		ghost.Parent = nil
	end
	if marker then
		marker.Parent = nil
	end
	aimed = nil
	allowed = false
end

local function updatePlacing()
	local body = root()
	local tool = placing
	if not tool or not body or tool.Parent ~= player.Character or VehicleState.Current or SiegeState.Seated then
		clearPreview()
		VehicleHUD.Hide("Place")
		return
	end
	local hit = aimPoint()
	local distance, gap = RailTrack.Nearest(hit or body.Position)
	local rail = RailTrack.PositionAt(distance)
	local nearest, away = RailTrack.Nearest(body.Position)

	local model = ghost or buildGhost()
	ghost = model
	model:PivotTo(RailTrack.At(distance))
	model.Parent = workspace

	local reason: string? = nil
	if (rail - body.Position).Magnitude > RailData.PlaceReach then
		reason = if away > RailData.PlaceReach
			then string.format("Too far from the track. The nearest is %d studs away.", math.floor(away))
			else "That spot is too far away. Aim at the track nearer to you."
	elseif gap > 25 then
		reason = "Aim at the track."
	end
	for _, cart in carts do
		if cart.Distance and math.abs(RailTrack.Between(cart.Distance, distance)) < CART_SPACING then
			reason = "Another cart is in the way."
		end
	end
	aimed = distance
	allowed = reason == nil
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = if allowed then ALLOWED_COLOR else REFUSED_COLOR
		end
	end

	if away > RailData.PlaceReach then
		if not marker or not markerText then
			marker, markerText = buildMarker()
		end
		local part, label = marker :: Part, markerText :: TextLabel
		local point = RailTrack.PositionAt(nearest)
		part.Position = point + Vector3.new(0, 2, 0)
		label.Text = string.format("Track - %d studs", math.floor(away))
		part.Parent = workspace
	elseif marker then
		marker.Parent = nil
	end

	local press = { Touch = "Tap", Gamepad = "Press R2", Keyboard = "Click" }
	VehicleHUD.Get().Place.Text = reason or (press[VehicleHUD.InputKind()] .. " to put your cart on the track here.")
	VehicleHUD.Show("Place")
end

local function place()
	if busy or not placing then
		return
	end
	updatePlacing()
	local distance = aimed
	if not distance or not allowed then
		Toasts.Show(VehicleHUD.Get().Place.Text, "error")
		return
	end
	WeaponMemory.Stow()
	busy = true
	local placeRemote = remote(Constants.Remotes.PlaceCart) :: RemoteFunction
	local ok, result = pcall(function(): any
		return placeRemote:InvokeServer(distance)
	end)
	busy = false
	if not ok or typeof(result) ~= "table" then
		Toasts.Show("The cart could not be placed. Try again.", "error")
	elseif typeof(result.Message) == "string" and result.Message ~= "" then
		Toasts.Show(result.Message, if result.Success then "success" else "error")
	end
end

local function watchCharacter(character: Model)
	local activated: RBXScriptConnection? = nil
	local function drop()
		if activated then
			activated:Disconnect()
			activated = nil
		end
		placing = nil
		touchPosition = nil
		clearPreview()
		VehicleHUD.Hide("Place")
	end
	local function take(item: Instance)
		if item:IsA("Tool") and item.Name == RailData.ToolName then
			drop()
			placing = item
			activated = item.Activated:Connect(place)
		end
	end
	character.ChildAdded:Connect(take)
	character.ChildRemoved:Connect(function(item)
		if item == placing then
			drop()
		end
	end)
	character.Destroying:Connect(drop)
	for _, item in character:GetChildren() do
		take(item)
	end
end

-- A small panel for a cart left behind on the track
local function updateParked()
	local cart = ownCart()
	local body = root()
	if not cart or driving or placing or VehicleState.Current or SiegeState.ActiveId() or not body then
		VehicleHUD.Hide("Parked")
		return
	end
	local away = (cart.Model:GetPivot().Position - body.Position).Magnitude
	VehicleHUD.Get().Parked.Text.Text = string.format("Your cart is %d studs away.", math.floor(away))
	VehicleHUD.Show("Parked")
end

function RailController.Init()
	local hud = VehicleHUD.Get()
	hud.Cart.Forward.Activated:Connect(function()
		SoundController.Play("Click")
		setThrottle(1)
	end)
	hud.Cart.Back.Activated:Connect(function()
		SoundController.Play("Click")
		setThrottle(-1)
	end)
	hud.Cart.Stop.Activated:Connect(function()
		SoundController.Play("Click")
		setThrottle(0)
	end)
	hud.Cart.PickUp.Activated:Connect(pickUp)
	hud.Parked.PickUp.Activated:Connect(pickUp)

	-- W and S drive through the seat itself, and take over from the on-screen buttons
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.Touch then
			if not processed then
				touchPosition = Vector2.new(input.Position.X, input.Position.Y)
			end
		elseif not processed and driving and latched ~= nil then
			local key = input.KeyCode
			if key == Enum.KeyCode.W or key == Enum.KeyCode.S or key == Enum.KeyCode.Up or key == Enum.KeyCode.Down then
				showThrottle(nil) -- the server drops the button's throttle itself
			end
		end
	end)

	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end

	task.spawn(function()
		local folder = workspace:WaitForChild(RailData.Folder, math.huge)
		if folder then
			watchFolder(folder)
		end
	end)

	local sinceSample, sincePreview = 0, 0
	RunService.Heartbeat:Connect(function(delta)
		checkSeat()
		sinceSample += delta
		sincePreview += delta
		if sincePreview >= 0.05 then
			sincePreview = 0
			if placing then
				updatePlacing()
			end
		end
		if sinceSample >= 0.2 then
			for _, cart in carts do
				updateCart(cart, sinceSample)
			end
			sinceSample = 0
			updateDriverPanel()
			updateParked()
			local cart = riding()
			local ratio = if cart then math.abs(cart.Speed) / RailData.MaxSpeed else 0
			if ratio > 0.6 then
				SoundController.StartLoop("railWind", "RailWindLoop")
				SoundController.SetLoopLevel("railWind", math.clamp((ratio - 0.6) / 0.4, 0, 1))
			else
				SoundController.StopLoop("railWind")
			end
		end
	end)
end

return RailController
