--!strict
-- The full list of active contracts. The HUD shows the short tracker.
local Panel = require(script.Parent.Panel)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)

local Contracts = {}

local panel: Panel.Panel
local list: ScrollingFrame

local function populate()
	local restoreSelection = Panel.clear(list)
	local data = State.Data
	local quests = data and data.Quests
	if not quests or #quests == 0 then
		Theme.card(list, {
			Title = "No contracts yet",
			Description = "The guild has nothing for you right now. Check back shortly.",
			Compact = panel.IsCompact(),
		})
		restoreSelection()
		return
	end
	for index, quest in quests do
		local card = Theme.card(list, {
			Title = quest.Title,
			Description = string.format(
				"Progress %s of %s. Pays $%s.",
				Theme.formatNumber(quest.Progress),
				Theme.formatNumber(quest.Goal),
				Theme.formatNumber(quest.Reward)
			),
			Progress = if quest.Goal > 0 then quest.Progress / quest.Goal else 0,
			Compact = panel.IsCompact(),
		})
		card.LayoutOrder = index
	end
	restoreSelection()
end

function Contracts.Toggle()
	if panel.IsOpen() then
		panel.Close()
	else
		panel.Open()
	end
end

function Contracts.Init()
	panel = Panel.new("Guild Contracts")
	panel.OnRefresh = populate
	list = Panel.list(panel.Body)
	State.onData(function()
		if panel.IsOpen() then
			populate()
		end
	end)
end

return Contracts
