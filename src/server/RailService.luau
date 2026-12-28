--!strict
-- Rail carts: the counters that hand them out, placing them on the track and driving them round it. Nothing here
-- yields, so a player's requests can never overlap. Transport explains why the movement is smooth.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local RailData = require(Shared:WaitForChild("RailData"))
local RailTrack = require(Shared:WaitForChild("RailTrack"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local EconomyManager = require(script.Parent.EconomyManager)
local RailCartModel = require(script.Parent.RailCartModel)
local Transport = require(script.Parent.Transport)

local RailService = {}

local COAST = 8 -- studs per second squared with no input
local PLACE_GAP = 12 -- carts aren't placed closer together than this
local COUNTER_REACH = 20
local CHECK_SECONDS = 0.25
local SIT_GRACE_SECONDS = 1.5
local ATTRIBUTE_SECONDS = 0.1
-- Above this speed empty seats stop accepting people, so a passing cart doesn't carry off whoever it touches
local BOARDING_SPEED = 6

type Result = { Success: boolean, Message: string }

type Cart = {
	Owner: Player,
	Model: Model,
	Glide: Transport.Glide,
	Driver: VehicleSeat,
	Seats: { Seat | VehicleSeat },
	Distance: number,
	Speed: number,
	Latched: number?, -- from the on-screen buttons. 0 brakes, nil coasts.
	PlacedAt: number,
	EmptySince: number?,
}

local carts: { [Player]: Cart } = {}
-- Players who have taken a cart this session. They hold the tool whenever their cart isn't out.
local holders: { [Player]: boolean } = {}

local allowPlace, forgetPlace = Transport.Limiter(1, 3)
local allowRemove, forgetRemove = Transport.Limiter(1, 3)
local allowControl, forgetControl = Transport.Limiter(10, 15)
local allowCounter, forgetCounter = Transport.Limiter(1, 2)

local function notify(player: Player, message: string, kind: "info" | "success" | "error")
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
	if remote and player:IsDescendantOf(Players) then
		remote:FireClient(player, message, kind)
	end
end

local function getFolder(): Folder
	local existing = workspace:FindFirstChild(RailData.Folder)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = RailData.Folder
	folder.Parent = workspace
	return folder
end

local function findTool(player: Player): Tool?
	for _, container in { player.Character :: Instance?, player:FindFirstChildOfClass("Backpack") :: Instance? } do
		local tool = container and container:FindFirstChild(RailData.ToolName)
		if tool and tool:IsA("Tool") then
			return tool
		end
	end
	return nil
end

local function giveTool(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack and not carts[player] and not findTool(player) then
		RailCartModel.BuildTool().Parent = backpack
	end
end

local function removeCart(player: Player)
	local cart = carts[player]
	if not cart then
		return
	end
	carts[player] = nil
	for _, chair in cart.Seats do
		Transport.Unseat(chair)
	end
	cart.Model:Destroy()
	if player:IsDescendantOf(Players) then
		giveTool(player)
	end
end

local function spawnCart(player: Player, distance: number, humanoid: Humanoid): Cart
	local track = RailTrack.At(distance)
	local built = RailCartModel.Build(track)
	built.Model:SetAttribute(RailData.OwnerAttribute, player.UserId)
	built.Model:SetAttribute(RailData.SpeedAttribute, 0)
	built.Model:SetAttribute(RailData.DistanceAttribute, distance)

	local cart: Cart = {
		Owner = player,
		Model = built.Model,
		Glide = Transport.NewGlide(built.Root),
		Driver = built.Driver,
		Seats = built.Seats,
		Distance = distance,
		Speed = 0,
		Latched = nil,
		PlacedAt = os.clock(),
		EmptySince = nil,
	}
	carts[player] = cart
	built.Model.Parent = getFolder()
	Transport.Claim(built.Root)

	for _, chair in built.Seats do
		local watched = chair :: any
		watched:GetPropertyChangedSignal("Occupant"):Connect(function()
			-- Deferred, so the seat weld is in place
			task.defer(function()
				if carts[player] ~= cart then
					return
				end
				Transport.Claim(cart.Glide.Root)
				if chair ~= cart.Driver then
					return
				end
				local rider = Transport.PlayerOf(chair.Occupant)
				if chair.Occupant and rider ~= player then
					Transport.Unseat(chair)
					if rider then
						notify(rider, "That's " .. player.DisplayName .. "'s driving seat.", "info")
					end
				end
			end)
		end)
	end

	built.Driver:Sit(humanoid)
	return cart
end

local function place(player: Player, distance: unknown): Result
	if not allowPlace(player) then
		return { Success = false, Message = "Please slow down." }
	end
	if type(distance) ~= "number" or not (math.abs(distance) < 1e7) then
		return { Success = false, Message = "Invalid request." }
	end
	if carts[player] then
		return { Success = false, Message = "Your cart is already on the track." }
	end
	local tool = findTool(player)
	if not holders[player] or not tool then
		return { Success = false, Message = "Get a rail cart at a station counter first." }
	end
	local humanoid, root = Transport.Body(player)
	if not humanoid or not root then
		return { Success = false, Message = "You can't do that right now." }
	end
	if humanoid.SeatPart or humanoid.Sit then
		return { Success = false, Message = "Stand up first." }
	end
	local wrapped = RailTrack.Wrap(distance)
	local point = RailTrack.PositionAt(wrapped)
	if not ((root.Position - point).Magnitude <= RailData.PlaceReach) then
		return { Success = false, Message = "Move closer to the track." }
	end
	for _, other in carts do
		if (RailTrack.PositionAt(other.Distance) - point).Magnitude < PLACE_GAP then
			return { Success = false, Message = "Another cart is in the way." }
		end
	end

	-- Every copy goes, though there should only ever be one
	local held: Tool? = tool
	while held do
		held:Destroy()
		held = findTool(player)
	end
	spawnCart(player, wrapped, humanoid)
	return { Success = true, Message = "All aboard!" }
end

-- Driving -------------------------------------------------------------------------------------------------------

local function approach(value: number, target: number, step: number): number
	return value + math.clamp(target - value, -step, step)
end

local function driveSpeed(cart: Cart, dt: number): number
	local throttle: number? = nil
	if cart.Driver.Occupant and Transport.PlayerOf(cart.Driver.Occupant) == cart.Owner then
		local keys = cart.Driver.ThrottleFloat
		-- Comes from the client, so NaN is dropped
		if keys == keys and math.abs(keys) > 0.05 then
			cart.Latched = nil
			throttle = math.clamp(keys, -1, 1)
		else
			throttle = cart.Latched
		end
	else
		cart.Latched = nil
	end

	local speed = cart.Speed
	if throttle == nil then
		return approach(speed, 0, COAST * dt)
	end
	local data = EconomyManager.GetPlayerData(cart.Owner)
	local top = VehicleData.GetValue(data and data.VehicleUpgrades, "Cart", "Speed")
	-- A faster cart also reverses, pulls away and brakes faster, in proportion
	local scale = top / RailData.MaxSpeed
	local target = throttle * (if throttle > 0 then top else RailData.ReverseSpeed * scale)
	-- Slowing down or reversing brakes; speeding up accelerates
	local braking = math.abs(target) < math.abs(speed) or target * speed < 0
	if target * speed < 0 then
		target = 0
	end
	return approach(speed, target, (if braking then RailData.Braking else RailData.Acceleration) * scale * dt)
end

local function move(cart: Cart, dt: number)
	cart.Speed = driveSpeed(cart, dt)
	local from = RailTrack.At(cart.Distance)
	cart.Distance = RailTrack.Wrap(cart.Distance + cart.Speed * dt)
	local lift = CFrame.new(0, RailCartModel.FloorHeight, 0)
	Transport.Steer(cart.Glide, from * lift, RailTrack.At(cart.Distance) * lift, dt)
end

local function check(cart: Cart, now: number)
	local player = cart.Owner
	if not cart.Glide.Root:IsDescendantOf(workspace) then
		removeCart(player)
		return
	end
	local occupied = false
	for _, chair in cart.Seats do
		if chair.Occupant then
			occupied = true
		else
			local empty = chair :: any
			empty.CanTouch = math.abs(cart.Speed) <= BOARDING_SPEED
		end
	end
	if occupied or now - cart.PlacedAt < SIT_GRACE_SECONDS then
		cart.EmptySince = nil
		Transport.Claim(cart.Glide.Root)
		return
	end
	local since = cart.EmptySince or now
	cart.EmptySince = since
	if now - since >= RailData.AbandonSeconds then
		removeCart(player)
		notify(player, "Your empty rail cart has come back to you.", "info")
	end
end

local sinceCheck = 0
local sinceAttributes = 0

local function onStep(dt: number)
	dt = math.clamp(dt, 1 / 240, 0.1)
	sinceCheck += dt
	sinceAttributes += dt
	local publish = sinceAttributes >= ATTRIBUTE_SECONDS
	if publish then
		sinceAttributes = 0
	end
	for _, cart in carts do
		move(cart, dt)
		if publish then
			cart.Model:SetAttribute(RailData.SpeedAttribute, cart.Speed)
			cart.Model:SetAttribute(RailData.DistanceAttribute, cart.Distance)
		end
	end
	if sinceCheck >= CHECK_SECONDS then
		sinceCheck = 0
		local now = os.clock()
		for _, cart in carts do
			check(cart, now)
		end
		-- Replaces the tool after a death or respawn
		for player in holders do
			if Transport.Body(player) then
				giveTool(player)
			end
		end
	end
end

-- Counters ------------------------------------------------------------------------------------------------------

local function addCounter(counter: Instance)
	if not counter:IsA("BasePart") or counter:FindFirstChild("CartPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CartPrompt"
	prompt.ActionText = "Take a rail cart"
	prompt.ObjectText = "Ticket counter"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	prompt.Triggered:Connect(function(player: Player)
		if not allowCounter(player) then
			return
		end
		local _, root = Transport.Body(player)
		if not root or not ((root.Position - counter.Position).Magnitude <= COUNTER_REACH) then
			return
		end
		if carts[player] then
			notify(player, "Your cart is already out on the track.", "info")
		elseif findTool(player) then
			notify(player, "You already have a rail cart.", "info")
		else
			holders[player] = true
			giveTool(player)
			notify(player, "Rail cart collected! Hold it and pick a spot on the track.", "success")
		end
	end)
end

-- The cart whose driver's seat its owner is in
function RailService.GetDriven(player: Player): Model?
	local cart = carts[player]
	return if cart and Transport.PlayerOf(cart.Driver.Occupant) == player then cart.Model else nil
end

function RailService.Init()
	local placeRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.PlaceCart)
	if placeRemote and placeRemote:IsA("RemoteFunction") then
		placeRemote.OnServerInvoke = function(player: Player, distance: unknown): Result
			return place(player, distance)
		end
	else
		warn("[RailService] PlaceCart remote is missing")
	end

	local removeRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.RemoveCart) :: RemoteEvent?
	if removeRemote then
		removeRemote.OnServerEvent:Connect(function(player: Player)
			if allowRemove(player) then
				removeCart(player)
			end
		end)
	end

	local controlRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.CartControl) :: RemoteEvent?
	if controlRemote then
		controlRemote.OnServerEvent:Connect(function(player: Player, throttle: unknown)
			local cart = carts[player]
			if not cart or type(throttle) ~= "number" or throttle ~= throttle then
				return
			end
			-- Stop always gets through, so a flood of presses can't leave a cart running
			if throttle ~= 0 and not allowControl(player) then
				return
			end
			if Transport.PlayerOf(cart.Driver.Occupant) == player then
				cart.Latched = math.clamp(throttle, -1, 1)
			end
		end)
	end

	for _, counter in CollectionService:GetTagged(RailData.CounterTag) do
		addCounter(counter)
	end
	CollectionService:GetInstanceAddedSignal(RailData.CounterTag):Connect(addCounter)
	if #CollectionService:GetTagged(RailData.CounterTag) == 0 then
		warn("[RailService] no part is tagged " .. RailData.CounterTag)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		holders[player] = nil
		removeCart(player)
		forgetPlace(player)
		forgetRemove(player)
		forgetControl(player)
		forgetCounter(player)
	end)

	RunService.PreSimulation:Connect(onStep)
	print(string.format("[RailService] Railway open: %d studs of track.", math.floor(RailTrack.Length)))
end

return RailService
