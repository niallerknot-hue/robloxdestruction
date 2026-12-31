--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local ShopData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopData"))
local VehicleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleData"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local WorkerData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorkerData"))
local EconomyManager = require(script.Parent.EconomyManager)
local WeaponModels = require(script.Parent.WeaponModels)

local ShopServer = {}

-- Requests per second and burst size for each client remote
local RATE_LIMITS = {
	Buy = { Rate = 3, Burst = 5 },
	Equip = { Rate = 5, Burst = 8 },
}

local buckets: { [Player]: { [string]: { Tokens: number, Last: number } } } = {}

local function allow(player: Player, action: "Buy" | "Equip"): boolean
	-- A request can arrive after the player has left; don't recreate their entry
	if not player:IsDescendantOf(Players) then
		return false
	end
	local limit = RATE_LIMITS[action]
	local now = os.clock()
	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end
	local bucket = playerBuckets[action]
	if not bucket then
		bucket = { Tokens = limit.Burst, Last = now }
		playerBuckets[action] = bucket
	end
	bucket.Tokens = math.min(limit.Burst, bucket.Tokens + (now - bucket.Last) * limit.Rate)
	bucket.Last = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

function ShopServer.Init()
	Players.PlayerRemoving:Connect(function(player: Player)
		buckets[player] = nil
	end)

	-- Handle In-Game Currency purchases via RemoteFunction
	local buyRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.BuyItem) :: RemoteFunction?
	if buyRemote then
		buyRemote.OnServerInvoke = function(player: Player, itemCategory: unknown, itemId: unknown)
			if not allow(player, "Buy") then
				return { Success = false, Message = "Please slow down." }
			end
			if type(itemCategory) ~= "string" or type(itemId) ~= "string" then
				return { Success = false, Message = "Invalid request." }
			end
			return ShopServer.ProcessPurchase(player, itemCategory, itemId)
		end
	end

	-- Handle Equip requests via RemoteEvent
	local equipRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.EquipItem) :: RemoteEvent?
	if equipRemote then
		equipRemote.OnServerEvent:Connect(function(player: Player, itemCategory: unknown, itemId: unknown)
			if not allow(player, "Equip") then
				return
			end
			if type(itemCategory) ~= "string" or type(itemId) ~= "string" then
				return
			end
			ShopServer.ProcessEquip(player, itemCategory, itemId)
		end)
	end

	-- MarketplaceService ProcessReceipt for Robux purchases
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local userId = receiptInfo.PlayerId
		local productId = receiptInfo.ProductId
		local purchaseId = receiptInfo.PurchaseId
		local player = Players:GetPlayerByUserId(userId)

		-- 1. Player not in the server: return NotProcessedYet
		if not player then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- 2. EconomyManager.IsLoaded(player) is false: log a warn and return NotProcessedYet
		if not EconomyManager.IsLoaded(player) then
			warn(string.format("[ShopServer] Player %d data not loaded yet for purchase %s", userId, purchaseId))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- 3. The PurchaseId is already in the profile's ProcessedReceipts: return PurchaseGranted
		if EconomyManager.HasProcessedReceipt(player, purchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end

		-- R3: If the purchase is already in flight, return NotProcessedYet so Roblox retries later
		if EconomyManager.IsPurchaseInFlight(purchaseId) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		-- 4-6. Apply grant to copy, save before grant, apply grant to live profile only on save success
		local success = ShopServer.GrantRobuxPurchase(player, productId, purchaseId)
		if success then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		else
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end

	-- Connect EconomyManager.ProfileLoaded to sync game passes
	EconomyManager.ProfileLoaded:Connect(function(player: Player)
		ShopServer.SyncGamePasses(player)
	end)

	for _, player in Players:GetPlayers() do
		if EconomyManager.IsLoaded(player) then
			ShopServer.SyncGamePasses(player)
		end
	end

	print("[ShopServer] Shop and Monetization server initialized.")
end

local function buyVehicleUpgrade(player: Player, itemId: string): { Success: boolean, Message: string }
	local vehicleId, upgradeId, digits = string.match(itemId, "^(%a+)%.(%a+)%.(%d)$")
	local level = tonumber(digits)
	local upgrade = if vehicleId and upgradeId then VehicleData.GetUpgrade(vehicleId, upgradeId) else nil
	if not vehicleId or not upgradeId or not upgrade or not level or level < 1 or level > VehicleData.MaxLevel then
		return { Success = false, Message = "That upgrade does not exist." }
	end

	local price = VehicleData.GetPrice(vehicleId, level)
	local status = EconomyManager.BuyVehicleUpgrade(player, vehicleId, upgradeId, level, price)
	if status == "owned" then
		return { Success = false, Message = "You already have that upgrade." }
	elseif status == "order" then
		return { Success = false, Message = "Buy the level before it first." }
	elseif status == "dollars" then
		return { Success = false, Message = string.format("Insufficient Dollars ($%d needed).", price) }
	elseif status ~= "ok" then
		return { Success = false, Message = "Player data not loaded." }
	end
	local name = VehicleData.Vehicles[vehicleId].Name
	-- Values[1] is level 0, so a level's name is one further along
	local unlocked = upgrade.Names and upgrade.Names[level + 1]
	if unlocked then
		return { Success = true, Message = string.format("%s unlocked for the %s!", unlocked, name) }
	end
	return { Success = true, Message = string.format("%s %s upgraded to level %d!", name, upgrade.Name, level) }
end

type Result = { Success: boolean, Message: string }

-- The answer for an EconomyManager status that isn't "ok"
local function refusal(status: string, price: number): Result
	if status == "owned" then
		return { Success = false, Message = "You already have that." }
	elseif status == "order" then
		return { Success = false, Message = "Buy the level before it first." }
	elseif status == "dollars" then
		return { Success = false, Message = string.format("Insufficient Dollars ($%d needed).", price) }
	end
	return { Success = false, Message = "Player data not loaded." }
end

local function buyWeapon(player: Player, data: Types.PlayerData, weaponId: string): Result
	local weapon = rawget(WeaponData.Weapons, weaponId)
	if not weapon then
		return { Success = false, Message = "Weapon does not exist." }
	end
	if data.OwnedWeapons[weaponId] then
		return { Success = false, Message = "Weapon already owned." }
	end
	-- Nothing below yields, so the dollars and the weapon go together
	if not EconomyManager.SpendDollars(player, weapon.PriceDollars) then
		return refusal("dollars", weapon.PriceDollars)
	end
	EconomyManager.UnlockWeapon(player, weaponId)
	ShopServer.GiveWeapons(player)
	return { Success = true, Message = "Successfully purchased " .. weapon.Name .. "!" }
end

local function buyWeaponUpgrade(player: Player, itemId: string): Result
	local weaponId, digits = string.match(itemId, "^([%a_]+)%.(%d)$")
	local weapon = if weaponId then rawget(WeaponData.Weapons, weaponId) else nil
	local level = tonumber(digits)
	if not weaponId or not weapon or not level or level < 2 or level > WeaponData.MaxLevel then
		return { Success = false, Message = "That upgrade does not exist." }
	end
	local price = WeaponData.GetUpgradePrice(weaponId, level)
	local status = EconomyManager.BuyWeaponUpgrade(player, weaponId, level, price)
	if status ~= "ok" then
		return refusal(status, price)
	end
	ShopServer.GiveWeapons(player)
	return { Success = true, Message = string.format("%s upgraded to level %d!", weapon.Name, level) }
end

local function buyWorker(player: Player, itemId: string): Result
	local workerId, digits = string.match(itemId, "^([%a_]+)%.(%d)$")
	local worker = if workerId then rawget(WorkerData.Workers, workerId) else nil
	local level = tonumber(digits)
	if not workerId or not worker or not level or level < 1 or level > WorkerData.MaxLevel then
		return { Success = false, Message = "That worker does not exist." }
	end
	local price = WorkerData.GetPrice(workerId, level)
	local status = EconomyManager.BuyWorker(player, workerId, level, price)
	if status ~= "ok" then
		return refusal(status, price)
	end
	if level == 1 then
		return { Success = true, Message = string.format("%s hired!", worker.Name) }
	end
	return { Success = true, Message = string.format("%s upgraded to level %d!", worker.Name, level) }
end

function ShopServer.ProcessPurchase(player: Player, category: string, itemId: string): Result
	local playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return { Success = false, Message = "Player data not loaded." }
	end

	if category == "Weapon" then
		return buyWeapon(player, playerData, itemId)
	elseif category == "WeaponUpgrade" then
		return buyWeaponUpgrade(player, itemId)
	elseif category == "Worker" then
		return buyWorker(player, itemId)
	elseif category == "Skin" then
		local skin = ShopData.Skins[itemId]
		if not skin then
			return { Success = false, Message = "Skin does not exist." }
		end
		if playerData.OwnedSkins[itemId] then
			return { Success = false, Message = "Skin already owned." }
		end
		if not EconomyManager.SpendDollars(player, skin.PriceDollars) then
			return refusal("dollars", skin.PriceDollars)
		end

		EconomyManager.UnlockSkin(player, itemId)
		EconomyManager.EquipSkin(player, itemId)
		ShopServer.GiveWeapons(player)
		return { Success = true, Message = "Successfully purchased " .. skin.Name .. " skin!" }
	elseif category == "Aura" then
		local aura = ShopData.Auras[itemId]
		if not aura then
			return { Success = false, Message = "Aura does not exist." }
		end
		if playerData.OwnedAuras[itemId] then
			return { Success = false, Message = "Aura already owned." }
		end
		if not EconomyManager.SpendDollars(player, aura.PriceDollars) then
			return refusal("dollars", aura.PriceDollars)
		end

		EconomyManager.UnlockAura(player, itemId)
		EconomyManager.EquipAura(player, itemId)
		ShopServer.ApplyAura(player, itemId)
		return { Success = true, Message = "Successfully purchased " .. aura.Name .. " aura!" }
	elseif category == "VehicleUpgrade" then
		return buyVehicleUpgrade(player, itemId)
	end

	return { Success = false, Message = "Invalid item category." }
end

function ShopServer.ProcessEquip(player: Player, category: string, itemId: string)
	local playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return
	end

	if category == "Skin" and playerData.OwnedSkins[itemId] then
		EconomyManager.EquipSkin(player, itemId)
		ShopServer.GiveWeapons(player)
	elseif category == "Aura" and playerData.OwnedAuras[itemId] then
		EconomyManager.EquipAura(player, itemId)
		ShopServer.ApplyAura(player, itemId)
	end
end

function ShopServer.GrantRobuxPurchase(player: Player, productId: number, purchaseId: string): boolean
	-- Check Currency Packs
	for _, pack in ShopData.CurrencyPacks do
		if pack.DevProductId > 0 and pack.DevProductId == productId then
			return EconomyManager.SaveRobuxPurchase(player, purchaseId, function(copy)
				copy.Dollars += pack.Dollars
				copy.Stats.TotalEarnings += pack.Dollars
				return true
			end)
		end
	end

	-- B3: For a ProductId that doesn't match any product, log a warn with the ProductId and return NotProcessedYet (false)
	warn(string.format("[ShopServer] Unknown ProductId %d for UserId %d", productId, player.UserId))
	return false
end

function ShopServer.SyncGamePasses(player: Player)
	task.spawn(function()
		local passItems = {}
		for skinId, skin in ShopData.Skins do
			if skin.GamePassId then
				table.insert(passItems, { Category = "Skin", Id = skinId, PassId = skin.GamePassId })
			end
		end
		for auraId, aura in ShopData.Auras do
			if aura.GamePassId then
				table.insert(passItems, { Category = "Aura", Id = auraId, PassId = aura.GamePassId })
			end
		end

		for _, item in passItems do
			if not player:IsDescendantOf(Players) then
				return
			end

			local playerData = EconomyManager.GetPlayerData(player)
			local alreadyOwned = false
			if playerData then
				if item.Category == "Skin" then
					alreadyOwned = playerData.OwnedSkins[item.Id] == true
				elseif item.Category == "Aura" then
					alreadyOwned = playerData.OwnedAuras[item.Id] == true
				end
			end

			if not alreadyOwned then
				local maxAttempts = 3
				local querySuccess = false
				local ownsPass = false
				local lastError: any = nil

				for attempt = 1, maxAttempts do
					if not player:IsDescendantOf(Players) then
						return
					end

					local s, r = pcall(function()
						return MarketplaceService:UserOwnsGamePassAsync(player.UserId, item.PassId)
					end)
					if s then
						querySuccess = true
						ownsPass = r == true
						break
					else
						lastError = r
						if attempt < maxAttempts then
							task.wait(1)
						end
					end
				end

				if not querySuccess then
					warn(
						string.format(
							"[ShopServer] UserOwnsGamePassAsync final failure for UserId %d, GamePassId %d after %d attempts: %s",
							player.UserId,
							item.PassId,
							maxAttempts,
							tostring(lastError)
						)
					)
				elseif ownsPass then
					if not player:IsDescendantOf(Players) then
						return
					end
					if item.Category == "Skin" then
						EconomyManager.UnlockSkin(player, item.Id)
					elseif item.Category == "Aura" then
						EconomyManager.UnlockAura(player, item.Id)
					end
				end
			end
		end
	end)
end

-- The player's tool for a weapon, in their hand or their backpack
function ShopServer.FindWeapon(player: Player, weaponId: string): Tool?
	local character: Instance? = player.Character
	local backpack = player:FindFirstChild("Backpack")
	-- Either may be missing, which would end an array early, so they are named
	for _, container in { Hand = character, Pack = backpack } :: { [string]: Instance } do
		for _, item in container:GetChildren() do
			if item:IsA("Tool") and item:GetAttribute("WeaponId") == weaponId then
				return item
			end
		end
	end
	return nil
end

-- Gives an existing tool the look of a freshly built one, so a held weapon never leaves the hand
local function restyle(tool: Tool, built: Tool)
	local handle = tool:FindFirstChild("Handle")
	local newHandle = built:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") or not newHandle or not newHandle:IsA("BasePart") then
		return
	end
	for _, child in tool:GetChildren() do
		if child ~= handle then
			child:Destroy()
		end
	end
	handle:ClearAllChildren()
	handle.Size = newHandle.Size
	handle.Color = newHandle.Color
	handle.Material = newHandle.Material
	handle.Transparency = newHandle.Transparency
	tool.Grip = built.Grip
	for name, value in built:GetAttributes() do
		tool:SetAttribute(name, value)
	end

	-- Moved first, so welds that keep relative positions join them where they belong
	local shift = handle.CFrame * newHandle.CFrame:Inverse()
	for _, item in built:GetDescendants() do
		if item:IsA("BasePart") and item ~= newHandle then
			item.CFrame = shift * item.CFrame
		end
	end
	for _, item in built:GetDescendants() do
		if item:IsA("WeldConstraint") or item:IsA("JointInstance") then
			local joint = item :: any
			if joint.Part0 == newHandle then
				joint.Part0 = handle
			end
			if joint.Part1 == newHandle then
				joint.Part1 = handle
			end
		end
	end
	for _, child in newHandle:GetChildren() do
		child.Parent = handle
	end
	for _, child in built:GetChildren() do
		if child ~= newHandle then
			child.Parent = tool
		end
	end
end

-- Puts every owned weapon in the hotbar, in WeaponData.Order, and brings the ones already there up to date
function ShopServer.GiveWeapons(player: Player)
	local backpack = player:FindFirstChild("Backpack")
	if not backpack then
		return
	end
	-- Without data, only the starter
	local data = EconomyManager.GetPlayerData(player)
	local skinId = if data then data.EquippedSkin else "default"
	local skin = ShopData.Skins[skinId] or ShopData.Skins.default

	for _, weaponId in WeaponData.Order do
		local owned = weaponId == WeaponData.StarterId or (data ~= nil and data.OwnedWeapons[weaponId] == true)
		if not owned then
			continue
		end
		local weapon = WeaponData.Weapons[weaponId]
		local level = WeaponData.GetLevel(if data then data.WeaponLevels else nil, weaponId)
		local tool = ShopServer.FindWeapon(player, weaponId)
		if tool and tool:GetAttribute("Level") == level and tool:GetAttribute("SkinId") == skin.Id then
			continue
		end

		local built = WeaponModels.Build(weapon, skin, level)
		if tool then
			restyle(tool, built)
			built:Destroy()
		else
			tool = built
			built.Name = weapon.Name
			built.CanBeDropped = false
			built:SetAttribute("IsDestructionWeapon", true)
			built:SetAttribute("WeaponId", weapon.Id)
			built:SetAttribute("AimMode", weapon.AimMode)
		end
		local current = tool :: Tool
		current:SetAttribute("SkinId", skin.Id)
		current:SetAttribute("Level", level)
		if current == built then
			current.Parent = backpack
		end
	end
end

-- Puts the starter weapon in an empty-handed player's hand
function ShopServer.ReadyStarter(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then
		return
	end
	-- Deferred, so the backpack has the tool before it moves
	task.defer(function()
		local tool = ShopServer.FindWeapon(player, WeaponData.StarterId)
		if tool and humanoid.Health > 0 and not humanoid.Sit and not character:FindFirstChildOfClass("Tool") then
			humanoid:EquipTool(tool)
		end
	end)
end

function ShopServer.ApplyAura(player: Player, auraId: string)
	local char = player.Character
	if not char then
		return
	end

	local rootPart = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	-- Clean up existing aura
	local existingAura = rootPart:FindFirstChild("PlayerAuraAttachment")
	if existingAura then
		existingAura:Destroy()
	end

	if auraId == "none" then
		return
	end

	local auraInfo = ShopData.Auras[auraId]
	if not auraInfo then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "PlayerAuraAttachment"
	attachment.Parent = rootPart

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "AuraEmitter"
	emitter.Color = ColorSequence.new(auraInfo.Color, auraInfo.SecondaryColor or auraInfo.Color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Rate = 25
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(45, 45)
	emitter.LightEmission = 0.8
	emitter.Parent = attachment
end

return ShopServer
