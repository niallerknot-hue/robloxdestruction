--!strict
-- What this client knows about its weapons' readiness, the small indicator that shows it and the barrel button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local WeaponData = require(Shared:WaitForChild("WeaponData"))
local Theme = require(script.Parent.UI.Theme)

local WeaponHUD = {}

local statuses: { [string]: Types.WeaponStatus } = {}
local weaponId: string? = nil
local level = 1
local barrelLevel = 1
local charge: number? = nil

local screen: ScreenGui
local chip: Frame
local label: TextLabel
local fill: Frame
local boom: TextButton

local function now(): number
	return workspace:GetServerTimeNow()
end

function WeaponHUD.Remaining(id: string): number
	local status = statuses[id]
	return if status then math.max(status.ReadyAt - now(), 0) else 0
end

function WeaponHUD.IsReady(id: string): boolean
	return WeaponHUD.Remaining(id) <= 0
end

-- Assumed until the server says otherwise, so a second press doesn't play the move again
function WeaponHUD.Expect(id: string, seconds: number)
	statuses[id] = { WeaponId = id, ReadyAt = now() + seconds }
end

-- Barrels in hand. Full until the server has said anything.
function WeaponHUD.Stock(): number
	local status = statuses.powder_barrels
	local count = WeaponData.Weapons.powder_barrels.Levels[barrelLevel].Count :: number
	return status and status.Stock or count
end

function WeaponHUD.Placed(): number
	local status = statuses.powder_barrels
	return status and status.Placed or 0
end

-- 0 to 1 while the hammer is charging, nil when it isn't
function WeaponHUD.SetCharge(fraction: number?)
	charge = fraction
end

function WeaponHUD.SetWeapon(id: string?, newLevel: number?)
	weaponId = id
	level = math.clamp(newLevel or 1, 1, WeaponData.MaxLevel)
	if id == "powder_barrels" then
		barrelLevel = level
	end
	if not id then
		charge = nil
	end
end

local function cooldownText(name: string, id: string, total: number): (string, number)
	local remaining = WeaponHUD.Remaining(id)
	if remaining <= 0 then
		return name .. " ready", 1
	end
	local seconds = if remaining < 10 then string.format("%.1f", remaining) else tostring(math.ceil(remaining))
	return string.format("%s in %s s", name, seconds), 1 - math.clamp(remaining / total, 0, 1)
end

local function detonateHint(): string
	local last = UserInputService:GetLastInputType()
	if string.sub(last.Name, 1, 7) == "Gamepad" then
		return "L1"
	elseif last == Enum.UserInputType.Touch then
		return "BOOM"
	end
	return "R / right click"
end

local function describe(id: string): (string, number)
	local stats = WeaponData.Weapons[id].Levels[level]
	if id == "war_hammer" then
		local held = charge
		if held then
			return if held >= 1 then "Release to SLAM!" else "Charging...", held
		end
		return cooldownText("Slam", id, stats.SlamCooldown :: number)
	elseif id == "grapple_chain" then
		return cooldownText("Hook", id, stats.Cooldown)
	elseif id == "dragon_horn" then
		return cooldownText("Dragon", id, stats.Cooldown)
	end
	local placed = WeaponHUD.Placed()
	local text = string.format("Barrels %d/%d", WeaponHUD.Stock(), stats.Count :: number)
	if placed > 0 then
		text ..= string.format("  |  %d set: %s", placed, detonateHint())
	end
	local remaining = WeaponHUD.Remaining(id)
	local recharge = stats.Recharge :: number
	return text, if remaining > 0 then 1 - math.clamp(remaining / recharge, 0, 1) else 1
end

local function refresh()
	local id = weaponId
	screen.Enabled = id ~= nil
	if not id or not WeaponData.Weapons[id] then
		return
	end
	local text, fraction = describe(id)
	label.Text = text
	fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	fill.BackgroundColor3 = if fraction >= 1 then Theme.Green else Theme.Brass
	boom.Visible = id == "powder_barrels" and WeaponHUD.Placed() > 0
end

-- The bottom right corner, over the swing button and the jump button, clear of the hotbar and toasts
local function place()
	local size = screen.AbsoluteSize
	local large = math.min(size.X, size.Y) > 500
	local touch = UserInputService.TouchEnabled
	local right = if large then -60 else -24
	local swing = if large then -230 else -112
	chip.Position = UDim2.new(1, right, 1, if touch then swing - 76 else -24)
	boom.Position = if touch then UDim2.new(1, right - 78, 1, swing) else UDim2.new(1, right, 1, -62)
end

local function build(onDetonate: () -> ())
	screen = Instance.new("ScreenGui")
	screen.Name = "WeaponStatus"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 4
	screen.Enabled = false

	chip = Theme.frame(screen)
	chip.AnchorPoint = Vector2.new(1, 1)
	chip.Size = UDim2.fromOffset(190, 32)
	Theme.stroke(chip, Theme.Brass, 2)
	label = Theme.label(chip, "", 15, Theme.Parchment, Theme.NumberFont)
	label.Position = UDim2.fromOffset(6, 1)
	label.Size = UDim2.new(1, -12, 1, -8)
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 15
	limit.Parent = label
	local track = Instance.new("Frame")
	track.Position = UDim2.new(0, 8, 1, -7)
	track.Size = UDim2.new(1, -16, 0, 4)
	track.BackgroundColor3 = Theme.OakDark
	track.BorderSizePixel = 0
	track.Parent = chip
	fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Parent = track

	boom = Instance.new("TextButton")
	boom.Name = "DetonateButton"
	boom.AnchorPoint = Vector2.new(1, 1)
	boom.Size = UDim2.fromOffset(68, 68)
	boom.BackgroundColor3 = Theme.Red
	boom.TextColor3 = Theme.Gold
	boom.Font = Theme.TitleFont
	boom.TextSize = 22
	boom.Text = "BOOM"
	boom.Selectable = false
	boom.Visible = false
	boom.Parent = screen
	Theme.corner(boom, 34)
	Theme.stroke(boom, Theme.Brass, 3)
	boom.Activated:Connect(onDetonate)

	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	place()
end

function WeaponHUD.Init(onDetonate: () -> ())
	build(onDetonate)
	RunService.RenderStepped:Connect(refresh)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.WeaponStatus) :: RemoteEvent
		remote.OnClientEvent:Connect(function(status: Types.WeaponStatus)
			if type(status) == "table" and type(status.WeaponId) == "string" and type(status.ReadyAt) == "number" then
				statuses[status.WeaponId] = status
			end
		end)
	end)
end

return WeaponHUD
