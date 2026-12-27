--!strict
-- Short messages stacked above the hotbar. Also shows the server's NotifyMessage remote.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SoundController = require(script.Parent.Parent.SoundController)
local Theme = require(script.Parent.Theme)

local MAX_TOASTS = 3
local LIFETIME = 3
local DEFAULT_OFFSET = 78 -- above the hotbar

local Toasts = {}

local holder: Frame
local bottomOffset = DEFAULT_OFFSET
local order = 0
local recent: { [string]: number } = {}

function Toasts.Show(message: string, kind: string?)
	local now = os.clock()
	if not holder or now - (recent[message] or -10) < 1 then
		return
	end
	recent[message] = now

	local existing: { Frame } = {}
	for _, child in holder:GetChildren() do
		if child:IsA("Frame") then
			table.insert(existing, child)
		end
	end
	table.sort(existing, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for index = 1, #existing - MAX_TOASTS + 1 do
		existing[index]:Destroy()
	end

	local color = if kind == "error" then Theme.Red elseif kind == "success" then Theme.Green else Theme.OakDark
	order += 1
	local toast = Theme.frame(holder, color)
	toast.LayoutOrder = order
	toast.Size = UDim2.new(1, 0, 0, 40)
	Theme.stroke(toast, Theme.Brass, 1.5)
	local label = Theme.label(toast, message, 13, Theme.Parchment)
	label.Position = UDim2.fromOffset(8, 2)
	label.Size = UDim2.new(1, -16, 1, -4)
	label.TextWrapped = true

	if kind == "success" then
		SoundController.Play("Fanfare")
	end

	task.delay(LIFETIME, function()
		if toast.Parent then
			local info = TweenInfo.new(0.4)
			TweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(label, info, { TextTransparency = 1 }):Play()
			task.wait(0.4)
			toast:Destroy()
		end
	end)
end

-- Stacks the toasts this far above the bottom of the screen; nil puts them back above the hotbar
function Toasts.SetBottom(offset: number?)
	bottomOffset = offset or DEFAULT_OFFSET
	if holder then
		holder.Position = UDim2.new(0.5, 0, 1, -bottomOffset)
	end
end

function Toasts.Init()
	local screen = Instance.new("ScreenGui")
	screen.Name = "GameToasts"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 20
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -bottomOffset)
	holder.Size = UDim2.fromOffset(300, 136)
	holder.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder

	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.NotifyMessage) :: RemoteEvent
		remote.OnClientEvent:Connect(function(message: string, kind: string?)
			Toasts.Show(tostring(message), kind)
		end)
	end)
end

return Toasts
