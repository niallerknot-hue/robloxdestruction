--!strict
-- Gives the player their weapon back after a cart, boat or balloon has taken it from their hands. Nothing is
-- equipped if they are holding something, or had put the weapon away themselves beforehand.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RailData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailData"))
local SiegeState = require(script.Parent.SiegeState)
local VehicleState = require(script.Parent.VehicleState)

local RESTORE_DELAY = 0.3 -- after getting up, so the seat has let go

local WeaponMemory = {}

local player = Players.LocalPlayer
local last: string? = nil -- the weapon in hand, or put down for the cart
local pending: string? = nil -- the weapon to give back

-- Call when the player is about to lose the weapon: taking a vehicle's controls or placing a cart
function WeaponMemory.Stow()
	pending = last or pending
end

function WeaponMemory.Restore()
	task.delay(RESTORE_DELAY, function()
		local name = pending
		-- Still busy with a vehicle: a later call gives it back
		if not name or VehicleState.Current or SiegeState.Seated then
			return
		end
		pending = nil
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not character or not humanoid or humanoid.Health <= 0 or not backpack then
			return
		end
		local tool = backpack:FindFirstChild(name)
		if not character:FindFirstChildOfClass("Tool") and tool and tool:IsA("Tool") then
			humanoid:EquipTool(tool)
		end
	end)
end

local function isWeapon(tool: Instance): boolean
	return tool:GetAttribute("IsDestructionWeapon") == true
end

local function watch(character: Model)
	last, pending = nil, nil
	character.ChildAdded:Connect(function(item)
		if item:IsA("Tool") and item.Name ~= RailData.ToolName then
			-- The player's own choice replaces anything waiting to be given back
			pending = nil
			last = if isWeapon(item) then item.Name else nil
		end
	end)
	character.ChildRemoved:Connect(function(item)
		if not item:IsA("Tool") or item.Name ~= last then
			return
		end
		-- Put away by hand, unless something else took its place or the player is in a seat
		task.defer(function()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local empty = not character:FindFirstChildOfClass("Tool")
			if empty and humanoid and not humanoid.SeatPart and last == item.Name then
				last = nil
			end
		end)
	end)
	local tool = character:FindFirstChildOfClass("Tool")
	if tool and isWeapon(tool) then
		last = tool.Name
	end
end

function WeaponMemory.Init()
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
	VehicleState.onChanged(function()
		if VehicleState.Current then
			WeaponMemory.Stow()
		else
			WeaponMemory.Restore()
		end
	end)
end

return WeaponMemory
