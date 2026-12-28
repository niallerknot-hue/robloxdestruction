--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))

-- 1. Create and setup Remote Instances in ReplicatedStorage
local function ensureRemoteEvent(name: string): RemoteEvent
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local newEvent = Instance.new("RemoteEvent")
	newEvent.Name = name
	newEvent.Parent = ReplicatedStorage
	return newEvent
end

local function ensureRemoteFunction(name: string): RemoteFunction
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	local newFunc = Instance.new("RemoteFunction")
	newFunc.Name = name
	newFunc.Parent = ReplicatedStorage
	return newFunc
end

ensureRemoteEvent(Constants.Remotes.RequestAttack)
ensureRemoteEvent(Constants.Remotes.DamageDealt)
ensureRemoteEvent(Constants.Remotes.CurrencyChanged)
ensureRemoteEvent(Constants.Remotes.EquipItem)
ensureRemoteEvent(Constants.Remotes.SyncInventory)
ensureRemoteEvent(Constants.Remotes.PlayDestructionFX)
ensureRemoteEvent(Constants.Remotes.NotifyMessage)
ensureRemoteEvent(Constants.Remotes.ComboChanged)
ensureRemoteEvent(Constants.Remotes.EventChanged)
ensureRemoteFunction(Constants.Remotes.BuyItem)
ensureRemoteFunction(Constants.Remotes.RequestRebirth)
ensureRemoteFunction(Constants.Remotes.ClaimDaily)
ensureRemoteFunction(Constants.Remotes.RentSiege)
ensureRemoteFunction(Constants.Remotes.SummonSiege)
ensureRemoteEvent(Constants.Remotes.DismissSiege)
ensureRemoteEvent(Constants.Remotes.FireSiege)
ensureRemoteEvent(Constants.Remotes.SiegeLaunched)
ensureRemoteEvent(Constants.Remotes.SiegeChanged)
ensureRemoteFunction(Constants.Remotes.PlaceCart)
ensureRemoteEvent(Constants.Remotes.RemoveCart)
ensureRemoteEvent(Constants.Remotes.CartControl)
ensureRemoteEvent(Constants.Remotes.BalloonLift)
ensureRemoteEvent(Constants.Remotes.BalloonExploded)
ensureRemoteEvent(Constants.Remotes.DropBalloonWeapon)
ensureRemoteEvent(Constants.Remotes.BalloonWeaponDropped)
ensureRemoteEvent(Constants.Remotes.FireVehicleGun)
ensureRemoteEvent(Constants.Remotes.VehicleGunFired)

-- 2. Require and initialize Subsystems
local CollisionManager = require(script.CollisionManager)
local EconomyManager = require(script.EconomyManager)
local DestructionEngine = require(script.DestructionEngine)
local ShopServer = require(script.ShopServer)
local ProgressionService = require(script.ProgressionService)
local LeaderboardService = require(script.LeaderboardService)
local SiegeService = require(script.SiegeService)
local RailService = require(script.RailService)
local BalloonService = require(script.BalloonService)
local VehicleGunService = require(script.VehicleGunService)
local BalloonWeaponService = require(script.BalloonWeaponService)
local TerrainGenerator = require(script.TerrainGenerator)
local VillageGenerator = require(script.VillageGenerator)
local World = require(script.World)

-- Characters wait until the whole map exists, so nobody spawns inside a building or falls through the world
Players.CharacterAutoLoads = false

CollisionManager.Init()
EconomyManager.Init()
DestructionEngine.Init()
ShopServer.Init()
ProgressionService.Init()
SiegeService.Init()
VehicleGunService.Init()
BalloonWeaponService.Init()

-- 3. Generate the terrain, the village and the outer areas.
-- An error in one step is logged, so a broken building can't stop players from spawning.
local function runStep(name: string, step: () -> ())
	local started = os.clock()
	local ok, err = (xpcall :: any)(step, debug.traceback)
	if ok then
		print(string.format("[Server] %s finished in %.2f s", name, os.clock() - started))
	else
		warn(string.format("[Server] %s failed: %s", name, tostring(err)))
	end
end

runStep("Terrain", TerrainGenerator.Generate)
runStep("Village", VillageGenerator.Generate)
runStep("World", World.Generate)
-- After the world, which tags the ticket counter and the balloon pad
runStep("Railway", RailService.Init)
runStep("Balloon", BalloonService.Init)
runStep("Leaderboard", LeaderboardService.Init)
runStep("Spawn", function()
	-- One spawn on the open side of the town square. Any other spawn in the place would drop players on a building.
	for _, instance in workspace:GetDescendants() do
		if instance:IsA("SpawnLocation") then
			instance.Enabled = false
		end
	end
	local spawnPoint = Instance.new("SpawnLocation")
	spawnPoint.Name = "TownSpawn"
	spawnPoint.Size = Vector3.new(12, 1, 6)
	spawnPoint.CFrame = CFrame.new(0, 0.55, 16) -- facing the well and the leaderboard
	spawnPoint.Anchored = true
	spawnPoint.CanCollide = false
	spawnPoint.CanQuery = false
	spawnPoint.Transparency = 1
	spawnPoint.Neutral = true
	spawnPoint.Duration = 0
	spawnPoint.Parent = workspace
end)

local function hasWeaponInBackpack(player: Player): boolean
	local currentBackpack = player:FindFirstChild("Backpack")
	if not currentBackpack or currentBackpack.Parent ~= player then
		return false
	end
	for _, child in currentBackpack:GetChildren() do
		if
			child:IsA("Tool")
			and child:GetAttribute("IsDestructionWeapon") == true
			and child.Parent == currentBackpack
		then
			return true
		end
	end
	return false
end

-- 4. Equip players with starting weapons when they spawn
local function equipPlayer(player: Player)
	local char = player.Character
	if not char or not char:IsDescendantOf(workspace) then
		return
	end

	local backpack = player:WaitForChild("Backpack", 5)
	if not backpack then
		warn(string.format("[Server] Backpack missing for player %s (%d) after 5s timeout", player.Name, player.UserId))
		return
	end

	local playerData = EconomyManager.GetPlayerData(player)
	local equippedWeapon = if playerData then playerData.EquippedWeapon else "sledgehammer"
	ShopServer.GivePlayerWeaponTool(player, equippedWeapon)

	if not hasWeaponInBackpack(player) then
		task.wait()
		if player:IsDescendantOf(Players) and char:IsDescendantOf(workspace) then
			ShopServer.GivePlayerWeaponTool(player, equippedWeapon)
			if not hasWeaponInBackpack(player) then
				warn(string.format("[Server] Weapon missing for %s (%d) after retry", player.Name, player.UserId))
			end
		end
	end

	if playerData and playerData.EquippedAura ~= "none" then
		ShopServer.ApplyAura(player, playerData.EquippedAura)
	end
end

local function onCharacterSpawned(player: Player, character: Model)
	task.spawn(function()
		if not character:IsDescendantOf(workspace) then
			local waitStart = os.clock()
			while not character:IsDescendantOf(workspace) do
				if not player:IsDescendantOf(Players) then
					return
				end
				if (os.clock() - waitStart) >= 5 then
					warn(
						string.format(
							"[Server] Character never reached workspace for %s (%d)",
							player.Name,
							player.UserId
						)
					)
					return
				end
				task.wait()
			end
		end

		local startTime = os.clock()
		while not EconomyManager.IsLoaded(player) do
			if not player:IsDescendantOf(Players) or not character:IsDescendantOf(workspace) then
				return
			end
			if (os.clock() - startTime) >= 15 then
				warn(
					string.format(
						"[Server] Timeout waiting for data to load for %s (%d). Giving default sledgehammer.",
						player.Name,
						player.UserId
					)
				)
				if player:IsDescendantOf(Players) and character:IsDescendantOf(workspace) then
					ShopServer.GivePlayerWeaponTool(player, "sledgehammer")
				end
				return
			end
			task.wait(0.1)
		end

		if not player:IsDescendantOf(Players) or not character:IsDescendantOf(workspace) then
			return
		end

		equipPlayer(player)
	end)
end

-- C2: When a profile finishes loading, if the player's character is already in the world, give the saved weapon and aura
EconomyManager.ProfileLoaded:Connect(function(player: Player)
	if player.Character and player.Character:IsDescendantOf(workspace) then
		equipPlayer(player)
	end
end)

local function setupPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterSpawned(player, character)
	end)
	if player.Character then
		onCharacterSpawned(player, player.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end

-- 5. The map is ready: let characters in
Players.CharacterAutoLoads = true
for _, player in Players:GetPlayers() do
	if not player.Character then
		task.spawn(function()
			player:LoadCharacter()
		end)
	end
end

print("[Server] Destruction Village Server systems fully running!")
