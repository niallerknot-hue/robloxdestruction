--!strict
-- Weapon input: aiming, swinging, the hammer's charge and leap, throws, the horn and the touch button.
-- The client only asks; WeaponService decides what happens.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local WeaponData = require(Shared:WaitForChild("WeaponData"))
local SiegeController = require(script.Parent.SiegeController)
local SiegeState = require(script.Parent.SiegeState)
local SoundController = require(script.Parent.SoundController)
local Strikes = require(script.Parent.Strikes)
local VehicleState = require(script.Parent.VehicleState)
local VFXController = require(script.Parent.VFXController)
local WeaponEffects = require(script.Parent.WeaponEffects)
local WeaponHUD = require(script.Parent.WeaponHUD)

local CHARGE_SECONDS = 1.05 -- a shade over the server's second
local LEAP_DISTANCE = 14
local LEAP_HEIGHT = 7
local LEAP_SECONDS = 0.5
local DETONATE_ACTION = "DetonateBarrels"
local TAP_SECONDS = 0.3 -- a right click longer or further than this was turning the camera
local TAP_PIXELS = 8

local BUTTON_TEXT: { [string]: string } = {
	war_hammer = "SWING",
	grapple_chain = "HOOK",
	powder_barrels = "THROW",
	dragon_horn = "CALL",
}

local CombatController = {}
local player = Players.LocalPlayer

local actionRemote: RemoteEvent
local activeTool: Tool? = nil
local lastAttackTime = 0
local holding = false
local looping = false
local leaping = false
local buttonHeld = false
local heldInputs: { [InputObject]: boolean } = {}
local lastTouch: Vector2? = nil
local connections: { RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}

local poseToken = 0
local tweens: { Tween } = {}
local swingWeld: Weld? = nil
local swingBase = CFrame.identity
local shoulder: (Motor6D | AnimationConstraint)? = nil -- newer avatars have AnimationConstraints for joints
local armRaise = Instance.new("NumberValue") -- degrees the arm is lifted above where the animation holds it
local chargeGlow: PointLight? = nil

local rightClick: { At: number, Moved: number }? = nil

local touchButton: TextButton
local crosshair: Frame

-- Puts the grip and shoulder back where they were and abandons any running motion
local function resetPose()
	poseToken += 1
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
	if swingWeld then
		swingWeld.C1 = swingBase
		swingWeld = nil
	end
	shoulder = nil
	armRaise.Value = 0
end

local function stopCharge()
	SoundController.StopLoop("charge")
	WeaponHUD.SetCharge(nil)
	if chargeGlow then
		chargeGlow:Destroy()
		chargeGlow = nil
	end
end

local function gripWeld(character: Model): Weld?
	for _, name in { "RightHand", "Right Arm" } do
		local arm = character:FindFirstChild(name)
		local weld = arm and arm:FindFirstChild("RightGrip")
		if weld and weld:IsA("Weld") then
			return weld
		end
	end
	return nil
end

-- Remembers the joints before a motion, after putting back anything still moving
local function grabJoints(character: Model)
	resetPose()
	local weld = gripWeld(character)
	if weld then
		swingWeld = weld
		swingBase = weld.C1
	end
	local arm = character:FindFirstChild("RightUpperArm")
	local motor = arm and arm:FindFirstChild("RightShoulder")
	if motor and (motor:IsA("Motor6D") or motor:IsA("AnimationConstraint")) then
		shoulder = motor :: any
	end
end

local function tween(object: Instance, seconds: number, goal: { [string]: any })
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local made = TweenService:Create(object, info, goal)
	table.insert(tweens, made)
	made:Play()
end

-- wrist turns the weapon about the hand, arm raises the whole arm forward and up (degrees)
local function moveTo(wrist: number, arm: number, seconds: number)
	if swingWeld then
		-- Post-multiplying C1 rotates the weapon about the hand. Every tool's Grip is turned a quarter, which makes
		-- X the axis that tips it forwards.
		tween(swingWeld, seconds, { C1 = swingBase * CFrame.Angles(math.rad(wrist), 0, 0) })
	end
	if shoulder then
		tween(armRaise, seconds, { Value = arm })
	end
end

type Step = { Wrist: number, Arm: number, Time: number }

local function play(character: Model, steps: { Step })
	grabJoints(character)
	local token = poseToken
	task.spawn(function()
		for _, step in steps do
			if token ~= poseToken then
				return
			end
			moveTo(step.Wrist, step.Arm, step.Time)
			task.wait(step.Time)
		end
		if token == poseToken then
			resetPose()
		end
	end)
end

local function body(): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

local function canUse(tool: Tool): boolean
	local character = body()
	return activeTool == tool
		and character ~= nil
		and tool.Parent == character
		and not SiegeState.Seated
		and VehicleState.Current == nil
end

local function weaponOf(tool: Tool): string
	local id = tool:GetAttribute("WeaponId")
	return if typeof(id) == "string" and WeaponData.Weapons[id] then id else WeaponData.StarterId
end

local function levelOf(tool: Tool): number
	local level = tool:GetAttribute("Level")
	return if typeof(level) == "number" then math.clamp(level, 1, WeaponData.MaxLevel) else 1
end

local function statsOf(tool: Tool): Types.WeaponLevel
	return WeaponData.Weapons[weaponOf(tool)].Levels[levelOf(tool)]
end

local function send(action: string, position: Vector3)
	actionRemote:FireServer(action, position)
end

local function usingGamepad(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

local function aimRay(camera: Camera): Ray
	if buttonHeld or usingGamepad() then
		local size = camera.ViewportSize
		return camera:ViewportPointToRay(size.X / 2, size.Y / 2)
	end
	local touch = lastTouch
	if touch and UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
		return camera:ScreenPointToRay(touch.X, touch.Y)
	end
	local mouse = UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(mouse.X, mouse.Y)
end

local function solidParams(): RaycastParams
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, name in { "DestructionDebris", "WeaponEffects" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

local function aimPosition(root: BasePart, reach: number): Vector3
	local camera = workspace.CurrentCamera
	if not camera then
		return root.Position + root.CFrame.LookVector * reach
	end
	local ray = aimRay(camera)
	local length = reach + (camera.CFrame.Position - root.Position).Magnitude
	local result = workspace:Raycast(ray.Origin, ray.Direction * length, solidParams())
	local hit = if result then result.Position else ray.Origin + ray.Direction * length
	local offset = hit - root.Position
	if offset.Magnitude > reach then
		return root.Position + offset.Unit * reach
	end
	return hit
end

local function facingOf(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0 then flat.Unit else Vector3.new(0, 0, -1)
end

local function face(root: BasePart, position: Vector3)
	local at = Vector3.new(position.X, root.Position.Y, position.Z)
	if (at - root.Position).Magnitude > 1 then
		root.CFrame = CFrame.lookAt(root.Position, at)
	end
end

---- War Hammer ----

-- Our own strike is heard at the moment the hammer lands, without waiting for the server. What it will hit is
-- looked up now, before the server can have broken it.
local function strikeAtContact(tool: Tool, root: BasePart, impact: Vector3, stats: Types.WeaponLevel)
	local target = Strikes.FindTarget(impact, stats.Radius)
	local struck = target ~= nil
		or workspace:Raycast(root.Position, impact - root.Position - Vector3.new(0, 2.5, 0), solidParams()) ~= nil
	local contact = Strikes.ContactTime(stats.Cooldown)
	local swing = Strikes.NoteSwing("war_hammer", impact, contact, struck)
	if not struck then
		return
	end
	task.delay(contact, function()
		if not canUse(tool) then
			swing.Struck = false -- interrupted, so leave it to the server's reply
			return
		end
		local position = if target then target.Position else impact
		Strikes.PlayStrike(if target then target.Material else nil, position, player.UserId)
		if target then
			swing.Puffed = true
			VFXController.Puff(target.Position, target.Color, target.Material, 0)
		end
		VFXController.Shake(if target then 0.18 else 0.08, 0.14)
	end)
end

local function swingHammer(tool: Tool, character: Model, root: BasePart)
	local stats = statsOf(tool)
	local impact = root.Position + facingOf(root) * Constants.Combat.MeleeReach
	-- The strike lands on a wall in the way rather than behind it, as the server will have it
	local wall = workspace:Raycast(root.Position, impact - root.Position, solidParams())
	if wall and (wall.Position - root.Position).Magnitude < Constants.Combat.MeleeReach - 1 then
		impact = wall.Position
	end
	strikeAtContact(tool, root, impact, stats)

	local anim = Instance.new("StringValue") -- the default Animate script plays the arm slash
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool
	local length = Strikes.SwingLength(stats.Cooldown)
	play(character, {
		{ Wrist = -20, Arm = 55, Time = length * Strikes.WindUp },
		{ Wrist = 60, Arm = -25, Time = length * Strikes.Strike },
		{ Wrist = 0, Arm = 0, Time = length * 0.45 },
	})
	-- A bigger head sounds heavier
	SoundController.Play("SwingSledge", nil, { Own = true, Pitch = 1.08 - levelOf(tool) * 0.04 })
	send("Swing", impact)
end

-- Where the leap would come down: up to LEAP_DISTANCE ahead, short of walls
local function landing(root: BasePart, humanoid: Humanoid): Vector3
	local params = solidParams()
	local forward = facingOf(root)
	local distance = LEAP_DISTANCE
	for _, drop in { 0, 1.8 } do
		local from = root.Position - Vector3.new(0, drop, 0)
		local hit = workspace:Raycast(from, forward * (LEAP_DISTANCE + 2), params)
		if hit then
			distance = math.min(distance, math.max((hit.Position - from).Magnitude - 2.5, 0))
		end
	end
	local target = root.Position + forward * distance
	local ground = workspace:Raycast(target + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), params)
	if ground then
		local standing = ground.Position.Y + humanoid.HipHeight + root.Size.Y / 2
		if math.abs(standing - root.Position.Y) <= 8 then
			return Vector3.new(target.X, standing, target.Z)
		end
	end
	return target
end

-- The view widens on the way up and snaps tight as the hammer lands
local function punchView()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local rest = camera.FieldOfView
	local out = TweenInfo.new(LEAP_SECONDS * 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	TweenService:Create(camera, out, { FieldOfView = rest + 10 }):Play()
	task.delay(LEAP_SECONDS, function()
		camera.FieldOfView = rest - 7
		local back = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(camera, back, { FieldOfView = rest }):Play()
	end)
end

local function leapAndSlam(tool: Tool, root: BasePart, humanoid: Humanoid)
	leaping = true
	local stats = statsOf(tool)
	local from = root.Position
	local to = landing(root, humanoid)
	local facing = CFrame.lookAt(Vector3.zero, facingOf(root))
	local ceiling = workspace:Raycast(from, Vector3.new(0, LEAP_HEIGHT + 3, 0), solidParams())
	local height = if ceiling then math.max(ceiling.Position.Y - from.Y - 3, 0) else LEAP_HEIGHT
	local started = os.clock()
	local swung = false
	local token = poseToken
	punchView()
	SoundController.Play("SwingDemolisher", nil, { Own = true, Volume = 1.3 })

	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local share = math.min((os.clock() - started) / LEAP_SECONDS, 1)
		if not canUse(tool) then
			connection:Disconnect()
			leaping = false
			resetPose()
			return
		end
		-- Hangs at the top of the leap, then comes down fast
		local u = share + 0.65 * math.sin(share * 2 * math.pi) / (2 * math.pi)
		local position = from:Lerp(to, u) + Vector3.new(0, height * 4 * u * (1 - u), 0)
		root.CFrame = facing + position
		root.AssemblyLinearVelocity = Vector3.zero
		if share >= 0.68 and not swung and token == poseToken then
			swung = true
			moveTo(100, 20, LEAP_SECONDS * 0.3)
		end
		if share < 1 then
			return
		end
		connection:Disconnect()
		leaping = false
		local centre = to + facing.LookVector * 3 - Vector3.new(0, 1, 0)
		WeaponEffects.SlamImpact(centre, stats.SlamRadius :: number, player.UserId)
		lastAttackTime = os.clock()
		WeaponHUD.Expect("war_hammer", stats.SlamCooldown :: number)
		-- A moment for the server to see where we landed
		task.delay(0.08, send, "Slam", centre)
		task.delay(0.3, function()
			if activeTool == tool then
				resetPose()
			end
		end)
	end)
end

local function isHeld(): boolean
	if not holding then
		return false
	end
	if buttonHeld then
		return true
	end
	for input in heldInputs do
		if input.UserInputState ~= Enum.UserInputState.End and input.UserInputState ~= Enum.UserInputState.Cancel then
			return true
		end
	end
	return false
end

-- Held on after a swing: draw the hammer overhead. Letting go once it is ready leaps and slams.
local function chargeSlam(tool: Tool)
	local character, root, humanoid = body()
	if not character or not root or not humanoid then
		return
	end
	grabJoints(character)
	local token = poseToken
	moveTo(-25, 80, CHARGE_SECONDS * 0.7)
	send("Charge", root.Position)
	local head = tool:FindFirstChild("HammerHead")
	if head and head:IsA("BasePart") then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 60)
		light.Range = 6
		light.Brightness = 0
		light.Parent = head
		chargeGlow = light
	end
	SoundController.StartLoop("charge", "ChargeLoop", root)

	local started = os.clock()
	local ready = false
	while canUse(tool) and isHeld() and token == poseToken do
		local share = math.min((os.clock() - started) / CHARGE_SECONDS, 1)
		WeaponHUD.SetCharge(share)
		SoundController.SetLoopLevel("charge", 0.3 + 0.7 * share, 0.6 + 1.6 * share)
		if chargeGlow then
			chargeGlow.Range = 6 + 10 * share
			chargeGlow.Brightness = if ready then 1.6 + 0.6 * math.sin(os.clock() * 25) else 1.2 * share
		end
		if share >= 1 and not ready then
			ready = true
			SoundController.Play("ChargeReady", nil, { Own = true })
			local above = root.Position + Vector3.new(0, 4, 0)
			VFXController.Puff(above, Color3.fromRGB(255, 200, 80), Enum.Material.Metal, 6)
		end
		task.wait()
	end
	stopCharge()
	-- Released, not interrupted
	if ready and canUse(tool) and token == poseToken then
		leapAndSlam(tool, root, humanoid)
	elseif token == poseToken then
		resetPose()
	end
end

---- Throws and the horn ----

local function throwHook(tool: Tool, character: Model, root: BasePart)
	if not WeaponHUD.IsReady("grapple_chain") then
		return
	end
	local position = aimPosition(root, statsOf(tool).Range :: number)
	face(root, position)
	WeaponHUD.Expect("grapple_chain", 1)
	play(character, {
		{ Wrist = -40, Arm = 70, Time = 0.08 },
		{ Wrist = 70, Arm = -10, Time = 0.1 },
		{ Wrist = 0, Arm = 0, Time = 0.4 },
	})
	send("Hook", position)
end

local function throwBarrel(tool: Tool, character: Model, root: BasePart)
	if WeaponHUD.Stock() < 1 then
		SoundController.Play("Click")
		return
	end
	local position = aimPosition(root, statsOf(tool).Range :: number)
	face(root, position)
	play(character, {
		{ Wrist = -30, Arm = 80, Time = 0.08 },
		{ Wrist = 60, Arm = 10, Time = 0.1 },
		{ Wrist = 0, Arm = 0, Time = 0.15 },
	})
	send("Throw", position)
end

local function blowHorn(tool: Tool, character: Model, root: BasePart)
	if not WeaponHUD.IsReady("dragon_horn") then
		return
	end
	local position = aimPosition(root, statsOf(tool).Range :: number)
	face(root, position)
	WeaponHUD.Expect("dragon_horn", 1)
	play(character, {
		{ Wrist = 25, Arm = 55, Time = 0.25 },
		{ Wrist = 35, Arm = 65, Time = 1.4 },
		{ Wrist = 0, Arm = 0, Time = 0.3 },
	})
	send("Dragon", position)
end

local function detonate()
	local tool = activeTool
	if tool and canUse(tool) and weaponOf(tool) == "powder_barrels" and WeaponHUD.Placed() > 0 then
		SoundController.Play("Click")
		send("Detonate", Vector3.zero)
	end
end

---- Input ----

local function attack()
	local tool = activeTool
	local character, root = body()
	if not tool or not character or not root or leaping or not canUse(tool) then
		return
	end
	local now = os.clock()
	local weaponId = weaponOf(tool)
	-- Hook and horn wait on the server's readiness instead
	local paced = weaponId == "war_hammer" or weaponId == "powder_barrels"
	if now - lastAttackTime < (if paced then statsOf(tool).Cooldown else 0.5) then
		return
	end
	lastAttackTime = now
	if weaponId == "war_hammer" then
		swingHammer(tool, character, root)
	elseif weaponId == "grapple_chain" then
		throwHook(tool, character, root)
	elseif weaponId == "powder_barrels" then
		throwBarrel(tool, character, root)
	else
		blowHorn(tool, character, root)
	end
end

-- While the button, key, trigger or finger stays down: the hammer charges when its slam is ready and otherwise
-- keeps swinging, and barrels keep flying
local function startAttacking()
	holding = true
	attack()
	if looping then
		return
	end
	looping = true
	task.spawn(function()
		task.wait() -- InputBegan may arrive after Tool.Activated
		while activeTool and isHeld() do
			task.wait()
			local tool = activeTool
			if not tool or not isHeld() or leaping then
				continue
			end
			local weaponId = weaponOf(tool)
			local since = os.clock() - lastAttackTime
			local _, _, humanoid = body()
			if
				weaponId == "war_hammer"
				and WeaponHUD.IsReady(weaponId)
				and since >= Strikes.SwingLength(statsOf(tool).Cooldown)
				and humanoid
				and not humanoid.SeatPart
				and canUse(tool)
			then
				chargeSlam(tool)
				break -- a fresh press starts again
			elseif (weaponId == "war_hammer" or weaponId == "powder_barrels") and since >= statsOf(tool).Cooldown then
				attack()
			end
		end
		looping = false
	end)
end

local function stopAttacking()
	holding = false
end

-- The touch button, and the centre crosshair for weapons aimed by touch or gamepad
local function setAimControls()
	-- A siege engine brings its own fire button and reticle
	local tool = if SiegeState.Seated or VehicleState.Current then nil else activeTool
	touchButton.Visible = tool ~= nil and UserInputService.TouchEnabled
	touchButton.Text = if tool then BUTTON_TEXT[weaponOf(tool)] else "SWING"
	crosshair.Visible = tool ~= nil
		and tool:GetAttribute("AimMode") == "Mouse"
		and (UserInputService.TouchEnabled or usingGamepad())
	WeaponHUD.SetWeapon(if tool then weaponOf(tool) else nil, if tool then levelOf(tool) else nil)
end

local function onDetonateAction(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	-- With nothing placed, R and L1 are left to whatever else uses them
	if WeaponHUD.Placed() == 0 then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		detonate()
	end
	return Enum.ContextActionResult.Sink
end

local function releaseTool()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	ContextActionService:UnbindAction(DETONATE_ACTION)
	stopAttacking()
	buttonHeld = false
	stopCharge()
	resetPose()
	activeTool = nil
	setAimControls()
end

local function equipTool(tool: Tool)
	if not tool:GetAttribute("IsDestructionWeapon") then
		return
	end
	releaseTool()
	activeTool = tool
	lastAttackTime = 0
	table.insert(connections, tool.Activated:Connect(startAttacking))
	table.insert(connections, tool.Deactivated:Connect(stopAttacking))
	table.insert(connections, tool:GetAttributeChangedSignal("Level"):Connect(setAimControls))
	if weaponOf(tool) == "powder_barrels" then
		ContextActionService:BindActionAtPriority(
			DETONATE_ACTION,
			onDetonateAction,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.R,
			Enum.KeyCode.ButtonL1
		)
	end
	setAimControls()
end

local function onCharacter(character: Model)
	releaseTool()
	leaping = false
	for _, connection in characterConnections do
		connection:Disconnect()
	end
	table.clear(characterConnections)

	table.insert(
		characterConnections,
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				equipTool(child)
			end
		end)
	)
	table.insert(
		characterConnections,
		character.ChildRemoved:Connect(function(child)
			if child == activeTool then
				releaseTool()
			end
		end)
	)
	task.spawn(function()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") and player.Character == character then
			table.insert(characterConnections, humanoid.Died:Connect(releaseTool))
		end
	end)
	for _, child in character:GetChildren() do
		if child:IsA("Tool") then
			equipTool(child)
		end
	end
end

local function buildTouchControls()
	local screen = Instance.new("ScreenGui")
	screen.Name = "CombatTouchControls"
	screen.ResetOnSpawn = false

	touchButton = Instance.new("TextButton")
	touchButton.Name = "SwingButton"
	touchButton.AnchorPoint = Vector2.new(1, 1)
	touchButton.Size = UDim2.fromOffset(68, 68)
	touchButton.BackgroundColor3 = Color3.fromRGB(58, 38, 24)
	touchButton.BackgroundTransparency = 0.2
	touchButton.TextColor3 = Color3.fromRGB(232, 214, 172)
	touchButton.Font = Enum.Font.Fantasy
	touchButton.TextSize = 20
	touchButton.Text = "SWING"
	touchButton.Visible = false
	touchButton.Selectable = false
	touchButton.Parent = screen

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = touchButton
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(184, 142, 66)
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = touchButton

	-- The aim ray goes through the middle of the viewport, so the crosshair's screen must ignore the top bar
	local aimScreen = Instance.new("ScreenGui")
	aimScreen.Name = "CombatCrosshair"
	aimScreen.ResetOnSpawn = false
	aimScreen.IgnoreGuiInset = true

	crosshair = Instance.new("Frame")
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(8, 8)
	crosshair.BackgroundColor3 = Color3.fromRGB(255, 235, 190)
	crosshair.BorderSizePixel = 0
	crosshair.Visible = false
	crosshair.Parent = aimScreen
	local dot = Instance.new("UICorner")
	dot.CornerRadius = UDim.new(1, 0)
	dot.Parent = crosshair

	-- Sit above the jump button, which is larger and higher on tablets
	local function place()
		local size = screen.AbsoluteSize
		local large = math.min(size.X, size.Y) > 500
		touchButton.Position = if large then UDim2.new(1, -60, 1, -230) else UDim2.new(1, -24, 1, -112)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	screen.Parent = player:WaitForChild("PlayerGui")
	aimScreen.Parent = screen.Parent
	place()

	touchButton.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			buttonHeld = true
			startAttacking()
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					buttonHeld = false
					stopAttacking()
				end
			end)
		end
	end)
end

local function bindInput()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			lastTouch = Vector2.new(input.Position.X, input.Position.Y)
			heldInputs[input] = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			heldInputs[input] = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightClick = { At = os.clock(), Moved = 0 }
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if rightClick and input.UserInputType == Enum.UserInputType.MouseMovement then
			rightClick.Moved += Vector2.new(input.Delta.X, input.Delta.Y).Magnitude
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		heldInputs[input] = nil
		if input.UserInputType == Enum.UserInputType.MouseButton2 and rightClick then
			if os.clock() - rightClick.At < TAP_SECONDS and rightClick.Moved < TAP_PIXELS then
				detonate()
			end
			rightClick = nil
		end
	end)
end

function CombatController.Init()
	actionRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.WeaponAction) :: RemoteEvent
	buildTouchControls()
	WeaponHUD.Init(detonate)
	WeaponEffects.Init()
	-- After the animations have set the arm for this frame
	RunService.Stepped:Connect(function()
		if shoulder and armRaise.Value ~= 0 then
			shoulder.Transform *= CFrame.Angles(math.rad(armRaise.Value), 0, 0)
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(setAimControls)
	bindInput()

	if player.Character then
		onCharacter(player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	-- Weapons are put away the moment the player takes the controls of anything
	local function onTakeControls()
		stopAttacking()
		buttonHeld = false
		stopCharge()
		resetPose()
		setAimControls()
	end
	SiegeState.onSeat(onTakeControls)
	VehicleState.onChanged(onTakeControls)
	SiegeController.Init()
end

return CombatController
