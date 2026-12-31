--!strict
-- Daily reward and rebirth.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Panel = require(script.Parent.Panel)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local CONFIRM_SECONDS = 4

local Rewards = {}

local panel: Panel.Panel
local list: ScrollingFrame
local busy = false
local confirmUntil = 0
local dailyLabel: TextLabel? = nil
local dailyShownReady = true
local focus = "Daily" -- which half the player asked for: "Daily" or "Rebirth"

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Seconds until the daily reward can be claimed, or nil when there is no data to tell
local function dailyWait(): number?
	local data = State.Data
	local daily = data and data.Daily
	if not daily then
		return nil
	end
	if daily.LastClaim <= 0 then
		return 0
	end
	return math.max(daily.LastClaim + Constants.Daily.CooldownSeconds - now(), 0)
end

function Rewards.DailyReady(): boolean
	return dailyWait() == 0
end

local function invoke(remoteName: string)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local remote = ReplicatedStorage:FindFirstChild(remoteName)
		if remote and remote:IsA("RemoteFunction") then
			local ok, result = pcall(function()
				return remote:InvokeServer()
			end)
			if ok and type(result) == "table" then
				Toasts.Show(tostring(result.Message), if result.Success then "success" else "error")
			else
				Toasts.Show("Something went wrong. Try again.", "error")
			end
		else
			Toasts.Show("Not available on this server yet.", "error")
		end
		busy = false
	end)
end

local function formatWait(seconds: number): string
	local total = math.ceil(seconds)
	return string.format("%dh %02dm %02ds", total // 3600, total % 3600 // 60, total % 60)
end

-- Returns the card text and whether the reward can be claimed
local function dailyText(): (string, boolean)
	local data = State.Data
	local daily = data and data.Daily
	local waiting = dailyWait()
	local streak = 1
	if daily and daily.LastClaim > 0 and now() - daily.LastClaim <= Constants.Daily.StreakResetSeconds then
		streak = daily.Streak + 1
	end
	local rewards = Constants.Daily.Rewards
	local description = if daily
		then string.format("Day %d reward: $%s.", streak, Theme.formatNumber(rewards[math.min(streak, #rewards)]))
		else "Claim once a day. A longer streak pays more."
	if waiting and waiting > 0 then
		description ..= " Ready in " .. formatWait(waiting) .. "."
	end
	return description, waiting == nil or waiting <= 0
end

local function dailyCard(): Frame
	local description, ready = dailyText()

	local card = Theme.card(list, {
		Title = "Daily Reward",
		Description = description,
		Compact = panel.IsCompact(),
		Buttons = {
			{
				Text = if ready then "Claim" else "Come back later",
				Color = if ready then Theme.Green else Theme.Grey,
				Disabled = not ready,
				OnClick = function()
					invoke(Constants.Remotes.ClaimDaily)
				end,
			},
		},
	})
	card.LayoutOrder = 1
	local label = card:FindFirstChild("Description")
	dailyLabel = if label and label:IsA("TextLabel") then label else nil
	dailyShownReady = ready
	return card
end

local function populate()
	local scroll = list.CanvasPosition
	local restoreSelection = Panel.clear(list)
	local daily = dailyCard()

	local data = State.Data
	local rebirths = data and data.Rebirths or 0
	local cost = math.floor(Constants.Rebirth.BaseCost * Constants.Rebirth.CostGrowth ^ rebirths)
	local confirming = os.clock() < confirmUntil
	local card = Theme.card(list, {
		Key = "Rebirth",
		Title = string.format("Rebirth (%d so far)", rebirths),
		Description = string.format(
			"Costs $%s and resets dollars to 0. Keeps your gear and crew. +%d%% earnings each time.",
			Theme.formatNumber(cost),
			math.floor(Constants.Rebirth.BonusPerRebirth * 100)
		),
		Progress = State.Dollars / cost,
		Compact = panel.IsCompact(),
		Buttons = {
			{
				Text = if confirming then "Confirm?" else "Rebirth",
				Color = if confirming then Theme.Red elseif State.Dollars >= cost then Theme.Blue else Theme.Grey,
				OnClick = function()
					if os.clock() < confirmUntil then
						confirmUntil = 0
						invoke(Constants.Remotes.RequestRebirth)
					else
						confirmUntil = os.clock() + CONFIRM_SECONDS
					end
					populate()
				end,
			},
		},
	})
	card.LayoutOrder = 2
	Theme.stroke(if focus == "Daily" then daily else card, Theme.Gold, 3)
	restoreSelection()
	list.CanvasPosition = scroll
end

-- Brings the half that was asked for into view. Card positions are only known a frame after building.
local function showFocus()
	task.spawn(function()
		task.wait()
		if not panel.IsOpen() then
			return
		end
		for _, child in list:GetChildren() do
			if child:IsA("Frame") and child.LayoutOrder == (if focus == "Daily" then 1 else 2) then
				local offset = child.AbsolutePosition.Y - list.AbsolutePosition.Y
				list.CanvasPosition = Vector2.new(0, math.max(list.CanvasPosition.Y + offset - 4, 0))
				local button = child:FindFirstChildWhichIsA("TextButton")
				if GuiService.SelectedObject and button and button.Selectable then
					GuiService.SelectedObject = button
				end
			end
		end
	end)
end

-- Both HUD buttons open this panel; each closes it again if its half is already the one shown
function Rewards.Toggle(which: "Daily" | "Rebirth")
	if panel.IsOpen() and focus == which then
		panel.Close()
		return
	end
	focus = which
	if panel.IsOpen() then
		populate()
	else
		panel.Open()
	end
	showFocus()
end

function Rewards.Init()
	panel = Panel.new("Rewards and Rebirth")
	panel.OnRefresh = populate
	list = Panel.list(panel.Body)

	local function refreshIfOpen()
		if panel.IsOpen() then
			populate()
		end
	end
	State.onData(refreshIfOpen)
	State.onDollars(refreshIfOpen)

	-- Ticks the countdown in place, and rebuilds only when a button has to change
	task.spawn(function()
		local wasConfirming = false
		while true do
			task.wait(1)
			local confirming = os.clock() < confirmUntil
			if panel.IsOpen() then
				local description, ready = dailyText()
				if ready ~= dailyShownReady or confirming ~= wasConfirming then
					populate()
				elseif dailyLabel then
					dailyLabel.Text = description
				end
			end
			wasConfirming = confirming
		end
	end)
end

return Rewards
