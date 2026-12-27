--!strict
-- Weapon input: aiming, hold to keep swinging, the swing animation and the touch swing button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local SiegeController = require(script.Parent.SiegeController)
local SiegeState = require(script.Parent.SiegeState)
local SoundController = require(script.Parent.SoundController)
local Strikes = require(script.Parent.Strikes)
local VehicleState = require(script.Parent.VehicleState)
local VFXController = require(script.Parent.VFXController)

local DEFAULT_COOLDOWN = 0.65

local CombatController = {}
local player = Players.LocalPlayer

local attackRemote: RemoteEvent
local activeTool: Tool? = nil
local lastAttackTime = 0
local holding = false
local looping = false
local buttonHeld = false
local heldInputs: { [InputObject]: boolean } = {}
local lastTouch: Vector2? = nil
local connections: { RBXScriptConnection } = {}
local characterConnections: { RBXScriptConnection } = {}

local swingTween: Tween? = nil
local swingWeld: Weld? = nil
local swingBase = CFrame.identity
local swingToken = 0
local loopToken = 0

local touchButton: TextButton
local crosshair: Frame

-- Puts the grip weld back where the server left it and abandons any running swing
local function resetSwing()
	swingToken += 1
	if swingTween then
		swingTween:Cancel()
		swingTween = nil
	end
	if swingWeld then
		swingWeld.C1 = swingBase
		swingWeld = nil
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

-- The jackhammer and chainsaws run while attacking, and fade out when the attacks stop
local function stopWeaponLoop()
	loopToken += 1
	SoundController.StopLoop("weapon")
end

local function playWeaponSound(weaponId: string, root: BasePart, cooldown: number)
	local loop = Strikes.LoopSounds[weaponId]
	if not loop then
		SoundController.Play(Strikes.SwingSounds[weaponId] or "SwingSledge", nil, { Own = true })
		return
	end
	SoundController.StartLoop("weapon", loop, root)
	loopToken += 1
	local token = loopToken
	task.delay(cooldown + 0.15, function()
		if token == loopToken then
			stopWeaponLoop()
		end
	end)
end

local function playSwing(character: Model, tool: Tool, ranged: boolean, cooldown: number)
	-- The default Animate script reads this value and plays the arm slash
	if not ranged then
		local anim = Instance.new("StringValue")
		anim.Name = "toolanim"
		anim.Value = "Slash"
		anim.Parent = tool
	end

	resetSwing()
	local weld = gripWeld(character)
	if not weld then
		return
	end
	swingWeld = weld
	swingBase = weld.C1
	local token = swingToken
	local length = Strikes.SwingLength(cooldown)

	-- C1 is relative to the handle, so post-multiplying rotates the weapon about the hand
	local windUp = if ranged then CFrame.identity else CFrame.Angles(0, 0, math.rad(-35))
	local strike = if ranged then CFrame.new(0, 0, -0.5) else CFrame.Angles(0, 0, math.rad(55))
	local steps = {
		{ CFrame = swingBase * windUp, Time = length * Strikes.WindUp },
		{ CFrame = swingBase * strike, Time = length * Strikes.Strike },
		{ CFrame = swingBase, Time = length * 0.45 },
	}

	task.spawn(function()
		for _, step in steps do
			if token ~= swingToken then
				return
			end
			local tween = TweenService:Create(
				weld,
				TweenInfo.new(step.Time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C1 = step.CFrame }
			)
			swingTween = tween
			tween:Play()
			task.wait(step.Time)
		end
	end)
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

local function aimPosition(character: Model, root: BasePart): Vector3
	local camera = workspace.CurrentCamera
	local reach = Constants.Combat.LauncherReach
	if not camera then
		return root.Position + root.CFrame.LookVector * reach
	end
	local ray = aimRay(camera)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { character }
	local debris = workspace:FindFirstChild("DestructionDebris")
	if debris then
		table.insert(ignore, debris)
	end
	params.FilterDescendantsInstances = ignore

	local length = reach + (camera.CFrame.Position - root.Position).Magnitude
	local result = workspace:Raycast(ray.Origin, ray.Direction * length, params)
	local hit = if result then result.Position else ray.Origin + ray.Direction * length
	local offset = hit - root.Position
	if offset.Magnitude > reach then
		return root.Position + offset.Unit * reach
	end
	return hit
end

local function cooldownOf(tool: Tool): number
	local cooldown = tool:GetAttribute("Cooldown")
	return if typeof(cooldown) == "number" then cooldown else DEFAULT_COOLDOWN
end

-- Terrain, paving or a wall that can't be destroyed, between the player and where the swing lands
local function hitsGround(root: BasePart, impact: Vector3): boolean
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
	params.RespectCanCollide = true
	local offset = impact - root.Position
	-- Level, and angled down towards the foot of the swing
	return workspace:Raycast(root.Position, offset, params) ~= nil
		or workspace:Raycast(root.Position, offset - Vector3.new(0, 2.5, 0), params) ~= nil
end

-- Our own strike is heard at the moment the weapon lands, without waiting for the server. What it will hit is
-- looked up now, before the server can have broken it.
local function strikeAtContact(tool: Tool, weaponId: string, root: BasePart, impact: Vector3, cooldown: number)
	local weapon = WeaponData[weaponId]
	local target = weapon and Strikes.FindTarget(impact, weapon.Radius)
	local struck = target ~= nil or hitsGround(root, impact)
	local contact = Strikes.ContactTime(cooldown, false)
	local swing = Strikes.NoteSwing(weaponId, impact, contact, struck)
	if not struck then
		return
	end
	task.delay(contact, function()
		if activeTool ~= tool or SiegeState.Seated or VehicleState.Current then
			swing.Struck = false -- interrupted, so leave it to the server's reply
			return
		end
		local position = if target then target.Position else impact
		Strikes.PlayStrike(if target then target.Material else nil, position, player.UserId, weaponId)
		if target then
			swing.Puffed = true
			VFXController.Puff(target.Position, target.Color, target.Material, 0)
		end
		VFXController.Shake(if target then 0.12 else 0.07, 0.12)
	end)
end

local function attack()
	local tool = activeTool
	local character = player.Character
	if SiegeState.Seated or VehicleState.Current or not tool or not character or tool.Parent ~= character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end

	local cooldown = cooldownOf(tool)
	local now = os.clock()
	if now - lastAttackTime < cooldown then
		return
	end
	lastAttackTime = now

	local ranged = tool:GetAttribute("AimMode") == "Mouse"
	local id = tool:GetAttribute("WeaponId")
	local weaponId = if typeof(id) == "string" then id else "sledgehammer"
	local impact: Vector3
	if ranged then
		impact = aimPosition(character, root)
		local muzzle = tool:FindFirstChild("Muzzle", true)
		local from = if muzzle and muzzle:IsA("Attachment") then muzzle.WorldPosition else root.Position
		local color = if weaponId == "plasma_annihilator"
			then Color3.fromRGB(0, 180, 255)
			else Color3.fromRGB(255, 140, 40)
		VFXController.Tracer(from, impact, color)
		-- The explosion is the strike; it waits for the shot to arrive
		Strikes.NoteSwing(weaponId, impact, Strikes.ContactTime(cooldown, true), true)
	else
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		local direction = if flat.Magnitude > 0 then flat.Unit else Vector3.new(0, 0, -1)
		impact = root.Position + direction * Constants.Combat.MeleeReach
		strikeAtContact(tool, weaponId, root, impact, cooldown)
	end

	playSwing(character, tool, ranged, cooldown)
	playWeaponSound(weaponId, root, cooldown)
	attackRemote:FireServer(CFrame.new(impact))
end

-- Keeps attacking while the button, key, trigger or finger stays down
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
			if tool and isHeld() and os.clock() - lastAttackTime >= cooldownOf(tool) then
				attack()
			end
		end
		looping = false
	end)
end

local function stopAttacking()
	holding = false
end

-- The touch swing button, and the centre crosshair for launchers aimed by touch or gamepad
local function setAimControls()
	-- A siege engine brings its own fire button and reticle
	local tool = if SiegeState.Seated or VehicleState.Current then nil else activeTool
	touchButton.Visible = tool ~= nil and UserInputService.TouchEnabled
	crosshair.Visible = tool ~= nil
		and tool:GetAttribute("AimMode") == "Mouse"
		and (UserInputService.TouchEnabled or usingGamepad())
end

local function releaseTool()
	stopWeaponLoop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	stopAttacking()
	buttonHeld = false
	resetSwing()
	activeTool = nil
	setAimControls()
end

local function equipTool(tool: Tool)
	if not tool:GetAttribute("IsDestructionWeapon") then
		return
	end
	releaseTool()
	if not tool:GetAttribute("AimMode") then
		local weaponId = tool:GetAttribute("WeaponId")
		if typeof(weaponId) == "string" and WeaponData[weaponId] then
			tool:SetAttribute("AimMode", WeaponData[weaponId].AimMode)
		end
	end
	activeTool = tool
	table.insert(connections, tool.Activated:Connect(startAttacking))
	table.insert(connections, tool.Deactivated:Connect(stopAttacking))
	setAimControls()
end

local function onCharacter(character: Model)
	releaseTool()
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
			table.insert(characterConnections, humanoid.Died:Connect(stopWeaponLoop))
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

function CombatController.Init()
	attackRemote = ReplicatedStorage:WaitForChild(Constants.Remotes.RequestAttack) :: RemoteEvent
	buildTouchControls()
	UserInputService.LastInputTypeChanged:Connect(setAimControls)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			lastTouch = Vector2.new(input.Position.X, input.Position.Y)
			heldInputs[input] = true
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
			heldInputs[input] = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		heldInputs[input] = nil
	end)

	if player.Character then
		onCharacter(player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	-- Weapons are put away the moment the player takes the controls of anything
	local function onTakeControls()
		stopAttacking()
		buttonHeld = false
		resetSwing()
		stopWeaponLoop()
		setAimControls()
	end
	SiegeState.onSeat(onTakeControls)
	VehicleState.onChanged(onTakeControls)
	SiegeController.Init()
end

return CombatController
