--!strict
-- Always-on screen: purse, menu buttons, combo meter, contract tracker, event and zone banners.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local SiegeState = require(script.Parent.Parent.SiegeState)
local SoundController = require(script.Parent.Parent.SoundController)
local Contracts = require(script.Parent.Contracts)
local Rewards = require(script.Parent.Rewards)
local SiegeHUD = require(script.Parent.SiegeHUD)
local State = require(script.Parent.State)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local NARROW_WIDTH = 600
local BUTTON_WIDTH = 50

local HUD = {}

local player = Players.LocalPlayer
local screen: ScreenGui
local scales: { UIScale } = {}

local purse: Frame
local buttonRow: Frame
local buttonList: UIListLayout
local menuButtons: { TextButton } = {}
local siegeButton: TextButton
local siegeFrame: Frame
local banner: Frame
local bannerLabel: TextLabel
local comboFrame: Frame
local comboLabel: TextLabel
local comboFill: Frame
local comboTween: Tween? = nil
local tracker: TextButton
local trackerRows: Frame
local zoneLabel: TextLabel
local eventToken = 0
local zoneToken = 0

local function scaled(object: GuiObject)
	local scale = Instance.new("UIScale")
	scale.Parent = object
	table.insert(scales, scale)
end

local function panelFrame(anchor: Vector2, size: UDim2): Frame
	local frame = Theme.frame(screen)
	frame.AnchorPoint = anchor
	frame.Size = size
	Theme.stroke(frame, Theme.Brass, 2)
	scaled(frame)
	return frame
end

-- Portrait phones get wider, better spaced buttons, shrinking only as far as the screen forces
local function layoutButtons(width: number, narrow: boolean)
	local shown = 0
	for _, button in menuButtons do
		if button.Visible then
			shown += 1
		end
	end
	if shown == 0 then
		return
	end
	local gap = if narrow then 8 else 4
	local each = BUTTON_WIDTH
	if narrow then
		each = math.min(58, math.floor((width - 16 - (shown - 1) * gap) / shown))
	end
	buttonList.Padding = UDim.new(0, gap)
	for _, button in menuButtons do
		button.Size = UDim2.fromOffset(each, 44)
	end
	buttonRow.Size = UDim2.fromOffset(shown * each + (shown - 1) * gap, 44)
end

-- Narrow (portrait phone) screens stack everything down the page; wider ones use the corners and centre
local function layout()
	local size = screen.AbsoluteSize
	local narrow = size.X < NARROW_WIDTH
	local factor = math.clamp(math.min(size.X / 1100, size.Y / 620), 1, 1.5)
	for _, scale in scales do
		scale.Scale = factor
	end

	local function at(x: number, xOffset: number, y: number): UDim2
		return UDim2.new(x, xOffset, 0, y * factor)
	end
	purse.Position = at(0, 8, 4)
	buttonRow.Position = at(0, 8, 54)
	layoutButtons(size.X, narrow)
	-- Left of the tracker on phones, under the buttons elsewhere
	siegeFrame.Position = at(0, 8, if narrow then 190 else 106)
	siegeFrame.Size = UDim2.fromOffset(if narrow then math.clamp(size.X - 200, 130, 170) else 170, SiegeHUD.Height)
	if narrow then
		banner.Position = at(0.5, 0, 104)
		comboFrame.Position = at(0.5, 0, 142)
		tracker.Position = at(1, -8, 190)
		tracker.Size = UDim2.fromOffset(176, 110)
		zoneLabel.Position = UDim2.fromScale(0.5, 0.5)
	else
		banner.Position = at(0.5, 0, 4)
		comboFrame.Position = at(0.5, 0, 42)
		tracker.Position = at(1, -8, 4)
		tracker.Size = UDim2.fromOffset(196, 110)
		zoneLabel.Position = UDim2.fromScale(0.5, 0.36)
	end
end

local function buildPurse()
	purse = panelFrame(Vector2.zero, UDim2.fromOffset(176, 44))
	local label = Theme.label(purse, "$0", 22, Theme.Gold, Theme.NumberFont)
	label.Position = UDim2.fromOffset(10, 2)
	label.Size = UDim2.new(1, -20, 1, -4)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.Parent = label

	local counter = Instance.new("NumberValue")
	local counting: Tween? = nil
	counter.Changed:Connect(function(value: number)
		label.Text = "$" .. Theme.formatNumber(value + 0.5)
	end)
	local function count(value: number, previous: number)
		if counting then
			counting:Cancel()
		end
		local tween = TweenService:Create(counter, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Value = value })
		counting = tween
		tween:Play()
		if value > previous and previous > 0 then
			SoundController.Play("Cash")
		end
	end
	State.onDollars(count)
	count(State.Dollars, 0)
end

local function buildButtons()
	buttonRow = Instance.new("Frame")
	buttonRow.BackgroundTransparency = 1
	buttonRow.Parent = screen
	scaled(buttonRow)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = buttonRow
	buttonList = list

	local order = 0
	local function add(text: string, color: Color3, onClick: () -> ()): TextButton
		order += 1
		local button = Theme.button(buttonRow, { Text = text, Color = color, OnClick = onClick })
		button.LayoutOrder = order
		button.Size = UDim2.fromOffset(BUTTON_WIDTH, 44)
		table.insert(menuButtons, button)
		return button
	end

	add("Shop", Theme.Oak, Store.Toggle)
	add("Quests", Theme.Oak, Contracts.Toggle)
	local daily = add("Daily", Theme.Oak, function()
		Rewards.Toggle("Daily")
	end)
	add("Rebirth", Theme.Oak, function()
		Rewards.Toggle("Rebirth")
	end)
	local mute: TextButton
	mute = add("Sound", Theme.Oak, function()
		SoundController.SetMuted(not SoundController.IsMuted())
		mute.Text = if SoundController.IsMuted() then "Muted" else "Sound"
		mute.BackgroundColor3 = if SoundController.IsMuted() then Theme.Grey else Theme.Oak
	end)

	siegeButton = add("Siege", Theme.Blue, function()
		Store.Open("Siege")
	end)
	siegeButton.Visible = false

	task.spawn(function()
		while true do
			daily.BackgroundColor3 = if Rewards.DailyReady() then Theme.Green else Theme.Oak
			task.wait(2)
		end
	end)
end

local function buildCombo()
	comboFrame = panelFrame(Vector2.new(0.5, 0), UDim2.fromOffset(160, 42))
	comboFrame.Visible = false
	comboLabel = Theme.label(comboFrame, "", 18, Theme.Gold, Theme.TitleFont)
	comboLabel.Position = UDim2.fromOffset(6, 3)
	comboLabel.Size = UDim2.new(1, -12, 0, 24)
	local track, fill = Theme.bar(comboFrame)
	track.Position = UDim2.new(0, 8, 1, -12)
	track.Size = UDim2.new(1, -16, 0, 6)
	comboFill = fill
end

local function onCombo(hits: number, multiplier: number, windowSeconds: number)
	if comboTween then
		comboTween:Cancel()
		comboTween = nil
	end
	comboFrame.Visible = hits > 0
	if hits <= 0 then
		return
	end
	comboLabel.Text = string.format("%d hit combo  x%.1f", hits, multiplier)
	comboFill.Size = UDim2.fromScale(1, 1)
	local tween = TweenService:Create(
		comboFill,
		TweenInfo.new(windowSeconds, Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(0, 1) }
	)
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			comboFrame.Visible = false
		end
	end)
	comboTween = tween
	tween:Play()
end

local function buildBanners()
	banner = panelFrame(Vector2.new(0.5, 0), UDim2.fromOffset(236, 34))
	banner.Visible = false
	bannerLabel = Theme.label(banner, "", 15, Theme.Gold, Theme.TitleFont)
	bannerLabel.Position = UDim2.fromOffset(4, 0)
	bannerLabel.Size = UDim2.new(1, -8, 1, 0)
	bannerLabel.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 15
	limit.Parent = bannerLabel

	zoneLabel = Theme.label(screen, "", 30, Theme.Parchment, Theme.TitleFont)
	zoneLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	zoneLabel.Size = UDim2.new(1, -24, 0, 48)
	zoneLabel.TextTransparency = 1
	zoneLabel.TextStrokeColor3 = Theme.OakDark
	zoneLabel.TextStrokeTransparency = 1
end

local function onEvent(info: Types.EventInfo)
	eventToken += 1
	local token = eventToken
	banner.Visible = info.Active
	if not info.Active then
		return
	end
	task.spawn(function()
		while token == eventToken do
			local remaining = math.ceil(info.EndsAt - workspace:GetServerTimeNow())
			if remaining <= 0 then
				banner.Visible = false
				return
			end
			bannerLabel.Text = string.format(
				"x%s in %s  %d:%02d",
				tostring(info.Multiplier),
				info.ZoneName,
				remaining // 60,
				remaining % 60
			)
			task.wait(0.25)
		end
	end)
end

local function zoneAt(position: Vector3): string?
	for _, zone in Constants.Zones do
		if
			position.X >= zone.MinX
			and position.X <= zone.MaxX
			and position.Z >= zone.MinZ
			and position.Z <= zone.MaxZ
		then
			return zone.Name
		end
	end
	return nil
end

local function showZone(name: string)
	zoneToken += 1
	local token = zoneToken
	zoneLabel.Text = name
	TweenService:Create(zoneLabel, TweenInfo.new(0.5), { TextTransparency = 0, TextStrokeTransparency = 0.2 }):Play()
	task.delay(2.5, function()
		if token == zoneToken then
			TweenService:Create(zoneLabel, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
	end)
end

local function watchZones()
	local current: string? = nil
	while true do
		task.wait(0.5)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local name = zoneAt(root.Position)
			if name and name ~= current then
				current = name
				showZone(name)
			end
		end
	end
end

local function buildTracker()
	tracker = Instance.new("TextButton")
	tracker.Text = ""
	tracker.AnchorPoint = Vector2.new(1, 0)
	tracker.BackgroundColor3 = Theme.OakDark
	tracker.BackgroundTransparency = 0.25
	tracker.BorderSizePixel = 0
	tracker.Parent = screen
	Theme.corner(tracker)
	Theme.stroke(tracker, Theme.Brass, 1.5)
	scaled(tracker)
	tracker.Activated:Connect(Contracts.Toggle)

	trackerRows = Instance.new("Frame")
	trackerRows.BackgroundTransparency = 1
	trackerRows.Position = UDim2.fromOffset(8, 5)
	trackerRows.Size = UDim2.new(1, -16, 1, -10)
	trackerRows.Parent = tracker
end

local function updateTracker()
	trackerRows:ClearAllChildren()
	local data = State.Data
	local quests = data and data.Quests
	if not quests or #quests == 0 then
		local label = Theme.label(trackerRows, "No contracts yet", 13)
		label.Size = UDim2.fromScale(1, 1)
		return
	end
	for index = 1, math.min(#quests, Constants.Quests.ActiveCount) do
		local quest = quests[index]
		local y = (index - 1) * 34
		local title = Theme.label(trackerRows, quest.Title, 11)
		title.Position = UDim2.fromOffset(0, y)
		title.Size = UDim2.new(1, 0, 0, 20)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local track, fill = Theme.bar(trackerRows)
		track.Position = UDim2.fromOffset(0, y + 23)
		track.Size = UDim2.new(1, 0, 0, 6)
		fill.Size = UDim2.fromScale(if quest.Goal > 0 then math.clamp(quest.Progress / quest.Goal, 0, 1) else 0, 1)
	end
end

-- The Siege button shows while rented time is waiting and nothing is out
local function updateSiegeButton()
	local unused = false
	if not SiegeState.ActiveId() then
		for id in SiegeData.Engines do
			if SiegeState.Remaining(id) > 0 then
				unused = true
				break
			end
		end
	end
	if siegeButton.Visible ~= unused then
		siegeButton.Visible = unused
		layout()
	end
end

function HUD.Init()
	screen = Instance.new("ScreenGui")
	screen.Name = "DestructionHUD"
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = player:WaitForChild("PlayerGui")

	buildPurse()
	buildButtons()
	buildBanners()
	buildCombo()
	buildTracker()
	updateTracker()
	State.onData(updateTracker)
	siegeFrame = panelFrame(Vector2.zero, UDim2.fromOffset(170, SiegeHUD.Height))
	SiegeHUD.Build(siegeFrame)

	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	SiegeState.onStatus(updateSiegeButton)
	State.onData(updateSiegeButton)
	updateSiegeButton()
	task.spawn(watchZones)

	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.ComboChanged) :: RemoteEvent
		remote.OnClientEvent:Connect(onCombo)
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.EventChanged) :: RemoteEvent
		remote.OnClientEvent:Connect(onEvent)
	end)
end

return HUD
