--!strict
-- What this client knows about siege engines: rented time, the engine it sits on and the reload.
-- Requests to the server go through here, so the store and the HUD share them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local State = require(script.Parent.UI.State)
local Toasts = require(script.Parent.UI.Toasts)

export type Seated = { Id: string, Model: Model, Seat: BasePart }

local SiegeState = {
	Status = nil :: Types.SiegeStatus?,
	Seated = nil :: Seated?,
}

local statusListeners: { () -> () } = {}
local seatListeners: { () -> () } = {}
local reloadStarted = 0
local reloadSeconds = 0
local busy = false
local listening = false

function SiegeState.onStatus(listener: () -> ())
	table.insert(statusListeners, listener)
end

function SiegeState.onSeat(listener: () -> ())
	table.insert(seatListeners, listener)
end

function SiegeState.SetSeated(seated: Seated?)
	SiegeState.Seated = seated
	for _, listener in seatListeners do
		task.spawn(listener)
	end
end

-- The id of the engine standing in the world, if any
function SiegeState.ActiveId(): string?
	local status = SiegeState.Status
	return status and status.ActiveId
end

-- Seconds of rented time left. Only the engine out in the world is counting down.
function SiegeState.Remaining(engineId: string): number
	local status = SiegeState.Status
	if status then
		local remaining = status.Remaining[engineId] or 0
		if status.ActiveId == engineId then
			remaining -= math.max(workspace:GetServerTimeNow() - status.ServerTime, 0)
		end
		return math.max(remaining, 0)
	end
	local data = State.Data
	local stored = data and data.SiegeTime
	return stored and stored[engineId] or 0
end

function SiegeState.formatTime(seconds: number): string
	local total = math.ceil(seconds)
	return string.format("%d:%02d", total // 60, total % 60)
end

function SiegeState.StartReload(seconds: number)
	reloadStarted = os.clock()
	reloadSeconds = seconds
end

-- 1 when ready to fire
function SiegeState.ReloadFraction(): number
	if reloadSeconds <= 0 then
		return 1
	end
	return math.clamp((os.clock() - reloadStarted) / reloadSeconds, 0, 1)
end

local function invoke(remoteName: string, onSuccess: (() -> ())?, ...: string)
	if busy then
		return
	end
	busy = true
	local arguments = table.pack(...)
	task.spawn(function()
		local remote = ReplicatedStorage:FindFirstChild(remoteName)
		if remote and remote:IsA("RemoteFunction") then
			local ok, result = pcall(function()
				return remote:InvokeServer(table.unpack(arguments, 1, arguments.n))
			end)
			if ok and type(result) == "table" then
				Toasts.Show(tostring(result.Message), if result.Success then "success" else "error")
				if result.Success and onSuccess then
					onSuccess()
				end
			else
				Toasts.Show("Something went wrong. Try again.", "error")
			end
		else
			Toasts.Show("Siege engines are not available on this server yet.", "error")
		end
		busy = false
	end)
end

function SiegeState.Rent(engineId: string, segmentId: string)
	invoke(Constants.Remotes.RentSiege, nil, engineId, segmentId)
end

function SiegeState.Summon(engineId: string, onSuccess: (() -> ())?)
	invoke(Constants.Remotes.SummonSiege, onSuccess, engineId)
end

function SiegeState.Dismiss()
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.DismissSiege)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer()
	end
end

function SiegeState.Init()
	if listening then
		return
	end
	listening = true
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.SiegeChanged) :: RemoteEvent
		remote.OnClientEvent:Connect(function(status: Types.SiegeStatus)
			if type(status) ~= "table" or type(status.Remaining) ~= "table" then
				return
			end
			SiegeState.Status = status
			for _, listener in statusListeners do
				task.spawn(listener)
			end
		end)
	end)
end

return SiegeState
