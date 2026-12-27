--!strict
-- Modal windows. Only one is open at a time, and each one is resized to fit the screen.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local MAX_WIDTH = 600
local MAX_HEIGHT = 500
local COMPACT_WIDTH = 500

export type Panel = {
	Body: Frame,
	Open: () -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	IsCompact: () -> boolean,
	-- Runs when the panel opens and when the screen changes size while it is open
	OnRefresh: (() -> ())?,
}

local Panel = {}

local screen: ScreenGui
local backdrop: TextButton
local current: Panel? = nil
local closeButton: TextButton? = nil -- of the open panel

function Panel.Current(): Panel?
	return current
end

function Panel.CloseCurrent()
	if current then
		current.Close()
	end
end

local function usingGamepad(): boolean
	return string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad"
end

function Panel.new(title: string): Panel
	local window = Theme.frame(screen, Theme.Oak)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Visible = false
	window.Active = true
	window.ZIndex = 2
	Theme.stroke(window, Theme.Brass, 3)
	local scale = Instance.new("UIScale")
	scale.Parent = window

	local heading = Theme.label(window, title, 22, Theme.Gold, Theme.TitleFont)
	heading.Position = UDim2.fromOffset(16, 6)
	heading.Size = UDim2.new(1, -76, 0, 44)
	heading.TextXAlignment = Enum.TextXAlignment.Left

	local close = Theme.button(window, { Text = "X", Color = Theme.Red, OnClick = Panel.CloseCurrent })
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 6)
	close.Size = UDim2.fromOffset(44, 44)

	local body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(10, 54)
	body.Size = UDim2.new(1, -20, 1, -62)
	body.Parent = window

	local compact = false
	local function fit()
		local size = screen.AbsoluteSize
		local factor = math.clamp(math.min(size.X / 1100, size.Y / 620), 1, 1.5)
		local width = math.min(MAX_WIDTH, size.X / factor - 16)
		local height = math.min(MAX_HEIGHT, size.Y / factor - 16)
		scale.Scale = factor
		window.Size = UDim2.fromOffset(width, height)
		compact = width < COMPACT_WIDTH
	end

	local panel: Panel
	local function refresh()
		fit()
		if panel.OnRefresh then
			panel.OnRefresh()
		end
	end

	panel = {
		Body = body,
		Open = function()
			if current == panel then
				return
			end
			Panel.CloseCurrent()
			current = panel
			closeButton = close
			window.Visible = true
			backdrop.Visible = true
			refresh()
			if usingGamepad() then
				GuiService.SelectedObject = close
			end
		end,
		Close = function()
			window.Visible = false
			if current == panel then
				current = nil
				backdrop.Visible = false
				GuiService.SelectedObject = nil
			end
		end,
		IsOpen = function()
			return current == panel
		end,
		IsCompact = function()
			return compact
		end,
		OnRefresh = nil,
	}

	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if current == panel then
			refresh()
		end
	end)
	return panel
end

-- A vertical list that always scrolls to its last item
function Panel.list(parent: Instance): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Size = UDim2.fromScale(1, 1)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	-- A solid bar beside the cards, so it shows that there is more below
	list.ScrollBarThickness = 10
	list.ScrollBarImageColor3 = Theme.Gold
	list.ScrollBarImageTransparency = 0
	list.TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	list.MidImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	list.BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	list.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	list.Selectable = false
	list.Parent = parent

	local track = Theme.frame(parent, Theme.OakDark)
	track.AnchorPoint = Vector2.new(1, 0)
	track.Position = UDim2.fromScale(1, 0)
	track.Size = UDim2.new(0, 10, 1, 0)
	track.ZIndex = 0
	local function showTrack()
		track.Visible = list.AbsoluteCanvasSize.Y > list.AbsoluteWindowSize.Y + 1
	end
	list:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(showTrack)
	list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(showTrack)
	showTrack()

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = list
	return list
end

-- Empties a list before a rebuild. Call the returned function once the new items are in: with a gamepad it
-- selects the button that replaced the selected one, or else the close button.
function Panel.clear(list: ScrollingFrame): () -> ()
	local selected = GuiService.SelectedObject
	local name: string? = nil
	if usingGamepad() and selected and selected:IsDescendantOf(list) then
		name = selected.Name
	end
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	return function()
		if not name then
			return
		end
		local match = list:FindFirstChild(name, true)
		GuiService.SelectedObject = if match and match:IsA("GuiButton") and match.Selectable then match else closeButton
	end
end

function Panel.Init()
	screen = Instance.new("ScreenGui")
	screen.Name = "GamePanels"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 10
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	backdrop = Instance.new("TextButton")
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Selectable = false
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.5
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.Visible = false
	backdrop.Parent = screen
	backdrop.Activated:Connect(Panel.CloseCurrent)
end

return Panel
