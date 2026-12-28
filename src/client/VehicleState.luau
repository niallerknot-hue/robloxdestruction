--!strict
-- Which cart, boat or balloon the player is driving, if any. Weapons stay still and only its HUD shows.
-- Siege engines keep their own state in SiegeState; a player can only sit on one of them at a time.
export type Kind = "Cart" | "Balloon" | "Boat"

local VehicleState = {
	Current = nil :: Kind?,
}

local listeners: { () -> () } = {}

function VehicleState.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

local function changed()
	for _, listener in listeners do
		task.spawn(listener)
	end
end

function VehicleState.Enter(kind: Kind)
	if VehicleState.Current ~= kind then
		VehicleState.Current = kind
		changed()
	end
end

-- Leaving a vehicle that isn't the current one changes nothing
function VehicleState.Leave(kind: Kind)
	if VehicleState.Current == kind then
		VehicleState.Current = nil
		changed()
	end
end

return VehicleState
