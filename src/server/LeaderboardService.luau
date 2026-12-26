--!strict
-- Top demolishers board in the town square
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local EconomyManager = require(script.Parent.EconomyManager)

local LeaderboardService = {}

local STORE_NAME = "DestructionTopDestroyed_v1"
local BOARD_POSITION = Vector3.new(-10, 0, -27)
local REFRESH_SECONDS = 120
local ENTRY_COUNT = 10
local SHUTDOWN_TIMEOUT = 25
local FALLBACK_TEXT = "The leaderboard is unavailable right now."

local store: OrderedDataStore? = nil
local label: TextLabel? = nil
local names: { [string]: string } = {}
local submitted: { [number]: number } = {}
local pendingWrites = 0

local function createPart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Wood
	part.Anchored = true
	part.Parent = parent
	return part
end

local function buildBoard()
	local folder = Instance.new("Folder")
	folder.Name = "Leaderboard"

	-- A part's front face is its -Z side, so this turns the front towards +Z
	local base = CFrame.lookAt(BOARD_POSITION, BOARD_POSITION + Vector3.zAxis)
	local wood = Color3.fromRGB(70, 45, 28)
	for _, x in { -5.5, 5.5 } do
		createPart(folder, "Post", Vector3.new(0.8, 13, 0.8), base * CFrame.new(x, 6.5, 0), wood)
	end
	local board = createPart(folder, "Board", Vector3.new(10.2, 9, 0.5), base * CFrame.new(0, 8, 0), wood)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = board

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Color3.fromRGB(235, 220, 180)
	text.TextColor3 = Color3.fromRGB(55, 35, 20)
	text.Font = Enum.Font.Antique
	text.TextSize = 30
	text.Text = "Top Demolishers\n\nLoading..."
	text.Parent = gui

	label = text
	folder.Parent = workspace
end

-- The total only ever grows, so an older write can't lower it
local function submit(userId: number, total: number)
	local ordered = store
	local score = math.floor(total)
	if not ordered or score <= 0 or submitted[userId] == score then
		return
	end
	pendingWrites += 1
	local success, err = pcall(function()
		ordered:UpdateAsync(tostring(userId), function(old: number?): number
			return math.max(old or 0, score)
		end)
	end)
	pendingWrites -= 1
	if success then
		submitted[userId] = score
	else
		warn(string.format("[LeaderboardService] Score save failed for UserId %d: %s", userId, tostring(err)))
	end
end

local function submitLoadedPlayers()
	for _, player in Players:GetPlayers() do
		local data = EconomyManager.GetPlayerData(player)
		if data then
			task.spawn(submit, player.UserId, data.Stats.TotalDestroyed)
		end
	end
end

local function getName(key: string): string
	local cached = names[key]
	if cached then
		return cached
	end
	local success, name = pcall(function()
		return Players:GetNameFromUserIdAsync(tonumber(key) :: number)
	end)
	if success then
		names[key] = name
		return name
	end
	return "Unknown"
end

local function readBoardText(): string?
	local ordered = store
	if not ordered then
		return nil
	end
	local success, result = pcall(function(): { any }
		return ordered:GetSortedAsync(false, ENTRY_COUNT):GetCurrentPage()
	end)
	if not success then
		warn(string.format("[LeaderboardService] Refresh failed: %s", tostring(result)))
		return nil
	end

	local lines = { "Top Demolishers", "" }
	for rank, entry in result do
		table.insert(lines, string.format("%d. %s - %d", rank, getName(entry.key), entry.value))
	end
	if #result == 0 then
		table.insert(lines, "No demolishers yet. Be the first!")
	end
	return table.concat(lines, "\n")
end

local function runRefresh()
	local hasText = false
	while true do
		submitLoadedPlayers()

		local text = readBoardText()
		local board = label
		if board then
			if text then
				board.Text = text
				hasText = true
			elseif not hasText then
				board.Text = "Top Demolishers\n\n" .. FALLBACK_TEXT
			end
		end
		task.wait(REFRESH_SECONDS)
	end
end

function LeaderboardService.Init()
	buildBoard()

	-- An unpublished Studio place has no DataStores, so the board shows the fallback text
	if not EconomyManager.UsingMemoryStore then
		local success, result = pcall(function()
			return DataStoreService:GetOrderedDataStore(STORE_NAME)
		end)
		if success then
			store = result
		else
			warn(string.format("[LeaderboardService] Failed to get OrderedDataStore: %s", tostring(result)))
		end
	end

	EconomyManager.ProfileReleased:Connect(function(userId: number, total: number)
		submit(userId, total)
		submitted[userId] = nil
	end)

	game:BindToClose(function()
		submitLoadedPlayers()
		-- Lets deferred ProfileReleased handlers start their writes before counting
		task.wait()
		local deadline = os.clock() + SHUTDOWN_TIMEOUT
		while pendingWrites > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	task.spawn(runRefresh)
end

return LeaderboardService
