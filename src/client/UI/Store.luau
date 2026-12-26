--!strict
-- The armoury: weapons, skins, auras and cash packs, bought with dollars or Robux.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local ShopData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopData"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local Panel = require(script.Parent.Panel)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local TABS = {
	{ Id = "Weapon", Label = "Weapons" },
	{ Id = "Skin", Label = "Skins" },
	{ Id = "Aura", Label = "Auras" },
	{ Id = "Cash", Label = "Buy Cash" },
}

type Item = {
	Id: string,
	Name: string,
	Description: string,
	PriceDollars: number,
	PriceRobux: number?,
	GamePassId: number?,
	Color: Color3?,
}

local Store = {}

local panel: Panel.Panel
local list: ScrollingFrame
local activeTab = "Weapon"
local tabButtons: { [string]: TextButton } = {}
local buying = false

local function sortByPrice(items: { Item })
	table.sort(items, function(a, b)
		if a.PriceDollars == b.PriceDollars then
			return a.Name < b.Name
		end
		return a.PriceDollars < b.PriceDollars
	end)
end

local function itemsFor(category: string): { Item }
	local items: { Item } = {}
	if category == "Weapon" then
		for _, weapon in WeaponData do
			table.insert(items, {
				Id = weapon.Id,
				Name = weapon.Name,
				Description = string.format(
					"Damage %s, blast %s studs. %s",
					Theme.formatNumber(weapon.Damage),
					tostring(weapon.Radius),
					weapon.Description
				),
				PriceDollars = weapon.PriceDollars,
				PriceRobux = weapon.PriceRobux,
				GamePassId = weapon.GamePassId,
			})
		end
	else
		local source: { [string]: any } = if category == "Skin" then ShopData.Skins else ShopData.Auras
		for _, info in source do
			table.insert(items, {
				Id = info.Id,
				Name = info.Name,
				Description = info.Description,
				PriceDollars = info.PriceDollars,
				PriceRobux = info.PriceRobux,
				GamePassId = info.GamePassId,
				Color = info.Color,
			})
		end
	end
	sortByPrice(items)
	return items
end

-- Returns owned and equipped. Without data, only the free starter items count as owned.
local function ownership(category: string, item: Item): (boolean, boolean)
	local data = State.Data
	if not data then
		return item.PriceDollars == 0, false
	end
	local owned: { [string]: boolean }?
	local equipped: string
	if category == "Weapon" then
		owned, equipped = data.OwnedWeapons, data.EquippedWeapon
	elseif category == "Skin" then
		owned, equipped = data.OwnedSkins, data.EquippedSkin
	else
		owned, equipped = data.OwnedAuras, data.EquippedAura
	end
	return owned ~= nil and owned[item.Id] == true, equipped == item.Id
end

local function buy(category: string, itemId: string)
	if buying then
		return
	end
	buying = true
	task.spawn(function()
		local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.BuyItem)
		if remote and remote:IsA("RemoteFunction") then
			local ok, result = pcall(function()
				return remote:InvokeServer(category, itemId)
			end)
			if ok and type(result) == "table" then
				Toasts.Show(tostring(result.Message), if result.Success then "success" else "error")
			else
				Toasts.Show("The purchase did not go through. Try again.", "error")
			end
		end
		buying = false
	end)
end

local function equip(category: string, itemId: string)
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.EquipItem)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(category, itemId)
	end
end

local function itemButtons(category: string, item: Item): { Theme.ButtonSpec }
	local owned, equipped = ownership(category, item)
	if equipped then
		return { { Text = "Equipped", Color = Theme.Grey, Disabled = true } }
	elseif owned then
		return {
			{
				Text = "Equip",
				Color = Theme.Blue,
				OnClick = function()
					equip(category, item.Id)
				end,
			},
		}
	end

	local buttons: { Theme.ButtonSpec } = {
		{
			Text = "$" .. Theme.formatNumber(item.PriceDollars),
			Color = if State.Dollars >= item.PriceDollars then Theme.Green else Theme.Grey,
			OnClick = function()
				buy(category, item.Id)
			end,
		},
	}
	local passId = item.GamePassId
	if passId and item.PriceRobux and item.PriceRobux > 0 then
		table.insert(buttons, {
			Text = "R$ " .. tostring(item.PriceRobux),
			Color = Color3.fromRGB(32, 110, 80),
			OnClick = function()
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, passId)
			end,
		})
	end
	return buttons
end

local function populate()
	local scroll = list.CanvasPosition
	local restoreSelection = Panel.clear(list)
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == activeTab then Theme.Brass else Theme.OakDark
	end

	if activeTab == "Cash" then
		for index, pack in ShopData.CurrencyPacks do
			local card = Theme.card(list, {
				Title = pack.Name,
				Description = "Dollars added straight to your purse.",
				Compact = panel.IsCompact(),
				Buttons = {
					{
						Text = "R$ " .. tostring(pack.Robux),
						Color = Color3.fromRGB(32, 110, 80),
						OnClick = function()
							MarketplaceService:PromptProductPurchase(Players.LocalPlayer, pack.DevProductId)
						end,
					},
				},
			})
			card.LayoutOrder = index
		end
	else
		for index, item in itemsFor(activeTab) do
			local card = Theme.card(list, {
				Title = item.Name,
				TitleColor = item.Color,
				Description = item.Description,
				Compact = panel.IsCompact(),
				Buttons = itemButtons(activeTab, item),
			})
			card.LayoutOrder = index
		end
	end
	restoreSelection()
	list.CanvasPosition = scroll
end

local function refreshIfOpen()
	if panel.IsOpen() then
		populate()
	end
end

function Store.Toggle()
	if panel.IsOpen() then
		panel.Close()
	else
		panel.Open()
	end
end

function Store.Init()
	panel = Panel.new("Village Armoury")
	panel.OnRefresh = populate

	for index, tab in TABS do
		local button = Theme.button(panel.Body, {
			Text = tab.Label,
			Color = Theme.OakDark,
			OnClick = function()
				activeTab = tab.Id
				list.CanvasPosition = Vector2.zero
				populate()
			end,
		})
		button.Position = UDim2.new((index - 1) / #TABS, 2, 0, 0)
		button.Size = UDim2.new(1 / #TABS, -4, 0, 44)
		tabButtons[tab.Id] = button
	end

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, 52)
	holder.Size = UDim2.new(1, 0, 1, -52)
	holder.Parent = panel.Body
	list = Panel.list(holder)

	State.onData(refreshIfOpen)
	State.onDollars(refreshIfOpen)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(purchaser: Player, passId: number, wasPurchased: boolean)
			if purchaser ~= Players.LocalPlayer or not wasPurchased then
				return
			end
			local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.CheckGamePass)
			if remote and remote:IsA("RemoteEvent") then
				remote:FireServer(passId)
			end
		end
	)
end

return Store
