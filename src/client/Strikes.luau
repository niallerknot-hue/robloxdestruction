--!strict
-- When a weapon lands and what that sounds like. The swing animation, the strike sound, the camera shake and the
-- dust all take their timing from ContactTime, so they cannot drift apart.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))
local SoundController = require(script.Parent.SoundController)

local MAX_SWING_SECONDS = 0.45
local COLLAPSE_PARTS = 15 -- parts broken at once that count as a collapse
local COLLAPSE_SECONDS = 1.5
local COLLAPSE_PLACE = 40 -- collapses closer than this are the same place
local RECORD_SECONDS = 3
local SAME_POSITION = 0.5

local Strikes = {}

Strikes.TracerSeconds = 0.12 -- a launcher's shot reaching its target
Strikes.RamContact = 0.3 -- the ram's log reaching the end of its swing

-- Shares of the swing: draw back, then strike. The rest is the return.
Strikes.WindUp = 0.25
Strikes.Strike = 0.25

function Strikes.SwingLength(cooldown: number): number
	return math.min(cooldown, MAX_SWING_SECONDS)
end

-- Seconds from the start of an attack until it lands
function Strikes.ContactTime(cooldown: number, ranged: boolean): number
	if ranged then
		return Strikes.TracerSeconds
	end
	return Strikes.SwingLength(cooldown) * (Strikes.WindUp + Strikes.Strike)
end

-- Sound names by weapon id. Loops run while attacking; the rest play once per attack.
local swingSounds: { [string]: string } = {
	sledgehammer = "SwingSledge",
	spiked_sledge = "SwingSpiked",
	iron_demolisher = "SwingDemolisher",
	heavy_sledge_axe = "SwingAxe",
	dynamite_launcher = "FireDynamite",
	plasma_annihilator = "FirePlasma",
}
Strikes.SwingSounds = swingSounds

local loopSounds: { [string]: string } = {
	industrial_jackhammer = "JackhammerLoop",
	dual_chainsaws = "ChainsawLoop",
}
Strikes.LoopSounds = loopSounds

export type Family = "Wood" | "Stone" | "Glass" | "Metal"

function Strikes.FamilyOf(material: Enum.Material): Family
	if material == Enum.Material.Wood or material == Enum.Material.WoodPlanks or material == Enum.Material.Grass then
		return "Wood"
	elseif material == Enum.Material.Glass then
		return "Glass"
	elseif
		material == Enum.Material.Metal
		or material == Enum.Material.DiamondPlate
		or material == Enum.Material.CorrodedMetal
	then
		return "Metal"
	end
	return "Stone"
end

-- The weapon landing. A nil material is solid ground: a dull thud. The axe chops timber with its own sound.
function Strikes.PlayStrike(material: Enum.Material?, position: Vector3, userId: number?, weaponId: string)
	local name = if material then "Strike" .. Strikes.FamilyOf(material) else "StrikeSoft"
	if name == "StrikeWood" and weaponId == "heavy_sledge_axe" then
		name = "StrikeAxe"
	end
	SoundController.Play(name, position, {
		Source = tostring(userId),
		Own = userId == Players.LocalPlayer.UserId,
		Strike = true,
	})
end

local collapses: { { Position: Vector3, At: number } } = {}

local function playCollapse(position: Vector3, timber: boolean)
	local now = os.clock()
	for index = #collapses, 1, -1 do
		if now - collapses[index].At >= COLLAPSE_SECONDS then
			table.remove(collapses, index)
		elseif (collapses[index].Position - position).Magnitude < COLLAPSE_PLACE then
			return
		end
	end
	table.insert(collapses, { Position = position, At = now })
	SoundController.Play(if timber then "CollapseTimber" else "Collapse", position)
end

-- Splinter, crumble, shatter or clang over the strike, one per material family, and a rumble when a lot goes
function Strikes.PlayBreaks(events: { Types.DestructionFxEvent }, hitPosition: Vector3, userId: number?)
	local counts: { [string]: number } = {}
	local places: { [string]: Vector3 } = {}
	local total = 0
	for _, event in events do
		if event.Count > 0 then
			local family = Strikes.FamilyOf(event.Material)
			counts[family] = (counts[family] or 0) + event.Count
			places[family] = places[family] or event.Position
			total += event.Count
		end
	end
	for family, broken in counts do
		local size = math.sqrt(broken)
		SoundController.Play("Break" .. family, places[family], {
			Source = tostring(userId),
			Volume = math.clamp(0.7 + 0.2 * size, 0.7, 1.8),
			Pitch = math.clamp(1.1 - 0.04 * size, 0.85, 1.1), -- fuller when there is more of it
		})
	end
	if total >= COLLAPSE_PARTS then
		playCollapse(hitPosition, (counts.Wood or 0) > total / 2)
	end
end

export type Touched = { Position: Vector3, Color: Color3, Material: Enum.Material }

-- The nearest standing destructible part within the weapon's blast, as the server will look for it
function Strikes.FindTarget(position: Vector3, radius: number): Touched?
	local best: Touched? = nil
	local bestDistance = math.huge
	for _, part in workspace:GetPartBoundsInRadius(position, radius) do
		if not CollectionService:HasTag(part, Constants.Tags.Destructible) then
			continue -- broken parts lose the tag
		end
		local half = part.Size / 2
		local point = part.CFrame:PointToWorldSpace(part.CFrame:PointToObjectSpace(position):Max(-half):Min(half))
		local distance = (point - position).Magnitude
		if distance < bestDistance then
			bestDistance = distance
			best = { Position = point, Color = part.Color, Material = part.Material }
		end
	end
	return best
end

-- One of our own attacks, remembered so the server's reply doesn't strike a second time or get there early
export type Swing = {
	WeaponId: string,
	Position: Vector3, -- what was sent to the server
	ContactAt: number, -- os.clock()
	Struck: boolean, -- the strike has been (or is about to be) heard
	Puffed: boolean, -- chips were shown at contact, so a damage-only reply needs none
	Claimed: boolean,
}

local swings: { Swing } = {}

function Strikes.NoteSwing(weaponId: string, position: Vector3, contact: number, struck: boolean): Swing
	local now = os.clock()
	while swings[1] and now - swings[1].ContactAt > RECORD_SECONDS do
		table.remove(swings, 1)
	end
	local swing = {
		WeaponId = weaponId,
		Position = position,
		ContactAt = now + contact,
		Struck = struck,
		Puffed = false,
		Claimed = false,
	}
	table.insert(swings, swing)
	return swing
end

-- The swing a reply belongs to. Melee replies come back at the position sent; a shot can land short of it.
function Strikes.Claim(weaponId: string, hitPosition: Vector3, ranged: boolean): Swing?
	for _, swing in swings do
		if
			not swing.Claimed
			and swing.WeaponId == weaponId
			and (ranged or (swing.Position - hitPosition).Magnitude < SAME_POSITION)
		then
			swing.Claimed = true
			return swing
		end
	end
	return nil
end

return Strikes
