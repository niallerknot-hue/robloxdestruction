--!strict
-- Where the railway's buildings, paths and the balloon field lie on the ground. The terrain, the village woods, the
-- countryside and the builders all read this, so what gives way and what is built always agree.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RailTrack = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailTrack"))

local RailLayout = {}

-- Platforms start this far from the centre line, just clear of the cart, and are this deep and long
RailLayout.PlatformInner = 3.4
RailLayout.PlatformWidth = 10
RailLayout.PlatformHalf = 16

-- Grand Central's hall
RailLayout.Hall = { MinX = -145, MaxX = -65, MinZ = -150, MaxZ = -95 }

-- The balloon field: the pad, and the radius that stays clear of anything tall
RailLayout.Balloon = { X = -60, Z = -55, Radius = 14, Fence = 16.5, Clear = 28 }

-- Paths painted into the terrain: { x, z } points
RailLayout.Paths = {
	-- Grand Central to the town's north gate
	{ { -105, -95 }, { -92, -70 }, { -82, -42 }, { -58, -42 }, { -30, -44 }, { 17, -42 }, { 17, -30 } },
	-- The balloon pad to the station and the town
	{ { -92, -70 }, { -76, -60 }, { -66, -56 } },
	{ { -60, -42 }, { -58, -42 } },
	-- River Dock platform to the dock street
	{ { -186, 92 }, { -173, 74 }, { -170, 48 } },
	-- South Green platform to the town's south gate
	{ { 7, 189 }, { 20, 178 }, { 20, 108 } },
	-- Mirror Lake stairs to the lake path
	{ { 372, 129 }, { 364, 148 }, { 366, 162 } },
	-- Kingsgate Market and Castle Greywall platforms to the market square
	{ { 398, -141 }, { 386, -126 }, { 384, -60 }, { 390, -28 } },
	{ { 468, -138 }, { 444, -139 }, { 398, -141 } },
	-- Watchtower Hills platform down to the castle road
	{ { 268, -127 }, { 262, -112 }, { 262, -34 } },
	-- Siege Yard stairs to the castle road
	{ { 150, -52 }, { 152, -30 }, { 158, -6 } },
}
RailLayout.PathHalfWidth = 3

local SPACING = 6
local samples: { Vector3 } = {}
for i = 0, math.floor(RailTrack.Length / SPACING) do
	table.insert(samples, RailTrack.PositionAt(i * SPACING))
end

local function segmentDistance(x: number, z: number, a: { number }, b: { number }): number
	local vx, vz = b[1] - a[1], b[2] - a[2]
	local t = math.clamp(((x - a[1]) * vx + (z - a[2]) * vz) / (vx * vx + vz * vz), 0, 1)
	local dx, dz = x - a[1] - t * vx, z - a[2] - t * vz
	return math.sqrt(dx * dx + dz * dz)
end

function RailLayout.PathDistance(x: number, z: number): number
	local best = math.huge
	for _, path in RailLayout.Paths do
		for i = 1, #path - 1 do
			best = math.min(best, segmentDistance(x, z, path[i], path[i + 1]))
		end
	end
	return best
end

-- Horizontal distance to the track, and the rail head's height there
function RailLayout.TrackDistance(x: number, z: number): (number, number)
	local best, height = math.huge, 0
	for _, sample in samples do
		local dx, dz = x - sample.X, z - sample.Z
		local distance = dx * dx + dz * dz
		if distance < best then
			best, height = distance, sample.Y
		end
	end
	return math.sqrt(best), height
end

-- True if something of the given radius standing here would foul the railway, a station, a path or the balloon
function RailLayout.Blocks(x: number, z: number, radius: number): boolean
	local hall = RailLayout.Hall
	if x > hall.MinX - radius and x < hall.MaxX + radius and z > hall.MinZ - radius and z < hall.MaxZ + radius then
		return true
	end
	local balloon = RailLayout.Balloon
	if math.sqrt((x - balloon.X) ^ 2 + (z - balloon.Z) ^ 2) < balloon.Clear + radius then
		return true
	end
	if RailLayout.TrackDistance(x, z) < radius + 7 then
		return true
	end
	if RailLayout.PathDistance(x, z) < radius + RailLayout.PathHalfWidth then
		return true
	end
	for _, station in RailTrack.Stations do
		local frame = RailTrack.At(station.Distance)
		local offset = frame:PointToObjectSpace(Vector3.new(x, frame.Position.Y, z))
		local out = offset.X * station.Side
		-- Platform, and the stairs beside or behind it
		local reach = if station.Id == "siege" then 36 elseif station.Id == "hills" then 30 else 20
		if station.Id == "lake" then
			if out > -radius and out < 18 + radius and offset.Z > -20 - radius and offset.Z < 54 + radius then
				return true
			end
		elseif out > -radius and out < reach + radius and math.abs(offset.Z) < RailLayout.PlatformHalf + 3 + radius then
			return true
		end
	end
	return false
end

return RailLayout
