--!strict
-- Combos, reward multipliers, contracts, rebirths, daily rewards, zone discovery and events
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local QuestData = require(Shared:WaitForChild("QuestData"))
local Types = require(Shared:WaitForChild("Types"))
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)

local ProgressionService = {}

local ZONE_CHECK_SECONDS = 1
-- Minimum time between rebirth or daily requests from one player
local REQUEST_INTERVAL = 0.5

type Combo = { Hits: number, ExpiresAt: number }
type Result = { Success: boolean, Message: string }

local combos: { [Player]: Combo } = {}
local lastRequests: { [Player]: { [string]: number } } = {}
local random = Random.new()

local currentEvent: Types.EventInfo = {
	Active = false,
	ZoneId = "",
	ZoneName = "",
	Multiplier = 1,
	EndsAt = 0,
}

local function getRemote(name: string): RemoteEvent?
	return ReplicatedStorage:FindFirstChild(name) :: RemoteEvent?
end

local function notify(player: Player, message: string, kind: "info" | "success" | "error")
	local remote = getRemote(Constants.Remotes.NotifyMessage)
	if remote then
		remote:FireClient(player, message, kind)
	end
end

local function fireCombo(player: Player, hits: number, multiplier: number, window: number)
	local remote = getRemote(Constants.Remotes.ComboChanged)
	if remote then
		remote:FireClient(player, hits, multiplier, window)
	end
end

local function endComboWhenExpired(player: Player, combo: Combo)
	local expiresAt = combo.ExpiresAt
	task.delay(Constants.Combo.WindowSeconds, function()
		-- A later hit moves ExpiresAt, and its own timer takes over
		if combos[player] == combo and combo.ExpiresAt == expiresAt then
			combos[player] = nil
			fireCombo(player, 0, 1, 0)
		end
	end)
end

-- Counts one hit and returns the combo multiplier
local function registerHit(player: Player): number
	local now = os.clock()
	local existing = combos[player]
	local combo: Combo = if existing and now <= existing.ExpiresAt then existing else { Hits = 0, ExpiresAt = 0 }
	combos[player] = combo
	combo.Hits += 1
	combo.ExpiresAt = now + Constants.Combo.WindowSeconds

	local multiplier = math.min(1 + Constants.Combo.BonusPerHit * (combo.Hits - 1), Constants.Combo.MaxMultiplier)
	fireCombo(player, combo.Hits, multiplier, Constants.Combo.WindowSeconds)
	endComboWhenExpired(player, combo)
	return multiplier
end

-- Applies the event multiplier to the share of the attack that hit the event's zone
local function getEventMultiplier(summary: Types.AttackSummary): number
	if not currentEvent.Active or workspace:GetServerTimeNow() >= currentEvent.EndsAt then
		return 1
	end
	local total = 0
	for _, amount in summary.DestroyedByZone do
		total += amount
	end
	if total <= 0 then
		return 1
	end
	local share = (summary.DestroyedByZone[currentEvent.ZoneId] or 0) / total
	return 1 + share * (currentEvent.Multiplier - 1)
end

local function modifyReward(player: Player, summary: Types.AttackSummary): number
	local data = EconomyManager.GetPlayerData(player)
	if not data or summary.DestroyedCount < 1 then
		return summary.BaseDollars
	end
	local rebirthMultiplier = 1 + data.Rebirths * Constants.Rebirth.BonusPerRebirth
	-- The crew earns their employer the plain rate: no combo or event, and they don't feed the combo
	if summary.FromWorker then
		return math.floor(summary.BaseDollars * rebirthMultiplier + 0.5)
	end
	local total = summary.BaseDollars * registerHit(player) * rebirthMultiplier * getEventMultiplier(summary)
	return math.floor(total + 0.5)
end

local function findTemplate(templateId: string): QuestData.QuestTemplate?
	for _, template in QuestData.Templates do
		if template.Id == templateId then
			return template
		end
	end
	return nil
end

-- A random contract whose template isn't active. Zone contracts are only offered for places the player has found.
local function createQuest(data: Types.PlayerData, excluded: { [string]: boolean }): Types.QuestState?
	local choices: { QuestData.QuestTemplate } = {}
	for _, template in QuestData.Templates do
		local zoneId = template.ZoneId
		if not excluded[template.Id] and (not zoneId or zoneId == "Village" or data.ZonesFound[zoneId]) then
			table.insert(choices, template)
		end
	end
	if #choices == 0 then
		return nil
	end
	return QuestData.Create(choices[random:NextInteger(1, #choices)], data.Rebirths)
end

local function activeTemplates(data: Types.PlayerData): { [string]: boolean }
	local active: { [string]: boolean } = {}
	for _, quest in data.Quests do
		active[quest.TemplateId] = true
	end
	return active
end

-- Drops contracts whose template changed and fills the list up
local function ensureQuests(player: Player)
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return
	end

	local kept: { Types.QuestState } = {}
	local used: { [string]: boolean } = {}
	for _, quest in data.Quests do
		local template = findTemplate(quest.TemplateId)
		if
			template
			and template.Kind == quest.Kind
			and not used[quest.TemplateId]
			and #kept < Constants.Quests.ActiveCount
		then
			used[quest.TemplateId] = true
			table.insert(kept, quest)
		end
	end

	local changed = #kept ~= #data.Quests
	while #kept < Constants.Quests.ActiveCount do
		local quest = createQuest(data, used)
		if not quest then
			break
		end
		used[quest.TemplateId] = true
		table.insert(kept, quest)
		changed = true
	end

	if changed then
		data.Quests = kept
		EconomyManager.Commit(player)
	end
end

local function getProgress(player: Player, quest: Types.QuestState, summary: Types.AttackSummary): number
	if quest.Kind == "DestroyParts" then
		return quest.Progress + summary.DestroyedCount
	elseif quest.Kind == "DestroyInZone" then
		return quest.Progress + (summary.DestroyedByZone[quest.ZoneId or ""] or 0)
	elseif quest.Kind == "LevelStructures" then
		return quest.Progress + #summary.LevelledStructures
	elseif quest.Kind == "EarnDollars" then
		return quest.Progress + summary.Dollars
	elseif quest.Kind == "ReachCombo" then
		local combo = combos[player]
		return math.max(quest.Progress, if combo then combo.Hits else 0)
	end
	return quest.Progress
end

local function onAttackResolved(player: Player, summary: Types.AttackSummary)
	local data = EconomyManager.GetPlayerData(player)
	-- Contracts are the player's own work, not the crew's
	if not data or summary.FromWorker then
		return
	end

	local changed = false
	for index, quest in data.Quests do
		local progress = math.min(getProgress(player, quest, summary), quest.Goal)
		if progress == quest.Progress then
			continue
		end
		quest.Progress = progress
		changed = true

		if progress >= quest.Goal then
			EconomyManager.AddDollars(player, quest.Reward)
			notify(player, string.format("Contract complete: %s (+$%d)", quest.Title, quest.Reward), "success")
			-- The finished template is still in the list here, so it isn't picked again straight away
			local replacement = createQuest(data, activeTemplates(data))
			if replacement then
				data.Quests[index] = replacement
			end
		end
	end

	if changed then
		EconomyManager.Commit(player)
	end
end

local function rebirth(player: Player): Result
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return { Success = false, Message = "Player data not loaded." }
	end
	-- Nothing below yields, so a second call sees the new balance
	local cost = math.floor(Constants.Rebirth.BaseCost * Constants.Rebirth.CostGrowth ^ data.Rebirths)
	if data.Dollars < cost then
		return { Success = false, Message = string.format("Rebirth costs $%.0f.", cost) }
	end
	data.Dollars = 0
	data.Rebirths += 1
	EconomyManager.Commit(player)
	local bonus = math.floor(data.Rebirths * Constants.Rebirth.BonusPerRebirth * 100 + 0.5)
	return { Success = true, Message = string.format("Reborn! You now earn %d%% more.", bonus) }
end

local function claimDaily(player: Player): Result
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return { Success = false, Message = "Player data not loaded." }
	end
	local now = os.time()
	local lastClaim = data.Daily.LastClaim
	local elapsed = now - lastClaim
	if lastClaim > 0 and elapsed < Constants.Daily.CooldownSeconds then
		local minutes = math.ceil((Constants.Daily.CooldownSeconds - elapsed) / 60)
		return {
			Success = false,
			Message = string.format("Next reward in %dh %dm.", minutes // 60, minutes % 60),
		}
	end

	local keepsStreak = lastClaim > 0 and elapsed <= Constants.Daily.StreakResetSeconds
	local streak = if keepsStreak then data.Daily.Streak + 1 else 1
	local rewards = Constants.Daily.Rewards
	local reward = rewards[math.min(streak, #rewards)]

	-- Recorded before paying, and nothing here yields, so it can't be claimed twice
	data.Daily.LastClaim = now
	data.Daily.Streak = streak
	EconomyManager.AddDollars(player, reward)
	return { Success = true, Message = string.format("Day %d reward: $%d!", streak, reward) }
end

local function connectRequest(name: string, handler: (Player) -> Result)
	local remote = ReplicatedStorage:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteFunction") then
		warn(string.format("[ProgressionService] RemoteFunction %s is missing", name))
		return
	end
	remote.OnServerInvoke = function(player: Player): Result
		if not player:IsDescendantOf(Players) then
			return { Success = false, Message = "You have left the game." }
		end
		local times = lastRequests[player]
		if not times then
			times = {}
			lastRequests[player] = times
		end
		local now = os.clock()
		if times[name] and now - times[name] < REQUEST_INTERVAL then
			return { Success = false, Message = "Please slow down." }
		end
		times[name] = now
		return handler(player)
	end
end

local function getZoneAt(position: Vector3): typeof(Constants.Zones[1])?
	for _, zone in Constants.Zones do
		if
			position.X >= zone.MinX
			and position.X <= zone.MaxX
			and position.Z >= zone.MinZ
			and position.Z <= zone.MaxZ
		then
			return zone
		end
	end
	return nil
end

local function checkZone(player: Player)
	local data = EconomyManager.GetPlayerData(player)
	local character = player.Character
	if not data or not character or not character:IsDescendantOf(workspace) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end

	local zone = getZoneAt(root.Position)
	if zone and not data.ZonesFound[zone.Id] then
		data.ZonesFound[zone.Id] = true
		EconomyManager.AddDollars(player, zone.Bonus)
		notify(player, string.format("Discovered %s! +$%d", zone.Name, zone.Bonus), "success")
	end
end

local function runZoneChecks()
	while true do
		task.wait(ZONE_CHECK_SECONDS)
		for _, player in Players:GetPlayers() do
			checkZone(player)
		end
	end
end

local function runEvents()
	local events = Constants.Events
	while true do
		task.wait(math.max(1, events.IntervalSeconds - events.DurationSeconds))

		local zone = Constants.Zones[random:NextInteger(1, #Constants.Zones)]
		currentEvent = {
			Active = true,
			ZoneId = zone.Id,
			ZoneName = zone.Name,
			Multiplier = events.Multiplier,
			EndsAt = workspace:GetServerTimeNow() + events.DurationSeconds,
		}
		local remote = getRemote(Constants.Remotes.EventChanged)
		if remote then
			remote:FireAllClients(currentEvent)
		end
		for _, player in Players:GetPlayers() do
			notify(player, string.format("%dx dollars at %s!", events.Multiplier, zone.Name), "info")
		end

		task.wait(events.DurationSeconds)
		currentEvent = { Active = false, ZoneId = zone.Id, ZoneName = zone.Name, Multiplier = 1, EndsAt = 0 }
		if remote then
			remote:FireAllClients(currentEvent)
		end
	end
end

local function sendEvent(player: Player)
	local remote = getRemote(Constants.Remotes.EventChanged)
	if remote and currentEvent.Active then
		remote:FireClient(player, currentEvent)
	end
end

function ProgressionService.Init()
	DestructionEngine.SetRewardModifier(modifyReward)
	DestructionEngine.AttackResolved:Connect(onAttackResolved)

	connectRequest(Constants.Remotes.RequestRebirth, rebirth)
	connectRequest(Constants.Remotes.ClaimDaily, claimDaily)

	EconomyManager.ProfileLoaded:Connect(ensureQuests)
	Players.PlayerAdded:Connect(sendEvent)
	Players.PlayerRemoving:Connect(function(player: Player)
		combos[player] = nil
		lastRequests[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		ensureQuests(player)
		sendEvent(player)
	end

	task.spawn(runZoneChecks)
	task.spawn(runEvents)
end

return ProgressionService
