--!strict
-- What the server has told this client about the player. Data may be nil until the first sync.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local State = {
	Data = nil :: Types.PlayerData?,
	Dollars = 0,
}

local dataListeners: { () -> () } = {}
local dollarListeners: { (number, number) -> () } = {}

function State.onData(listener: () -> ())
	table.insert(dataListeners, listener)
end

-- Called with the new and the previous amount
function State.onDollars(listener: (number, number) -> ())
	table.insert(dollarListeners, listener)
end

local function setDollars(value: number)
	local previous = State.Dollars
	if value == previous then
		return
	end
	State.Dollars = value
	for _, listener in dollarListeners do
		task.spawn(listener, value, previous)
	end
end

local function watchLeaderstats()
	local leaderstats = Players.LocalPlayer:WaitForChild("leaderstats", 30)
	local dollars = leaderstats and leaderstats:WaitForChild("Dollars", 30)
	if dollars and dollars:IsA("IntValue") then
		setDollars(dollars.Value)
		dollars.Changed:Connect(setDollars)
	end
end

function State.Init()
	task.spawn(watchLeaderstats)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.CurrencyChanged) :: RemoteEvent
		remote.OnClientEvent:Connect(setDollars)
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild(Constants.Remotes.SyncInventory) :: RemoteEvent
		remote.OnClientEvent:Connect(function(data: Types.PlayerData)
			State.Data = data
			setDollars(data.Dollars)
			for _, listener in dataListeners do
				task.spawn(listener)
			end
		end)
	end)
end

return State
