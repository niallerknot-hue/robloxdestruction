--!strict
-- The one panel at the bottom of the screen for the cart, boat and balloon, and the station arrival banner. Their
-- controllers decide what it shows; only one of its modes shows at a time.
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local WIDTH = 420
-- Not scaled up on big screens: the strip stays thin, with 44 high buttons
local HEIGHTS = { Cart = 76, Boat = 76, Balloon = 76, Place = 52, Parked = 52 }
local HINT_HEIGHT = 16 -- the row the hint adds to the balloon's strip while it shows
local HINT_SECONDS = 10 -- how long the balloon's controls stay written out

export type Mode = "Cart" | "Boat" | "Balloon" | "Place" | "Parked"

export type Parts = {
	Cart: {
		Speed: TextLabel,
		Next: TextLabel,
		Forward: TextButton,
		Stop: TextButton,
		Back: TextButton,
		PickUp: TextButton,
		Fire: TextButton,
	},
	Boat: { Speed: TextLabel, Fire: TextButton, Leave: TextButton },
	Balloon: {
		Height: TextLabel,
		Health: Frame,
		HealthText: TextLabel,
		Up: TextButton,
		Down: TextButton,
		Drop: TextButton,
		Reload: Frame,
		Weapon: TextButton,
		Controls: TextLabel,
	},
	Place: TextLabel,
	Parked: { Text: TextLabel, PickUp: TextButton },
}

local VehicleHUD = {}

local parts: Parts? = nil
local panels: { [string]: Frame } = {}
local shown: Mode? = nil
local hint: TextLabel
local hintToken = 0
local hotbarHidden = false
local banner: TextLabel
local bannerToken = 0

function VehicleHUD.InputKind(): "Touch" | "Gamepad" | "Keyboard"
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(last.Name, "Gamepad", 1, true) then
		return "Gamepad"
	elseif last == Enum.UserInputType.None and UserInputService.TouchEnabled then
		return "Touch"
	end
	return "Keyboard"
end

-- Driving or flying: the strip takes the bottom edge, where the weapon hotbar was
local function driving(mode: Mode?): boolean
	return mode == "Cart" or mode == "Boat" or mode == "Balloon"
end

local function layout()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local bottom = if driving(shown) then 8 else 74 -- the other modes sit above the hotbar
	local width = math.min(WIDTH, viewport.X - 16)
	if UserInputService.TouchEnabled then
		if viewport.X < 600 then
			bottom = 96 -- no room between the thumbstick and jump button, so above them
		else
			-- Between the thumbstick and the jump button, which are bigger on tablets
			local side = if math.min(viewport.X, viewport.Y) > 500 then 180 else 112
			width = math.min(WIDTH, viewport.X - side * 2)
		end
	end
	for _, panel in panels do
		panel.Position = UDim2.new(0.5, 0, 1, -bottom)
		panel.Size = UDim2.fromOffset(width, panel.Size.Y.Offset)
	end
	Toasts.SetBottom(if shown then bottom + HEIGHTS[shown :: Mode] + 6 else nil)
end

local function panel(screen: ScreenGui, mode: Mode): Frame
	local frame = Theme.frame(screen)
	frame.Name = mode
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHTS[mode])
	frame.Visible = false
	Theme.stroke(frame)
	panels[mode] = frame
	return frame
end

-- A label placed by shares of the panel's width
local function label(parent: Instance, from: number, share: number, y: number, height: number, size: number): TextLabel
	local made = Theme.label(parent, "", size, Theme.Parchment)
	made.Position = UDim2.new(from, 8, 0, y)
	made.Size = UDim2.new(share, -12, 0, height)
	return made
end

-- A button across part of the panel: from and share are fractions of its width
local function button(parent: Instance, name: string, color: Color3, from: number, share: number, y: number): TextButton
	local made = Theme.button(parent, { Text = name, Color = color })
	made.Name = name
	made.Position = UDim2.new(from, 3, 0, y)
	made.Size = UDim2.new(share, -6, 0, 44)
	return made
end

-- Held to keep firing, so the gun's controller listens for the press itself
local function fireButton(parent: Instance, from: number, share: number): TextButton
	local made = button(parent, "Fire", Theme.Red, from, share, 28)
	made.Selectable = false
	return made
end

local function title(parent: Instance, text: string, share: number)
	local made = label(parent, 0, share, 4, 20, 14)
	made.Font = Theme.TitleFont
	made.Text = text
	made.TextXAlignment = Enum.TextXAlignment.Left
end

local function figure(parent: Instance, from: number): TextLabel
	local made = label(parent, from, 1 - from, 4, 20, 13)
	made.TextColor3 = Theme.Gold
	made.Font = Theme.NumberFont
	made.TextXAlignment = Enum.TextXAlignment.Right
	return made
end

local function build(): Parts
	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleHUD"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 6
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- A line of facts, then a row of buttons
	local cart = panel(screen, "Cart")
	title(cart, "Rail Cart", 0.2)
	local nextStation = label(cart, 0.2, 0.58, 4, 20, 12)
	nextStation.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 12
	limit.MinTextSize = 8
	limit.Parent = nextStation
	local speed = figure(cart, 0.78)
	local back = button(cart, "Back", Theme.Blue, 0.01, 0.2, 28)
	local stop = button(cart, "Stop", Theme.Grey, 0.21, 0.19, 28)
	local forward = button(cart, "Forward", Theme.Green, 0.4, 0.23, 28)
	local pickUp = button(cart, "Pick up", Theme.OakDark, 0.63, 0.16, 28)
	local cartFire = fireButton(cart, 0.79, 0.2)

	local boat = panel(screen, "Boat")
	title(boat, "Rowboat", 0.4)
	local boatSpeed = figure(boat, 0.6)
	local leave = button(boat, "Leave", Theme.OakDark, 0.01, 0.49, 28)
	local boatFire = fireButton(boat, 0.5, 0.49)

	local balloon = panel(screen, "Balloon")
	title(balloon, "Balloon", 0.2)
	local track, health = Theme.bar(balloon, Theme.Green)
	track.Position = UDim2.new(0.2, 4, 0, 6)
	track.Size = UDim2.new(0.56, -8, 0, 16)
	local healthText = Theme.label(track, "", 11, Theme.Parchment, Theme.NumberFont)
	healthText.Size = UDim2.fromScale(1, 1)
	healthText.ZIndex = 2
	local height = figure(balloon, 0.76)
	local up = button(balloon, "Up", Theme.Green, 0.01, 0.2, 28)
	local down = button(balloon, "Down", Theme.Blue, 0.21, 0.2, 28)
	-- Held to keep dropping, like the guns' Fire
	local drop = button(balloon, "Drop", Theme.Red, 0.41, 0.27, 28)
	drop.Selectable = false
	-- Fills along the bottom of the button while the next one is readied
	local reload = Theme.frame(drop, Theme.Gold)
	reload.Position = UDim2.new(0, 0, 1, 1)
	reload.Visible = false
	local weapon = button(balloon, "Weapon", Theme.OakDark, 0.68, 0.31, 28)
	weapon.Selectable = false
	-- The controls have a thin row of their own under the buttons
	hint = label(balloon, 0, 1, 74, 16, 11)
	hint.TextScaled = true
	local hintLimit = Instance.new("UITextSizeConstraint")
	hintLimit.MaxTextSize = 11
	hintLimit.MinTextSize = 7
	hintLimit.Parent = hint

	local place = panel(screen, "Place")
	local placeText = label(place, 0, 1, 2, 48, 12)
	placeText.TextWrapped = true

	local parked = panel(screen, "Parked")
	local parkedText = label(parked, 0, 0.62, 4, 44, 12)
	parkedText.TextWrapped = true
	local parkedPickUp = button(parked, "Pick up cart", Theme.OakDark, 0.62, 0.37, 4)

	banner = Theme.label(screen, "", 24, Theme.Gold, Theme.TitleFont)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.fromScale(0.5, 0.3)
	banner.Size = UDim2.fromOffset(300, 38)
	banner.BackgroundColor3 = Theme.OakDark
	banner.TextScaled = true
	banner.Visible = false
	Theme.corner(banner)

	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
	layout()

	return {
		Cart = {
			Speed = speed,
			Next = nextStation,
			Forward = forward,
			Stop = stop,
			Back = back,
			PickUp = pickUp,
			Fire = cartFire,
		},
		Boat = { Speed = boatSpeed, Fire = boatFire, Leave = leave },
		Balloon = {
			Height = height,
			Health = health,
			HealthText = healthText,
			Up = up,
			Down = down,
			Drop = drop,
			Reload = reload,
			Weapon = weapon,
			Controls = hint,
		},
		Place = placeText,
		Parked = { Text = parkedText, PickUp = parkedPickUp },
	}
end

-- The labels and buttons, built on first use
function VehicleHUD.Get(): Parts
	local made = parts or build()
	parts = made
	return made
end

-- Weapons can't be used while driving or flying, so their hotbar makes way for the strip
local function setHotbar(hidden: boolean)
	if hidden ~= hotbarHidden then
		hotbarHidden = hidden
		pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, not hidden)
		end)
	end
end

-- The controls are written out when the pilot takes the helm, then fade
local function showHint()
	hintToken += 1
	local token = hintToken
	hint.TextTransparency = 0
	hint.Visible = true
	local balloon = panels.Balloon
	balloon.Size = UDim2.new(balloon.Size.X, UDim.new(0, HEIGHTS.Balloon + HINT_HEIGHT))
	task.delay(HINT_SECONDS, function()
		if token == hintToken then
			TweenService:Create(hint, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
			task.wait(0.6)
			if token == hintToken then
				hint.Visible = false
				balloon.Size = UDim2.new(balloon.Size.X, UDim.new(0, HEIGHTS.Balloon))
			end
		end
	end)
end

local function setShown(mode: Mode?)
	if shown == mode then
		return
	end
	shown = mode
	for name, frame in panels do
		frame.Visible = name == mode
	end
	setHotbar(driving(mode))
	if mode == "Balloon" then
		showHint()
	end
	layout()
end

function VehicleHUD.Show(mode: Mode)
	VehicleHUD.Get()
	setShown(mode)
end

-- Hides the panel only if it is showing this mode
function VehicleHUD.Hide(mode: Mode)
	if shown == mode then
		setShown(nil)
	end
end

function VehicleHUD.Banner(message: string)
	VehicleHUD.Get()
	bannerToken += 1
	local token = bannerToken
	banner.Text = message
	banner.TextTransparency = 0
	banner.BackgroundTransparency = 0.15
	banner.Visible = true
	task.delay(2.5, function()
		if token ~= bannerToken then
			return
		end
		local info = TweenInfo.new(0.4)
		TweenService:Create(banner, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.4)
		if token == bannerToken then
			banner.Visible = false
		end
	end)
end

return VehicleHUD
