--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local ShopData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopData"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local EconomyManager = require(script.Parent.EconomyManager)
local WeaponModels = require(script.Parent.WeaponModels)

local ShopServer = {}

-- Waits between ownership checks after a game pass purchase, about 60 s in total.
-- UserOwnsGamePassAsync can keep returning a cached false for a while.
local PASS_CHECK_DELAYS = { 0, 2, 3, 5, 8, 12, 15, 15 }
-- Passes being confirmed; true if the player was told about it
local pendingPasses: { [Player]: { [number]: boolean } } = {}

-- Requests per second and burst size for each client remote
local RATE_LIMITS = {
	Buy = { Rate = 3, Burst = 5 },
	Equip = { Rate = 5, Burst = 8 },
	CheckPass = { Rate = 0.5, Burst = 5 },
}

local buckets: { [Player]: { [string]: { Tokens: number, Last: number } } } = {}

local function allow(player: Player, action: "Buy" | "Equip" | "CheckPass"): boolean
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
		pendingPasses[player] = nil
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

	-- MarketplaceService PromptGamePassPurchaseFinished for game pass purchases
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, wasPurchased: boolean)
			-- This event alone proves nothing, so ownership is always checked
			if wasPurchased then
				ShopServer.ConfirmGamePass(player, passId, true)
			end
		end
	)

	-- Handle CheckGamePass RemoteEvent from client
	local checkPassRemote = ReplicatedStorage:FindFirstChild(Constants.Remotes.CheckGamePass) :: RemoteEvent?
	if checkPassRemote then
		checkPassRemote.OnServerEvent:Connect(function(player: Player, passId: unknown)
			if not allow(player, "CheckPass") then
				return
			end
			-- Rejects NaN, infinities and fractions
			if type(passId) ~= "number" or passId % 1 ~= 0 or passId <= 0 then
				return
			end
			ShopServer.ConfirmGamePass(player, passId, false)
		end)
	end

	print("[ShopServer] Shop and Monetization server initialized.")
end

function ShopServer.ProcessPurchase(
	player: Player,
	category: string,
	itemId: string
): { Success: boolean, Message: string }
	local playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return { Success = false, Message = "Player data not loaded." }
	end

	if category == "Weapon" then
		local weapon = WeaponData[itemId]
		if not weapon then
			return { Success = false, Message = "Weapon does not exist." }
		end
		if playerData.OwnedWeapons[itemId] then
			return { Success = false, Message = "Weapon already owned." }
		end
		if not EconomyManager.SpendDollars(player, weapon.PriceDollars) then
			return {
				Success = false,
				Message = "Insufficient Dollars ($" .. tostring(weapon.PriceDollars) .. " needed).",
			}
		end

		EconomyManager.UnlockWeapon(player, itemId)
		EconomyManager.EquipWeapon(player, itemId)
		ShopServer.GivePlayerWeaponTool(player, itemId)
		return { Success = true, Message = "Successfully purchased " .. weapon.Name .. "!" }
	elseif category == "Skin" then
		local skin = ShopData.Skins[itemId]
		if not skin then
			return { Success = false, Message = "Skin does not exist." }
		end
		if playerData.OwnedSkins[itemId] then
			return { Success = false, Message = "Skin already owned." }
		end
		if not EconomyManager.SpendDollars(player, skin.PriceDollars) then
			return { Success = false, Message = "Insufficient Dollars ($" .. tostring(skin.PriceDollars) .. " needed)." }
		end

		EconomyManager.UnlockSkin(player, itemId)
		EconomyManager.EquipSkin(player, itemId)
		-- B6: Call ShopServer.GivePlayerWeaponTool with the equipped weapon
		ShopServer.GivePlayerWeaponTool(player, playerData.EquippedWeapon)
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
			return { Success = false, Message = "Insufficient Dollars ($" .. tostring(aura.PriceDollars) .. " needed)." }
		end

		EconomyManager.UnlockAura(player, itemId)
		EconomyManager.EquipAura(player, itemId)
		ShopServer.ApplyAura(player, itemId)
		return { Success = true, Message = "Successfully purchased " .. aura.Name .. " aura!" }
	end

	return { Success = false, Message = "Invalid item category." }
end

function ShopServer.ProcessEquip(player: Player, category: string, itemId: string)
	local playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return
	end

	if category == "Weapon" and playerData.OwnedWeapons[itemId] then
		EconomyManager.EquipWeapon(player, itemId)
		ShopServer.GivePlayerWeaponTool(player, itemId)
	elseif category == "Skin" and playerData.OwnedSkins[itemId] then
		EconomyManager.EquipSkin(player, itemId)
		-- Re-equip current tool to apply new skin
		ShopServer.GivePlayerWeaponTool(player, playerData.EquippedWeapon)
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

	-- Siege rentals. A paid grant adds to the stored time and ignores the dollar rental cap.
	for engineId, engine in SiegeData.Engines do
		if engine.DevProductId > 0 and engine.DevProductId == productId then
			local saved = EconomyManager.SaveRobuxPurchase(player, purchaseId, function(copy)
				copy.SiegeTime[engineId] = (copy.SiegeTime[engineId] or 0) + engine.RobuxMinutes * 60
				return true
			end)
			if saved then
				local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
				if remote and player:IsDescendantOf(Players) then
					local message = string.format("%d minutes of %s added!", engine.RobuxMinutes, engine.Name)
					remote:FireClient(player, message, "success")
				end
			end
			return saved
		end
	end

	-- B3: For a ProductId that doesn't match any product, log a warn with the ProductId and return NotProcessedYet (false)
	warn(string.format("[ShopServer] Unknown ProductId %d for UserId %d", productId, player.UserId))
	return false
end

local function findItemByGamePassId(passId: number): { Category: string, Id: string, Info: any }?
	for weaponId, weapon in WeaponData do
		if weapon.GamePassId == passId then
			return { Category = "Weapon", Id = weaponId, Info = weapon }
		end
	end
	for skinId, skin in ShopData.Skins do
		if skin.GamePassId == passId then
			return { Category = "Skin", Id = skinId, Info = skin }
		end
	end
	for auraId, aura in ShopData.Auras do
		if aura.GamePassId == passId then
			return { Category = "Aura", Id = auraId, Info = aura }
		end
	end
	return nil
end

function ShopServer.GrantGamePass(player: Player, passId: number): boolean
	local item = findItemByGamePassId(passId)
	if not item then
		warn(string.format("[ShopServer] Unknown GamePassId %d for UserId %d", passId, player.UserId))
		return false
	end

	local playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return false
	end

	local isOwned = false
	if item.Category == "Weapon" then
		isOwned = playerData.OwnedWeapons[item.Id] == true
	elseif item.Category == "Skin" then
		isOwned = playerData.OwnedSkins[item.Id] == true
	elseif item.Category == "Aura" then
		isOwned = playerData.OwnedAuras[item.Id] == true
	end

	if isOwned then
		return true
	end

	local success, ownsPass = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)

	if not success then
		warn(
			string.format(
				"[ShopServer] UserOwnsGamePassAsync failed for UserId %d, GamePassId %d: %s",
				player.UserId,
				passId,
				tostring(ownsPass)
			)
		)
		return false
	end

	if not ownsPass then
		return false
	end

	-- Check ownership again after the web call returns, because two calls can overlap
	if not player:IsDescendantOf(Players) then
		return false
	end
	playerData = EconomyManager.GetPlayerData(player)
	if not playerData then
		return false
	end

	local alreadyOwned = false
	if item.Category == "Weapon" then
		alreadyOwned = playerData.OwnedWeapons[item.Id] == true
	elseif item.Category == "Skin" then
		alreadyOwned = playerData.OwnedSkins[item.Id] == true
	elseif item.Category == "Aura" then
		alreadyOwned = playerData.OwnedAuras[item.Id] == true
	end

	if alreadyOwned then
		return true
	end

	if item.Category == "Weapon" then
		EconomyManager.UnlockWeapon(player, item.Id)
		EconomyManager.EquipWeapon(player, item.Id)
		ShopServer.GivePlayerWeaponTool(player, item.Id)
	elseif item.Category == "Skin" then
		EconomyManager.UnlockSkin(player, item.Id)
		EconomyManager.EquipSkin(player, item.Id)
		local currentWeapon = if playerData then playerData.EquippedWeapon else "sledgehammer"
		ShopServer.GivePlayerWeaponTool(player, currentWeapon)
	elseif item.Category == "Aura" then
		EconomyManager.UnlockAura(player, item.Id)
		EconomyManager.EquipAura(player, item.Id)
		ShopServer.ApplyAura(player, item.Id)
	end

	return true
end

local function notify(player: Player, message: string, kind: "info" | "success" | "error")
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.NotifyMessage) :: RemoteEvent?
	if remote then
		remote:FireClient(player, message, kind)
	end
end

-- Checks ownership until it is confirmed or time runs out. One loop per player and pass.
function ShopServer.ConfirmGamePass(player: Player, passId: number, announce: boolean)
	if not player:IsDescendantOf(Players) or not findItemByGamePassId(passId) then
		return
	end
	local pending = pendingPasses[player]
	if not pending then
		pending = {}
		pendingPasses[player] = pending
	end
	local running = pending[passId] ~= nil
	if announce and not pending[passId] then
		notify(player, "Confirming your purchase...", "info")
	end
	pending[passId] = pending[passId] or announce
	if running then
		return
	end

	task.spawn(function()
		local granted = false
		for _, delaySeconds in PASS_CHECK_DELAYS do
			task.wait(delaySeconds)
			if not player:IsDescendantOf(Players) then
				return
			end
			if ShopServer.GrantGamePass(player, passId) then
				granted = true
				break
			end
		end
		if pending[passId] then
			if granted then
				notify(player, "Purchase confirmed!", "success")
			else
				notify(player, "Your purchase isn't confirmed yet. Rejoin in a few minutes to receive it.", "info")
			end
		end
		pending[passId] = nil
	end)
end

function ShopServer.SyncGamePasses(player: Player)
	task.spawn(function()
		local passItems = {}
		for weaponId, weapon in WeaponData do
			if weapon.GamePassId then
				table.insert(passItems, { Category = "Weapon", Id = weaponId, PassId = weapon.GamePassId })
			end
		end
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
				if item.Category == "Weapon" then
					alreadyOwned = playerData.OwnedWeapons[item.Id] == true
				elseif item.Category == "Skin" then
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
					if item.Category == "Weapon" then
						EconomyManager.UnlockWeapon(player, item.Id)
					elseif item.Category == "Skin" then
						EconomyManager.UnlockSkin(player, item.Id)
					elseif item.Category == "Aura" then
						EconomyManager.UnlockAura(player, item.Id)
					end
				end
			end
		end
	end)
end

function ShopServer.GivePlayerWeaponTool(player: Player, weaponId: string)
	local char = player.Character
	local backpack = player:FindFirstChild("Backpack")
	if not backpack then
		return
	end

	local weapon = WeaponData[weaponId] or WeaponData["sledgehammer"]
	local playerData = EconomyManager.GetPlayerData(player)
	local skinId = if playerData then playerData.EquippedSkin else "default"
	local skin = ShopData.Skins[skinId] or ShopData.Skins["default"]

	-- Remove existing weapons from backpack & character, noting whether one was in hand
	local wasHeld = false
	for _, item in backpack:GetChildren() do
		if item:IsA("Tool") and item:GetAttribute("IsDestructionWeapon") then
			wasHeld = wasHeld or item:GetAttribute("EquipPending") == true
			item:Destroy()
		end
	end
	if char then
		for _, item in char:GetChildren() do
			if item:IsA("Tool") and item:GetAttribute("IsDestructionWeapon") then
				wasHeld = true
				item:Destroy()
			end
		end
	end

	local tool = WeaponModels.Build(weapon, skin)
	tool.Name = weapon.Name
	tool.CanBeDropped = false
	tool:SetAttribute("IsDestructionWeapon", true)
	tool:SetAttribute("WeaponId", weapon.Id)
	tool:SetAttribute("Damage", weapon.Damage)
	tool:SetAttribute("Radius", weapon.Radius)
	tool:SetAttribute("Cooldown", weapon.Cooldown)
	tool:SetAttribute("AimMode", weapon.AimMode)
	tool.Parent = backpack

	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if wasHeld and humanoid then
		-- Deferred so callers that look in the Backpack straight afterwards still find it
		tool:SetAttribute("EquipPending", true)
		task.defer(function()
			if tool.Parent == backpack and humanoid.Health > 0 then
				tool:SetAttribute("EquipPending", nil)
				humanoid:EquipTool(tool)
			end
		end)
	end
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
