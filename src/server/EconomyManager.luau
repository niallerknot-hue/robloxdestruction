--!strict
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local VehicleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleData"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local WorkerData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorkerData"))

local EconomyManager = {}

-- v2: the medieval rework started everyone afresh. The v1 stores are left alone.
local DATA_KEY_PREFIX = "DestructionVillage_v2_"
local DATA_STORE_NAME = "DestructionVillagePlayerData_v2"
-- How long BindToClose waits for saves. Roblox allows 30 seconds.
local SHUTDOWN_TIMEOUT = 27
local MAX_SAVED_QUESTS = 10
-- Ceiling for loaded siege time. Far above MaxStoredSeconds, which only limits dollar rentals, because time once
-- bought with Robux may pass that cap and must survive a rejoin.
local MAX_LOADED_SIEGE_SECONDS = SiegeData.MaxStoredSeconds * 100
-- Session lock: a saved record carries _Lock = { JobId, Time } while a server has it loaded.
-- A lock this old has missed about three autosaves, so its server is taken to be gone.
local LOCK_STALE_SECONDS = Constants.Autosave.IntervalSeconds * 3
local LOAD_WAIT_SECONDS = 30
local LOAD_RETRY_SECONDS = 5
-- Studio has an empty JobId
local SERVER_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

type PlayerStore = {
	GetAsync: (self: PlayerStore, key: string) -> any,
	SetAsync: (self: PlayerStore, key: string, value: any) -> (),
	UpdateAsync: (self: PlayerStore, key: string, transform: (any) -> any) -> any,
}

type Profile = {
	player: Player,
	data: Types.PlayerData,
	session: string, -- stored in the record; a later load anywhere replaces it and locks this one out
	lockLost: boolean,
	version: number, -- bumped on every change
	finalVersion: number, -- version written by the last leave or shutdown save
	saveQueued: boolean, -- a save is waiting in the queue and hasn't read the data yet
	finalRequested: boolean,
	nextAutosave: number,
	-- The siege engine whose rental is running, and when its time was last taken off data.SiegeTime
	siegeId: string?,
	siegeSettledAt: number,
}

-- Only an unpublished place open in Studio: it has no DataStores. A published place has a non-zero PlaceId,
-- and a live server is never Studio, so both checks keep real saves out of this path.
EconomyManager.UsingMemoryStore = RunService:IsStudio() and game.PlaceId == 0

local function deepCopyValue(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopyValue(v)
	end
	return copy
end

local function createMemoryStore(): PlayerStore
	local values: { [string]: any } = {}
	local store: PlayerStore = {
		GetAsync = function(_self: PlayerStore, key: string): any
			return deepCopyValue(values[key])
		end,
		SetAsync = function(_self: PlayerStore, key: string, value: any)
			values[key] = deepCopyValue(value)
		end,
		UpdateAsync = function(_self: PlayerStore, key: string, transform: (any) -> any): any
			local newValue = transform(deepCopyValue(values[key]))
			if newValue ~= nil then
				values[key] = deepCopyValue(newValue)
			end
			return deepCopyValue(values[key])
		end,
	}
	return store
end

local playerDataStore: PlayerStore? = nil

if EconomyManager.UsingMemoryStore then
	playerDataStore = createMemoryStore()
	print("[EconomyManager] Unpublished place in Studio: saves are kept in memory and lost when the playtest stops.")
else
	-- Attempt to connect to DataStore with warning on failure
	local dataStoreSuccess, dataStoreResult = pcall(function()
		return DataStoreService:GetDataStore(DATA_STORE_NAME)
	end)
	if dataStoreSuccess and dataStoreResult then
		playerDataStore = (dataStoreResult :: any) :: PlayerStore
	else
		warn(string.format("[EconomyManager] Failed to get DataStore: %s", tostring(dataStoreResult)))
	end
end

-- Loaded profiles only. A profile that failed to load is never here, so it never saves.
local profiles: { [number]: Profile } = {}
local inFlightPurchases: { [string]: boolean } = {}
-- One FIFO queue per UserId for every read and write of that player's key. Present while held.
local queues: { [number]: { thread } } = {}
local loading: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local departed: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local syncPending: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local closing = false

local profileLoadedEvent = Instance.new("BindableEvent")
EconomyManager.ProfileLoaded = profileLoadedEvent.Event

local profileReleasedEvent = Instance.new("BindableEvent")
-- Fired as (userId, totalDestroyed) when a loaded player leaves
EconomyManager.ProfileReleased = profileReleasedEvent.Event

local siegeTimeChangedEvent = Instance.new("BindableEvent")
-- Fired as (player) after siege time is rented
EconomyManager.SiegeTimeChanged = siegeTimeChangedEvent.Event

local crewUpdatedEvent = Instance.new("BindableEvent")
-- Fired as (player) after a hire, a crew upgrade, or the crew being told to rest or work
EconomyManager.CrewUpdated = crewUpdatedEvent.Event

local function getDefaultData(): Types.PlayerData
	return {
		Dollars = 0,
		EquippedSkin = "default",
		EquippedAura = "none",
		OwnedWeapons = {
			[WeaponData.StarterId] = true,
		},
		WeaponLevels = {},
		Crew = {},
		CrewResting = false,
		OwnedSkins = {
			default = true,
		},
		OwnedAuras = {
			none = true,
		},
		Stats = {
			TotalDestroyed = 0,
			TotalEarnings = 0,
		},
		ProcessedReceipts = {},
		Rebirths = 0,
		Quests = {},
		Daily = {
			LastClaim = 0,
			Streak = 0,
		},
		ZonesFound = {},
		SiegeTime = {},
		VehicleUpgrades = {},
	}
end

local function deepCopyPlayerData(data: Types.PlayerData): Types.PlayerData
	return deepCopyValue(data) :: Types.PlayerData
end

-- A finite number of zero or more, otherwise the fallback
local function readNumber(value: any, fallback: number): number
	if type(value) == "number" and value >= 0 and value < math.huge then
		return value
	end
	return fallback
end

local function readString(value: any, fallback: string): string
	return if type(value) == "string" then value else fallback
end

local function readFlags(value: any, into: { [string]: boolean })
	if type(value) ~= "table" then
		return
	end
	for k, v in value do
		if type(k) == "string" and type(v) == "boolean" then
			into[k] = v
		end
	end
end

local function readQuests(value: any): { Types.QuestState }
	local quests: { Types.QuestState } = {}
	if type(value) ~= "table" then
		return quests
	end
	for _, quest in ipairs(value) do
		if #quests >= MAX_SAVED_QUESTS then
			break
		end
		if
			type(quest) == "table"
			and type(quest.TemplateId) == "string"
			and type(quest.Kind) == "string"
			and type(quest.Title) == "string"
			and (quest.ZoneId == nil or type(quest.ZoneId) == "string")
			and readNumber(quest.Goal, 0) > 0
		then
			table.insert(quests, {
				TemplateId = quest.TemplateId,
				Kind = quest.Kind :: any,
				Title = quest.Title,
				ZoneId = quest.ZoneId,
				Goal = quest.Goal,
				Progress = readNumber(quest.Progress, 0),
				Reward = readNumber(quest.Reward, 0),
			})
		end
	end
	return quests
end

-- Unknown engines, and anything that isn't a positive finite number, are dropped
local function readSiegeTime(value: any): { [string]: number }
	local times: { [string]: number } = {}
	if type(value) ~= "table" then
		return times
	end
	for engineId in SiegeData.Engines do
		local seconds = readNumber(value[engineId], 0)
		if seconds > 0 then
			times[engineId] = math.min(seconds, MAX_LOADED_SIEGE_SECONDS)
		end
	end
	return times
end

-- Unknown ids and anything that isn't a whole number are dropped
local function readVehicleUpgrades(value: any): VehicleData.Levels
	local levels: VehicleData.Levels = {}
	if type(value) ~= "table" then
		return levels
	end
	for vehicleId, vehicle in VehicleData.Vehicles do
		local stored = value[vehicleId]
		if type(stored) ~= "table" then
			continue
		end
		for _, upgrade in vehicle.Upgrades do
			local level = stored[upgrade.Id]
			-- NaN and infinities fail the remainder test
			if type(level) == "number" and level % 1 == 0 and level > 0 then
				levels[vehicleId] = levels[vehicleId] or {}
				levels[vehicleId][upgrade.Id] = math.min(level, VehicleData.MaxLevel)
			end
		end
	end
	return levels
end

-- A whole number from 1 up, clamped to max. Nil for anything else; NaN and infinities fail the remainder test.
local function readLevel(value: any, max: number): number?
	if type(value) == "number" and value % 1 == 0 and value >= 1 then
		return math.min(value, max)
	end
	return nil
end

-- Unknown weapons are dropped, along with their levels
local function readWeapons(stored: any, data: Types.PlayerData)
	local owned = if type(stored.OwnedWeapons) == "table" then stored.OwnedWeapons else {}
	local levels = if type(stored.WeaponLevels) == "table" then stored.WeaponLevels else {}
	for weaponId in WeaponData.Weapons do
		if owned[weaponId] == true or weaponId == WeaponData.StarterId then
			data.OwnedWeapons[weaponId] = true
			local level = readLevel(levels[weaponId], WeaponData.MaxLevel)
			if level then
				data.WeaponLevels[weaponId] = level
			end
		end
	end
end

local function readCrew(value: any): { [string]: number }
	local crew: { [string]: number } = {}
	if type(value) ~= "table" then
		return crew
	end
	for workerId in WorkerData.Workers do
		local level = readLevel(value[workerId], WorkerData.MaxLevel)
		if level then
			crew[workerId] = level
		end
	end
	return crew
end

-- Builds profile data from a stored table. Saves from before a field existed get its default.
local function readPlayerData(stored: any): Types.PlayerData
	local data = getDefaultData()
	data.Dollars = readNumber(stored.Dollars, data.Dollars)
	data.EquippedSkin = readString(stored.EquippedSkin, data.EquippedSkin)
	data.EquippedAura = readString(stored.EquippedAura, data.EquippedAura)
	readWeapons(stored, data)
	data.Crew = readCrew(stored.Crew)
	data.CrewResting = stored.CrewResting == true
	readFlags(stored.OwnedSkins, data.OwnedSkins)
	readFlags(stored.OwnedAuras, data.OwnedAuras)
	if type(stored.Stats) == "table" then
		data.Stats.TotalDestroyed = readNumber(stored.Stats.TotalDestroyed, 0)
		data.Stats.TotalEarnings = readNumber(stored.Stats.TotalEarnings, 0)
	end
	readFlags(stored.ProcessedReceipts, data.ProcessedReceipts :: { [string]: boolean })
	data.Rebirths = math.floor(readNumber(stored.Rebirths, 0))
	data.Quests = readQuests(stored.Quests)
	if type(stored.Daily) == "table" then
		data.Daily.LastClaim = readNumber(stored.Daily.LastClaim, 0)
		data.Daily.Streak = math.floor(readNumber(stored.Daily.Streak, 0))
	end
	readFlags(stored.ZonesFound, data.ZonesFound)
	data.SiegeTime = readSiegeTime(stored.SiegeTime)
	data.VehicleUpgrades = readVehicleUpgrades(stored.VehicleUpgrades)

	-- Ensure starter items are owned
	data.OwnedSkins["default"] = true
	data.OwnedAuras["none"] = true
	return data
end

local function retryOperation(userId: number, operationName: string, operation: () -> ...any): (boolean, any)
	local maxAttempts = 3
	local lastError: any = nil
	for attempt = 1, maxAttempts do
		local success, result = pcall(operation)
		if success then
			return true, result
		end
		lastError = result
		warn(
			string.format(
				"[EconomyManager] %s attempt %d/%d failed for UserId %d: %s",
				operationName,
				attempt,
				maxAttempts,
				userId,
				tostring(result)
			)
		)
		if attempt < maxAttempts then
			task.wait(attempt)
		end
	end
	warn(
		string.format(
			"[EconomyManager] %s final failure after %d attempts for UserId %d: %s",
			operationName,
			maxAttempts,
			userId,
			tostring(lastError)
		)
	)
	return false, nil
end

local function acquireQueue(userId: number)
	local waiting = queues[userId]
	if not waiting then
		queues[userId] = {}
		return
	end
	table.insert(waiting, coroutine.running())
	coroutine.yield()
end

local function releaseQueue(userId: number)
	local waiting = queues[userId]
	if not waiting then
		return
	end
	local nextThread = table.remove(waiting, 1)
	if nextThread then
		task.spawn(nextThread)
	else
		queues[userId] = nil
	end
end

-- Runs the job after every earlier job for this UserId has finished
local function runQueued(userId: number, job: () -> boolean): boolean
	acquireQueue(userId)
	local ok, result = pcall(job)
	releaseQueue(userId)
	if not ok then
		warn(string.format("[EconomyManager] Data job failed for UserId %d: %s", userId, tostring(result)))
		return false
	end
	return result == true
end

local function dataKey(userId: number): string
	return DATA_KEY_PREFIX .. tostring(userId)
end

local function notifyError(player: Player, message: string)
	local notify = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
	if notify then
		notify:FireClient(player, message, "error")
	end
end

local function isLockedElsewhere(record: any): boolean
	local lock = record._Lock
	return type(lock) == "table"
		and lock.JobId ~= SERVER_ID
		and type(lock.Time) == "number"
		and os.time() - lock.Time < LOCK_STALE_SECONDS
end

-- Takes the lock and returns the stored record. "locked" means another server still holds it.
local function claimRecord(ds: PlayerStore, userId: number, session: string): (string, any)
	local status = "failed"
	local claimed: any = nil
	local success = retryOperation(userId, "UpdateAsync (load)", function()
		ds:UpdateAsync(dataKey(userId), function(stored: any): any
			-- The transform can run more than once, so every run sets the results again
			status, claimed = "failed", nil
			if stored ~= nil and type(stored) ~= "table" then
				return nil
			end
			local record = if stored then stored else {}
			if isLockedElsewhere(record) then
				status = "locked"
				return nil
			end
			record._Lock = { JobId = SERVER_ID, Time = os.time() }
			record._Session = session
			status, claimed = "ok", record
			return record
		end)
	end)
	if not success then
		return "failed", nil
	end
	return status, claimed
end

-- Writes the data and refreshes the lock, or releases it. Refused if another load has claimed the record.
local function writeRecord(
	userId: number,
	session: string,
	data: Types.PlayerData,
	release: boolean
): (boolean, boolean)
	local ds = playerDataStore
	if not ds then
		return false, false
	end
	local refused = false
	local success = retryOperation(userId, "UpdateAsync (save)", function()
		ds:UpdateAsync(dataKey(userId), function(stored: any): any
			refused = type(stored) ~= "table" or stored._Session ~= session
			if refused then
				return nil
			end
			local record = deepCopyValue(data)
			record._Session = session
			-- Cleared on release, in case the data passed in carries the lock it was claimed with
			record._Lock = if release then nil else { JobId = SERVER_ID, Time = os.time() }
			return record
		end)
	end)
	return success and not refused, success and refused
end

-- Takes seconds off one engine's stored time and returns what's left
local function takeSiegeTime(profile: Profile, engineId: string, seconds: number): number
	local before = profile.data.SiegeTime[engineId] or 0
	local left = math.max(0, before - seconds)
	if left > 0 then
		profile.data.SiegeTime[engineId] = left
	else
		-- The type says numbers only; an absent key means no time
		(profile.data.SiegeTime :: any)[engineId] = nil
	end
	if left ~= before then
		profile.version += 1
	end
	return left
end

-- Takes the time that has passed off the running rental, without a sync or a save. Everything that reads or
-- saves the time calls this first. Returns the seconds left on the running engine.
local function settleSiege(profile: Profile): number?
	local engineId = profile.siegeId
	if not engineId then
		return nil
	end
	local now = os.clock()
	local elapsed = math.max(0, now - profile.siegeSettledAt)
	profile.siegeSettledAt = now
	return takeSiegeTime(profile, engineId, elapsed)
end

local function stopSiege(profile: Profile)
	settleSiege(profile)
	profile.siegeId = nil
end

-- Another server has taken this record, so nothing more from this session can be saved
local function loseLock(profile: Profile)
	if profile.lockLost then
		return
	end
	profile.lockLost = true
	warn(string.format("[EconomyManager] Session lock lost for UserId %d", profile.player.UserId))
	if profile.player:IsDescendantOf(Players) then
		profile.player:Kick("Your data was opened on another server. Please rejoin.")
	end
end

local function saveProfileData(profile: Profile, data: Types.PlayerData, release: boolean): boolean
	local saved, lost = writeRecord(profile.player.UserId, profile.session, data, release)
	if lost then
		loseLock(profile)
	end
	return saved
end

local function writeProfile(profile: Profile): boolean
	-- Read the data now, not when the save was requested, so a queued save is never stale
	profile.saveQueued = false
	local final = profile.finalRequested
	profile.finalRequested = false

	settleSiege(profile)
	-- Unchanged profiles are still written by autosave, to keep the lock fresh
	local version = profile.version
	if profile.lockLost or (final and profile.finalVersion == version) then
		return true
	end

	local success = saveProfileData(profile, deepCopyPlayerData(profile.data), final)
	if success and final then
		profile.finalVersion = version
	end
	return success
end

-- A final save (leave or shutdown) writes even if nothing is marked as changed
local function requestSave(profile: Profile, final: boolean)
	if final then
		profile.finalRequested = true
	end
	if profile.saveQueued then
		return
	end
	profile.saveQueued = true
	task.spawn(runQueued, profile.player.UserId, function()
		return writeProfile(profile)
	end)
end

local function releaseProfile(profile: Profile)
	local userId = profile.player.UserId
	stopSiege(profile)
	profiles[userId] = nil
	profileReleasedEvent:Fire(userId, profile.data.Stats.TotalDestroyed)
	requestSave(profile, true)
end

local function getProfile(player: Player): Profile?
	local profile = profiles[player.UserId]
	if profile and profile.player == player then
		return profile
	end
	return nil
end

local function sendToClient(player: Player)
	local profile = getProfile(player)
	if not profile then
		return
	end
	settleSiege(profile)
	local data = profile.data

	local syncRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.SyncInventory) :: RemoteEvent?
	if syncRemote then
		syncRemote:FireClient(player, data)
	end

	local currRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.CurrencyChanged) :: RemoteEvent?
	if currRemote then
		currRemote:FireClient(player, data.Dollars)
	end

	-- Also update leaderstats for leaderboard display
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats and leaderstats:IsA("Folder") then
		local dollarsVal = leaderstats:FindFirstChild("Dollars")
		if dollarsVal and dollarsVal:IsA("IntValue") then
			dollarsVal.Value = data.Dollars
		end
		local destroyedVal = leaderstats:FindFirstChild("Destroyed")
		if destroyedVal and destroyedVal:IsA("IntValue") then
			destroyedVal.Value = data.Stats.TotalDestroyed
		end
	end
end

-- Several changes in one frame reach the client as one sync
local function syncToClient(player: Player)
	if syncPending[player] then
		return
	end
	syncPending[player] = true
	task.defer(function()
		syncPending[player] = nil
		sendToClient(player)
	end)
end

local function createLeaderstats(player: Player)
	local existingFolder = player:FindFirstChild("leaderstats")
	local folder: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end

	for _, name in { "Dollars", "Destroyed" } do
		local value = folder:FindFirstChild(name)
		if not value or not value:IsA("IntValue") then
			local intVal = Instance.new("IntValue")
			intVal.Name = name
			intVal.Value = 0
			intVal.Parent = folder
		end
	end
end

local function loadProfile(player: Player)
	if loading[player] or getProfile(player) then
		return
	end
	loading[player] = true
	createLeaderstats(player)

	local ds = playerDataStore
	if not ds then
		warn(string.format("[EconomyManager] DataStore not available for UserId %d", player.UserId))
		return
	end

	local userId = player.UserId
	local stale = profiles[userId]
	if stale then
		releaseProfile(stale)
	end

	local function hasLeft(): boolean
		return departed[player] == true or not player:IsDescendantOf(Players)
	end

	-- Queued, so a rejoin reads only after the previous session's last save has finished
	local loaded = runQueued(userId, function(): boolean
		local session = HttpService:GenerateGUID(false)
		local deadline = os.clock() + LOAD_WAIT_SECONDS
		local status, record = "failed", nil
		while true do
			if hasLeft() or closing then
				return false
			end
			status, record = claimRecord(ds, userId, session)
			-- A locked record is usually the last server still saving
			if status ~= "locked" or os.clock() >= deadline then
				break
			end
			task.wait(LOAD_RETRY_SECONDS)
		end

		-- Check if player left while loading yielded, and don't leave the record locked
		if hasLeft() or closing then
			if status == "ok" then
				writeRecord(userId, session, record, true)
			end
			return false
		end

		if status ~= "ok" then
			warn(string.format("[EconomyManager] Profile load %s for UserId %d; profile will not save", status, userId))
			notifyError(
				player,
				if status == "locked"
					then "Your data is still open on another server. Please rejoin in a few minutes."
					else "Your progress couldn't be loaded. Please rejoin."
			)
			return false
		end

		local interval = Constants.Autosave.IntervalSeconds
		profiles[userId] = {
			player = player,
			data = readPlayerData(record),
			session = session,
			lockLost = false,
			version = 0,
			finalVersion = -1,
			saveQueued = false,
			finalRequested = false,
			-- Spread autosaves out across the interval
			nextAutosave = os.clock() + interval * (0.5 + (userId % 60) / 120),
			siegeId = nil,
			siegeSettledAt = 0,
		}
		return true
	end)

	if loaded and getProfile(player) then
		syncToClient(player)
		profileLoadedEvent:Fire(player)
	end
end

local function runAutosave()
	-- Stops at shutdown, so a released lock isn't taken again
	while not closing do
		task.wait(1)
		if closing then
			break
		end
		local now = os.clock()
		for _, profile in profiles do
			if now >= profile.nextAutosave then
				profile.nextAutosave = now + Constants.Autosave.IntervalSeconds
				requestSave(profile, false)
			end
		end
	end
end

function EconomyManager.Init()
	Players.PlayerAdded:Connect(loadProfile)
	Players.PlayerRemoving:Connect(function(player: Player)
		departed[player] = true
		local profile = getProfile(player)
		if profile then
			releaseProfile(profile)
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end

	task.spawn(runAutosave)

	game:BindToClose(function()
		closing = true
		-- Each save runs on its own thread, so players save in parallel
		for _, profile in profiles do
			stopSiege(profile)
			requestSave(profile, true)
		end

		-- Also waits for saves of players who already left
		local deadline = os.clock() + SHUTDOWN_TIMEOUT
		while next(queues) ~= nil and os.clock() < deadline do
			task.wait(0.1)
		end
		if next(queues) ~= nil then
			warn("[EconomyManager] Shutdown timed out with saves still pending")
		end
	end)

	print("[EconomyManager] Economy and DataStore initialized.")
end

function EconomyManager.IsLoaded(player: Player): boolean
	return getProfile(player) ~= nil
end

-- The live table. After changing it directly, call Commit.
function EconomyManager.GetPlayerData(player: Player): Types.PlayerData?
	local profile = getProfile(player)
	return if profile then profile.data else nil
end

-- Marks the profile as changed and syncs the client
function EconomyManager.Commit(player: Player)
	local profile = getProfile(player)
	if profile then
		profile.version += 1
		syncToClient(player)
	end
end

function EconomyManager.AddDollars(player: Player, amount: number): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or not (amount > 0 and amount < math.huge) then
		return false
	end

	data.Dollars += amount
	data.Stats.TotalEarnings += amount
	EconomyManager.Commit(player)
	return true
end

-- One attack's payout: parts destroyed and final dollars
function EconomyManager.RecordDestruction(player: Player, count: number, dollars: number)
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return
	end
	local parts = math.floor(readNumber(count, 0))
	local earned = math.floor(readNumber(dollars, 0))
	data.Stats.TotalDestroyed += parts
	data.Dollars += earned
	data.Stats.TotalEarnings += earned
	EconomyManager.Commit(player)
end

function EconomyManager.SpendDollars(player: Player, amount: number): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or data.Dollars < amount or not (amount >= 0) then
		return false
	end

	data.Dollars -= amount
	EconomyManager.Commit(player)
	return true
end

function EconomyManager.RecordDestroyedObject(player: Player, count: number?)
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return
	end
	data.Stats.TotalDestroyed += (count or 1)
	EconomyManager.Commit(player)
end

function EconomyManager.UnlockWeapon(player: Player, weaponId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return false
	end
	data.OwnedWeapons[weaponId] = true
	EconomyManager.Commit(player)
	return true
end

function EconomyManager.UnlockSkin(player: Player, skinId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return false
	end
	data.OwnedSkins[skinId] = true
	EconomyManager.Commit(player)
	return true
end

function EconomyManager.UnlockAura(player: Player, auraId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data then
		return false
	end
	data.OwnedAuras[auraId] = true
	EconomyManager.Commit(player)
	return true
end

function EconomyManager.EquipSkin(player: Player, skinId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or not data.OwnedSkins[skinId] then
		return false
	end
	data.EquippedSkin = skinId
	EconomyManager.Commit(player)
	return true
end

function EconomyManager.EquipAura(player: Player, auraId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or not data.OwnedAuras[auraId] then
		return false
	end
	data.EquippedAura = auraId
	EconomyManager.Commit(player)
	return true
end

-- Seconds left per engine, up to date. Nil if the profile isn't loaded.
function EconomyManager.GetSiegeTime(player: Player): { [string]: number }?
	local profile = getProfile(player)
	if not profile then
		return nil
	end
	settleSiege(profile)
	return table.clone(profile.data.SiegeTime)
end

-- Starts running down one engine's time, stopping any other. False if there's none left.
function EconomyManager.StartSiegeClock(player: Player, engineId: string): boolean
	local profile = getProfile(player)
	if not profile or closing then
		return false
	end
	stopSiege(profile)
	if not ((profile.data.SiegeTime[engineId] or 0) > 0) then
		return false
	end
	profile.siegeId = engineId
	profile.siegeSettledAt = os.clock()
	return true
end

-- Seconds left on the running engine, or nil if no clock is running
function EconomyManager.SettleSiegeClock(player: Player): number?
	local profile = getProfile(player)
	return if profile then settleSiege(profile) else nil
end

function EconomyManager.StopSiegeClock(player: Player)
	local profile = getProfile(player)
	if profile then
		stopSiege(profile)
	end
end

-- Takes extra time off the running engine
function EconomyManager.ChargeSiegeTime(player: Player, seconds: number)
	local profile = getProfile(player)
	if profile and seconds > 0 then
		settleSiege(profile)
		local engineId = profile.siegeId
		if engineId then
			takeSiegeTime(profile, engineId, seconds)
		end
	end
end

-- Takes the dollars and adds the time in one step, so a save always has both or neither
function EconomyManager.BuySiegeTime(
	player: Player,
	engineId: string,
	seconds: number,
	price: number
): "ok" | "unavailable" | "cap" | "dollars"
	local profile = getProfile(player)
	if not profile or closing or profile.lockLost then
		return "unavailable"
	end
	if not rawget(SiegeData.Engines, engineId) or not (seconds > 0 and seconds < math.huge) then
		return "unavailable"
	end
	settleSiege(profile)
	local data = profile.data
	local stored = data.SiegeTime[engineId] or 0
	if stored + seconds > SiegeData.MaxStoredSeconds then
		return "cap"
	end
	if not (price >= 0 and data.Dollars >= price) then
		return "dollars"
	end
	data.Dollars -= price
	data.SiegeTime[engineId] = stored + seconds
	EconomyManager.Commit(player)
	siegeTimeChangedEvent:Fire(player)
	return "ok"
end

-- Takes the dollars and raises the level in one step, one level at a time
function EconomyManager.BuyVehicleUpgrade(
	player: Player,
	vehicleId: string,
	upgradeId: string,
	level: number,
	price: number
): "ok" | "unavailable" | "owned" | "order" | "dollars"
	local profile = getProfile(player)
	if not profile or closing or profile.lockLost then
		return "unavailable"
	end
	local data = profile.data
	local current = VehicleData.GetLevel(data.VehicleUpgrades, vehicleId, upgradeId)
	if level <= current then
		return "owned"
	end
	if level ~= current + 1 then
		return "order"
	end
	if not (price >= 0 and data.Dollars >= price) then
		return "dollars"
	end
	data.Dollars -= price
	local levels = data.VehicleUpgrades[vehicleId] or {}
	levels[upgradeId] = level
	data.VehicleUpgrades[vehicleId] = levels
	EconomyManager.Commit(player)
	return "ok"
end

-- Takes the dollars and raises the level in one step, one level at a time. Weapons are bought at level 1.
function EconomyManager.BuyWeaponUpgrade(
	player: Player,
	weaponId: string,
	level: number,
	price: number
): "ok" | "unavailable" | "owned" | "order" | "dollars"
	local profile = getProfile(player)
	if not profile or closing or profile.lockLost then
		return "unavailable"
	end
	if not rawget(WeaponData.Weapons, weaponId) or readLevel(level, WeaponData.MaxLevel) ~= level then
		return "unavailable"
	end
	local data = profile.data
	if not data.OwnedWeapons[weaponId] then
		return "order"
	end
	local current = WeaponData.GetLevel(data.WeaponLevels, weaponId)
	if level <= current then
		return "owned"
	end
	if level ~= current + 1 then
		return "order"
	end
	if not (price >= 0 and data.Dollars >= price) then
		return "dollars"
	end
	data.Dollars -= price
	data.WeaponLevels[weaponId] = level
	EconomyManager.Commit(player)
	return "ok"
end

-- The same for the crew: level 1 hires the worker
function EconomyManager.BuyWorker(
	player: Player,
	workerId: string,
	level: number,
	price: number
): "ok" | "unavailable" | "owned" | "order" | "dollars"
	local profile = getProfile(player)
	if not profile or closing or profile.lockLost then
		return "unavailable"
	end
	if not rawget(WorkerData.Workers, workerId) or readLevel(level, WorkerData.MaxLevel) ~= level then
		return "unavailable"
	end
	local data = profile.data
	local current = WorkerData.GetLevel(data.Crew, workerId)
	if level <= current then
		return "owned"
	end
	if level ~= current + 1 then
		return "order"
	end
	if not (price >= 0 and data.Dollars >= price) then
		return "dollars"
	end
	data.Dollars -= price
	data.Crew[workerId] = level
	EconomyManager.Commit(player)
	crewUpdatedEvent:Fire(player)
	return "ok"
end

-- Tells the crew to stop work, or to get back to it. False if the profile isn't loaded or the value isn't a boolean.
function EconomyManager.SetCrewResting(player: Player, resting: boolean): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or type(resting) ~= "boolean" then
		return false
	end
	if data.CrewResting ~= resting then
		data.CrewResting = resting
		EconomyManager.Commit(player)
		crewUpdatedEvent:Fire(player)
	end
	return true
end

function EconomyManager.HasProcessedReceipt(player: Player, purchaseId: string): boolean
	local data = EconomyManager.GetPlayerData(player)
	if not data or not data.ProcessedReceipts then
		return false
	end
	return data.ProcessedReceipts[purchaseId] == true
end

function EconomyManager.IsPurchaseInFlight(purchaseId: string): boolean
	return inFlightPurchases[purchaseId] == true
end

function EconomyManager.SaveRobuxPurchase(
	player: Player,
	purchaseId: string,
	applyGrant: (data: Types.PlayerData) -> boolean
): boolean
	local profile = getProfile(player)
	-- A purchase during shutdown would take the lock again after the final save released it
	if not profile or closing then
		warn(
			string.format(
				"[EconomyManager] Cannot save Robux purchase: profile not loaded for UserId %d",
				player.UserId
			)
		)
		return false
	end

	if inFlightPurchases[purchaseId] then
		return false
	end
	inFlightPurchases[purchaseId] = true

	local userId = player.UserId
	-- Queued behind earlier saves, and ahead of any later one (including the leave save)
	local success = runQueued(userId, function(): boolean
		settleSiege(profile)
		local copy = deepCopyPlayerData(profile.data)
		if not applyGrant(copy) then
			warn(string.format("[EconomyManager] Grant failed for UserId %d, purchaseId %s", userId, purchaseId))
			return false
		end

		local copyReceipts: { [string]: boolean } = copy.ProcessedReceipts or {}
		copyReceipts[purchaseId] = true
		copy.ProcessedReceipts = copyReceipts

		if not saveProfileData(profile, copy, false) then
			warn(
				string.format(
					"[EconomyManager] Failed to save Robux purchase %s for UserId %d after retries",
					purchaseId,
					userId
				)
			)
			return false
		end

		-- R2: Apply grant to live profile without replacing it. This also runs if the player has left,
		-- so the queued leave save keeps the grant.
		-- Settled first, so time that passed before the grant isn't taken out of it
		settleSiege(profile)
		applyGrant(profile.data)
		local liveReceipts: { [string]: boolean } = profile.data.ProcessedReceipts or {}
		liveReceipts[purchaseId] = true
		profile.data.ProcessedReceipts = liveReceipts
		profile.version += 1
		syncToClient(player)
		return true
	end)

	inFlightPurchases[purchaseId] = nil
	return success
end

return EconomyManager
