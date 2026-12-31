--!strict
-- The armoury: weapons, the wrecking crew, skins, auras, siege rentals and vehicle upgrades for dollars, and dollars for Robux.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local ShopData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShopData"))
local SiegeData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SiegeData"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local VehicleData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VehicleData"))
local WeaponData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponData"))
local WorkerData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorkerData"))
local SiegeState = require(script.Parent.Parent.SiegeState)
local Panel = require(script.Parent.Panel)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local Toasts = require(script.Parent.Toasts)

local TABS = {
	{ Id = "Weapon", Label = "Weapons" },
	{ Id = "Crew", Label = "Crew" },
	{ Id = "Skin", Label = "Skins" },
	{ Id = "Aura", Label = "Auras" },
	{ Id = "Siege", Label = "Siege" },
	{ Id = "Vehicles", Label = "Vehicles" },
	{ Id = "Cash", Label = "Buy Cash" },
}

local ROBUX_GREEN = Color3.fromRGB(32, 110, 80)
local TAB_HEIGHT = 44
local TABS_PER_ROW = 4 -- on narrow screens, where all seven won't fit across
-- Room for the level and what the next one changes
local WEAPON_TEXT_HEIGHT = 112

-- What a weapon level can change, in the order the cards list it
local STATS = {
	{ Field = "Damage", Label = "damage", Unit = "" },
	{ Field = "SlamDamage", Label = "slam", Unit = "" },
	{ Field = "Radius", Label = "blast", Unit = "" },
	{ Field = "SlamLength", Label = "crack", Unit = "" },
	{ Field = "Count", Label = "barrels", Unit = "" },
	{ Field = "Length", Label = "fire", Unit = "" },
	{ Field = "Range", Label = "range", Unit = "" },
	{ Field = "Cooldown", Label = "cooldown", Unit = "s" },
	{ Field = "SlamCooldown", Label = "slam wait", Unit = "s" },
	{ Field = "StrainSeconds", Label = "strain", Unit = "s" },
	{ Field = "Recharge", Label = "refill", Unit = "s" },
}

type Item = {
	Id: string,
	Name: string,
	Description: string,
	PriceDollars: number,
	Color: Color3?,
}

local Store = {}

local panel: Panel.Panel
local list: ScrollingFrame
local holder: Frame -- the list's frame, below the tabs
local activeTab = "Weapon"
local tabButtons: { [string]: TextButton } = {}
local buying = false
-- The Siege tab's descriptions, kept so the countdown can tick without rebuilding the cards
local siegeLabels: { [string]: TextLabel } = {}
local siegeShown = ""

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
	local source: { [string]: any } = if category == "Skin" then ShopData.Skins else ShopData.Auras
	for _, info in source do
		table.insert(items, {
			Id = info.Id,
			Name = info.Name,
			Description = info.Description,
			PriceDollars = info.PriceDollars,
			Color = info.Color,
		})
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
	if category == "Skin" then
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

	return {
		{
			Text = "$" .. Theme.formatNumber(item.PriceDollars),
			Color = if State.Dollars >= item.PriceDollars then Theme.Green else Theme.Grey,
			OnClick = function()
				buy(category, item.Id)
			end,
		},
	}
end

local function priceButton(label: string?, price: number, onClick: () -> ()): Theme.ButtonSpec
	local text = "$" .. Theme.formatNumber(price)
	return {
		Text = if label then label .. "\n" .. text else text,
		Color = if State.Dollars >= price then Theme.Green else Theme.Grey,
		OnClick = onClick,
	}
end

local function formatStat(value: number): string
	return if value % 1 == 0 then Theme.formatNumber(value) else tostring(value)
end

-- "damage 70 to 100, crack 30 to 36"
local function levelChanges(now: Types.WeaponLevel, after: Types.WeaponLevel): string
	local changes: { string } = {}
	for _, stat in STATS do
		local from: number? = (now :: any)[stat.Field]
		local to: number? = (after :: any)[stat.Field]
		if from and to and from ~= to then
			local text = string.format("%s %s to %s%s", stat.Label, formatStat(from), formatStat(to), stat.Unit)
			table.insert(changes, text)
		end
	end
	return table.concat(changes, ", ")
end

local function weaponCard(weaponId: string): Frame
	local weapon = WeaponData.Weapons[weaponId]
	local data = State.Data
	local owned = weaponId == WeaponData.StarterId or (data ~= nil and data.OwnedWeapons[weaponId] == true)
	local level = WeaponData.GetLevel(data and data.WeaponLevels, weaponId)

	local description: string
	local button: Theme.ButtonSpec
	if not owned then
		local first = weapon.Levels[1]
		description = string.format(
			"%s Damage %s, blast %s studs.",
			weapon.Description,
			formatStat(first.Damage),
			formatStat(first.Radius)
		)
		button = priceButton(nil, weapon.PriceDollars, function()
			buy("Weapon", weaponId)
		end)
	elseif level >= WeaponData.MaxLevel then
		description = string.format("Level %d of %d. %s", level, WeaponData.MaxLevel, weapon.Description)
		button = { Text = "Max level", Color = Theme.Grey, Disabled = true }
	else
		local changes = levelChanges(weapon.Levels[level], weapon.Levels[level + 1])
		description = string.format("Level %d of %d. Next: %s.", level, WeaponData.MaxLevel, changes)
		button = priceButton("Upgrade", WeaponData.GetUpgradePrice(weaponId, level + 1), function()
			buy("WeaponUpgrade", WeaponData.UpgradeItemId(weaponId, level + 1))
		end)
	end

	return Theme.card(list, {
		Key = weaponId,
		Title = weapon.Name,
		Description = description,
		TextHeight = WEAPON_TEXT_HEIGHT,
		Compact = panel.IsCompact(),
		Buttons = { button },
	})
end

local function populateWeapons()
	for index, weaponId in WeaponData.Order do
		weaponCard(weaponId).LayoutOrder = index
	end
end

local function setResting(resting: boolean)
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.SetCrewResting)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireServer(resting)
	end
end

-- The one button that stops and starts the whole crew
local function restCard(): Frame
	local data = State.Data
	local hired = 0
	for _, workerId in WorkerData.Order do
		if WorkerData.GetLevel(data and data.Crew, workerId) > 0 then
			hired += 1
		end
	end
	local resting = data ~= nil and data.CrewResting
	local description = "Hire helpers to chip away at the village and earn you dollars."
	if hired > 0 then
		description = if resting
			then "Your crew is resting and following you about."
			else "Your crew is at work, earning you dollars."
	end
	return Theme.card(list, {
		Key = "rest",
		Title = string.format("Your Crew: %d of %d hired", hired, #WorkerData.Order),
		Description = description,
		Compact = panel.IsCompact(),
		Buttons = {
			{
				Text = if resting then "Back to work" else "Rest",
				Color = if hired > 0 then Theme.Blue else Theme.Grey,
				Disabled = hired == 0,
				OnClick = function()
					setResting(not resting)
				end,
			},
		},
	})
end

local function workerCard(workerId: string): Frame
	local worker = WorkerData.Workers[workerId]
	local data = State.Data
	local level = WorkerData.GetLevel(data and data.Crew, workerId)

	local damage: string
	if level == 0 then
		damage = string.format("Damage %s when hired.", formatStat(WorkerData.GetDamage(workerId, 1)))
	else
		damage = string.format(
			"Level %d of %d. Damage %s",
			level,
			WorkerData.MaxLevel,
			formatStat(WorkerData.GetDamage(workerId, level))
		)
		damage ..= if level < WorkerData.MaxLevel
			then string.format(
				" now, %s next, and %d%% more pay.",
				formatStat(WorkerData.GetDamage(workerId, level + 1)),
				math.floor((WorkerData.PayGrowth - 1) * 100 + 0.5)
			)
			else "."
	end

	local button: Theme.ButtonSpec
	if level >= WorkerData.MaxLevel then
		button = { Text = "Max level", Color = Theme.Grey, Disabled = true }
	else
		local label = if level == 0 then "Hire" else "Upgrade"
		button = priceButton(label, WorkerData.GetPrice(workerId, level + 1), function()
			buy("Worker", WorkerData.ItemId(workerId, level + 1))
		end)
	end

	return Theme.card(list, {
		Key = workerId,
		Title = worker.Name,
		Description = damage .. " " .. worker.Description,
		Compact = panel.IsCompact(),
		Buttons = { button },
	})
end

local function populateCrew()
	restCard().LayoutOrder = 0
	for index, workerId in WorkerData.Order do
		workerCard(workerId).LayoutOrder = index
	end
end

local function sortedEngines(): { Types.SiegeEngineInfo }
	local engines: { Types.SiegeEngineInfo } = {}
	for _, engine in SiegeData.Engines do
		table.insert(engines, engine)
	end
	table.sort(engines, function(a, b)
		return a.PricePerMinute < b.PricePerMinute
	end)
	return engines
end

local function siegeDescription(engine: Types.SiegeEngineInfo): string
	local remaining = SiegeState.Remaining(engine.Id)
	local time = if remaining > 0 then "Time left " .. SiegeState.formatTime(remaining) else "No time rented"
	if SiegeState.ActiveId() == engine.Id then
		time ..= ", out now"
	end
	return time .. ". " .. engine.Description
end

-- Changes whenever a siege card needs different buttons
local function siegeSignature(): string
	local parts = { SiegeState.ActiveId() or "" }
	for _, engine in sortedEngines() do
		table.insert(parts, if SiegeState.Remaining(engine.Id) > 0 then "1" else "0")
	end
	return table.concat(parts, ",")
end

local function siegeRows(engine: Types.SiegeEngineInfo): { { Theme.ButtonSpec } }
	local remaining = SiegeState.Remaining(engine.Id)
	local rentals: { Theme.ButtonSpec } = {}
	for _, segment in SiegeData.Segments do
		local price = SiegeData.GetPrice(engine, segment)
		local fits = remaining + segment.Minutes * 60 <= SiegeData.MaxStoredSeconds
		table.insert(rentals, {
			Text = segment.Label .. "\n$" .. Theme.formatNumber(price),
			Color = if fits and State.Dollars >= price then Theme.Green else Theme.Grey,
			OnClick = function()
				SiegeState.Rent(engine.Id, segment.Id)
			end,
		})
	end

	local extras: { Theme.ButtonSpec } = {}
	if remaining > 0 then
		table.insert(extras, {
			Text = if SiegeState.ActiveId() == engine.Id then "Bring here" else "Summon",
			Color = Theme.Blue,
			OnClick = function()
				SiegeState.Summon(engine.Id, function()
					if panel.IsOpen() then
						panel.Close()
					end
				end)
			end,
		})
	end
	return if #extras > 0 then { rentals, extras } else { rentals }
end

local function populateSiege()
	for index, engine in sortedEngines() do
		local card = Theme.card(list, {
			Key = engine.Id,
			Title = engine.Name,
			Description = siegeDescription(engine),
			Compact = panel.IsCompact(),
			Rows = siegeRows(engine),
		})
		card.LayoutOrder = index
		local label = card:FindFirstChild("Description")
		if label and label:IsA("TextLabel") then
			siegeLabels[engine.Id] = label
		end
	end
	siegeShown = siegeSignature()
end

local function populateVehicles()
	local data = State.Data
	local levels = data and data.VehicleUpgrades
	local order = 0
	for _, vehicleId in VehicleData.Order do
		local vehicle = VehicleData.Vehicles[vehicleId]
		for _, upgrade in vehicle.Upgrades do
			local level = VehicleData.GetLevel(levels, vehicleId, upgrade.Id)
			local now = tostring(upgrade.Values[level + 1])
			local description = string.format("Level %d of %d. ", level, VehicleData.MaxLevel)
			local title = vehicle.Name .. ": " .. upgrade.Name
			-- Levels that are things of their own are named, and the card is headed by the one for sale
			local names = upgrade.Names
			if names then
				title = vehicle.Name .. ": " .. names[math.min(level + 2, #names)]
				now = Theme.formatNumber(upgrade.Values[level + 1])
			end
			local button: Theme.ButtonSpec
			if level >= VehicleData.MaxLevel then
				if names then
					description ..= names[level + 1] .. ", "
				end
				description ..= string.format("%s %s.", now, upgrade.Unit)
				button = { Text = "Max level", Color = Theme.Grey, Disabled = true }
			else
				local nextValue = tostring(upgrade.Values[level + 2])
				if names then
					description ..= string.format("%s to %s: ", names[level + 1], names[level + 2])
					nextValue = Theme.formatNumber(upgrade.Values[level + 2])
				end
				description ..= string.format("%s to %s %s.", now, nextValue, upgrade.Unit)
				local price = VehicleData.GetPrice(vehicleId, level + 1)
				button = {
					Text = "$" .. Theme.formatNumber(price),
					Color = if State.Dollars >= price then Theme.Green else Theme.Grey,
					OnClick = function()
						buy("VehicleUpgrade", VehicleData.ItemId(vehicleId, upgrade.Id, level + 1))
					end,
				}
			end
			local card = Theme.card(list, {
				Key = vehicleId .. upgrade.Id,
				Title = title,
				Description = description,
				Compact = panel.IsCompact(),
				Buttons = { button },
			})
			order += 1
			card.LayoutOrder = order
		end
	end
end

-- One row of tabs where they fit, two on phones held upright
local function layoutTabs()
	local perRow = if panel.IsCompact() then TABS_PER_ROW else #TABS
	for index, tab in TABS do
		local button = tabButtons[tab.Id]
		local column, row = (index - 1) % perRow, (index - 1) // perRow
		button.Position = UDim2.new(column / perRow, 2, 0, row * (TAB_HEIGHT + 4))
		button.Size = UDim2.new(1 / perRow, -4, 0, TAB_HEIGHT)
	end
	local height = math.ceil(#TABS / perRow) * (TAB_HEIGHT + 4) + 4
	holder.Position = UDim2.fromOffset(0, height)
	holder.Size = UDim2.new(1, 0, 1, -height)
end

local function populate()
	layoutTabs()
	local scroll = list.CanvasPosition
	local restoreSelection = Panel.clear(list)
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == activeTab then Theme.Brass else Theme.OakDark
	end

	table.clear(siegeLabels)
	if activeTab == "Weapon" then
		populateWeapons()
	elseif activeTab == "Crew" then
		populateCrew()
	elseif activeTab == "Siege" then
		populateSiege()
	elseif activeTab == "Vehicles" then
		populateVehicles()
	elseif activeTab == "Cash" then
		for index, pack in ShopData.CurrencyPacks do
			local card = Theme.card(list, {
				Title = pack.Name,
				Description = "Dollars added straight to your purse.",
				Compact = panel.IsCompact(),
				Buttons = {
					{
						Text = "R$ " .. tostring(pack.Robux),
						Color = ROBUX_GREEN,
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

function Store.Open(tabId: string)
	activeTab = tabId
	list.CanvasPosition = Vector2.zero
	if panel.IsOpen() then
		populate()
	else
		panel.Open()
	end
end

local function tickSiege()
	if not panel.IsOpen() or activeTab ~= "Siege" then
		return
	end
	if siegeSignature() ~= siegeShown then
		populate()
		return
	end
	for id, label in siegeLabels do
		label.Text = siegeDescription(SiegeData.Engines[id])
	end
end

function Store.Init()
	panel = Panel.new("Village Armoury")
	panel.OnRefresh = populate

	for _, tab in TABS do
		local button = Theme.button(panel.Body, {
			Text = tab.Label,
			Color = Theme.OakDark,
			OnClick = function()
				activeTab = tab.Id
				list.CanvasPosition = Vector2.zero
				populate()
			end,
		})
		tabButtons[tab.Id] = button
	end

	holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Parent = panel.Body
	list = Panel.list(holder)

	State.onData(refreshIfOpen)
	State.onDollars(refreshIfOpen)
	SiegeState.onStatus(tickSiege)
	task.spawn(function()
		while true do
			task.wait(0.5)
			tickSiege()
		end
	end)
end

return Store
