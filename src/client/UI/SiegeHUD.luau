--!strict
-- The small panel shown while an engine is out: name, countdown, reload bar and Dismiss.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local SiegeState = require(script.Parent.Parent.SiegeState)
local VehicleState = require(script.Parent.Parent.VehicleState)
local Theme = require(script.Parent.Theme)

local LOW_SECONDS = 30
local LOW_COLOR = Color3.fromRGB(255, 90, 70)

local SiegeHUD = {}

SiegeHUD.Height = 112

-- Fills the frame the HUD has placed, and shows it only while an engine is out
function SiegeHUD.Build(frame: Frame)
	local name = Theme.label(frame, "", 15, Theme.Parchment, Theme.TitleFont)
	name.Position = UDim2.fromOffset(8, 4)
	name.Size = UDim2.new(1, -16, 0, 18)

	local time = Theme.label(frame, "", 24, Theme.Gold, Theme.NumberFont)
	time.Position = UDim2.fromOffset(8, 22)
	time.Size = UDim2.new(1, -16, 0, 26)

	local track, fill = Theme.bar(frame)
	track.Position = UDim2.fromOffset(10, 51)
	track.Size = UDim2.new(1, -20, 0, 8)

	local dismiss = Theme.button(frame, { Text = "Dismiss", Color = Theme.Red, OnClick = SiegeState.Dismiss })
	dismiss.Position = UDim2.fromOffset(8, 62)
	dismiss.Size = UDim2.new(1, -16, 0, 44)

	local function update()
		local id = SiegeState.ActiveId()
		local info = id and SiegeData.Engines[id]
		-- Only one vehicle panel shows at a time
		frame.Visible = info ~= nil and VehicleState.Current == nil
		if not id or not info then
			return
		end
		local remaining = SiegeState.Remaining(id)
		name.Text = info.Name
		time.Text = SiegeState.formatTime(remaining)
		time.TextColor3 = if remaining < LOW_SECONDS then LOW_COLOR else Theme.Gold
		local reload = SiegeState.ReloadFraction()
		fill.Size = UDim2.fromScale(reload, 1)
		fill.BackgroundColor3 = if reload >= 1 then Theme.Green else Theme.Brass
	end

	frame.Visible = false
	RunService.Heartbeat:Connect(update)
end

return SiegeHUD
