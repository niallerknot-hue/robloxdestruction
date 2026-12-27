--!strict
-- The railway's route: one closed loop, measured in studs from the Central Station. Forward is the way the distance
-- grows. The world builds its rails along this, the server drives carts along it and the client previews on it.
local RailTrack = {}

export type Station = { Id: string, Name: string, Distance: number, Side: number }

-- Control points { x, y, z } of the rail head's centre line. The curve passes through every one.
local POINTS: { Vector3 } = {
	Vector3.new(-65, 1.5, -137),
	Vector3.new(-105, 1.5, -137),
	Vector3.new(-134, 1.5, -137),
	Vector3.new(-160.5, 1.5, -125.2),
	Vector3.new(-177.8, 1.5, -97.8),
	Vector3.new(-183, 1.5, -60),
	Vector3.new(-183, 1.5, -20),
	Vector3.new(-190, 1.5, 22),
	Vector3.new(-203, 1.5, 60),
	Vector3.new(-203, 1.5, 92),
	Vector3.new(-203, 1.5, 125),
	Vector3.new(-198.2, 1.5, 164.3),
	Vector3.new(-178.4, 1.5, 191.4),
	Vector3.new(-129.4, 1.5, 207.6),
	Vector3.new(-50, 1.5, 207),
	Vector3.new(-10, 1.5, 206),
	Vector3.new(25, 1.5, 206),
	Vector3.new(60, 1.5, 206),
	Vector3.new(110, 5, 201),
	Vector3.new(165, 12, 184),
	Vector3.new(232, 18, 160),
	Vector3.new(300, 18, 145),
	Vector3.new(358, 18, 126),
	Vector3.new(392, 18, 119),
	Vector3.new(422, 18, 118),
	Vector3.new(452, 18, 118),
	Vector3.new(492, 19, 117),
	Vector3.new(540, 26, 107),
	Vector3.new(598, 33, 82),
	Vector3.new(660, 36.8, 50),
	Vector3.new(729, 36.8, 38),
	Vector3.new(770, 36.8, 15),
	Vector3.new(783, 36.8, -30),
	Vector3.new(784, 36.8, -89.5),
	Vector3.new(785.6, 36.8, -130.2),
	Vector3.new(774.5, 36.8, -178.7),
	Vector3.new(740, 36.8, -200.4),
	Vector3.new(660.3, 36.8, -198.9),
	Vector3.new(600, 36.8, -196),
	Vector3.new(555, 36.8, -188),
	Vector3.new(515, 36.8, -169),
	Vector3.new(485, 36.8, -158),
	Vector3.new(455, 36.8, -156),
	Vector3.new(425, 36.8, -159),
	Vector3.new(395, 36.8, -162),
	Vector3.new(362, 36.8, -161),
	Vector3.new(334, 31.9, -157),
	Vector3.new(308, 27, -155),
	Vector3.new(288, 27, -155),
	Vector3.new(268, 27, -154),
	Vector3.new(248, 27, -152),
	Vector3.new(227.9, 27, -145.3),
	Vector3.new(206, 20.8, -126.9),
	Vector3.new(183.5, 14, -106.1),
	Vector3.new(172, 14, -97),
	Vector3.new(154, 14, -88),
	Vector3.new(135, 14, -87),
	Vector3.new(116, 14, -94),
	Vector3.new(100.1, 10.5, -110.3),
	Vector3.new(86.2, 5, -133.6),
	Vector3.new(63.6, 2.6, -152.7),
	Vector3.new(19.8, 3, -160.1),
	Vector3.new(-30, 2, -146),
}

-- Where each station stands: the point on the loop nearest to these. Side is the platform's side, facing forward:
-- 1 is right, -1 is left.
local STATIONS = {
	{ Id = "central", Name = "Grand Central", X = -105, Z = -137, Side = -1 },
	{ Id = "dock", Name = "River Dock", X = -203, Z = 92, Side = -1 },
	{ Id = "south", Name = "South Green", X = 8, Z = 206, Side = -1 },
	{ Id = "lake", Name = "Mirror Lake", X = 422, Z = 118, Side = 1 },
	{ Id = "market", Name = "Kingsgate Market", X = 410, Z = -161, Side = -1 },
	{ Id = "castle", Name = "Castle Greywall", X = 468, Z = -156, Side = -1 },
	{ Id = "hills", Name = "Watchtower Hills", X = 268, Z = -154, Side = -1 },
	{ Id = "siege", Name = "Siege Yard", X = 148, Z = -87, Side = -1 },
}

local STEP = 2 -- studs between stored samples
local FINE = 40 -- curve steps between two control points

local samples: { Vector3 } = {} -- evenly spaced; samples[1] is distance 0
local length = 0
local spacing = STEP

local function curve(index: number, t: number): Vector3
	local count = #POINTS
	local a = POINTS[(index - 2) % count + 1]
	local b = POINTS[(index - 1) % count + 1]
	local c = POINTS[index % count + 1]
	local d = POINTS[(index + 1) % count + 1]
	return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ^ 2 + (3 * b - a - 3 * c + d) * t ^ 3)
end

do
	local fine: { Vector3 } = {}
	for index = 1, #POINTS do
		for step = 0, FINE - 1 do
			table.insert(fine, curve(index, step / FINE))
		end
	end
	table.insert(fine, fine[1])
	local along = table.create(#fine, 0)
	for index = 2, #fine do
		along[index] = along[index - 1] + (fine[index] - fine[index - 1]).Magnitude
	end
	length = along[#fine]
	local count = math.floor(length / STEP)
	spacing = length / count
	local cursor = 1
	for index = 0, count - 1 do
		local target = index * spacing
		while along[cursor + 1] < target do
			cursor += 1
		end
		local t = (target - along[cursor]) / (along[cursor + 1] - along[cursor])
		table.insert(samples, fine[cursor]:Lerp(fine[cursor + 1], t))
	end
end

RailTrack.Length = length

-- Any distance, brought into 0 to Length
function RailTrack.Wrap(distance: number): number
	return distance % length
end

function RailTrack.PositionAt(distance: number): Vector3
	local place = RailTrack.Wrap(distance) / spacing
	local index = math.floor(place)
	local a = samples[index % #samples + 1]
	local b = samples[(index + 1) % #samples + 1]
	return a:Lerp(b, place - index)
end

-- The rail head at a distance, looking forward along the track. Averages over the length of a cart, so it turns smoothly.
function RailTrack.At(distance: number): CFrame
	local ahead, behind = RailTrack.PositionAt(distance + 3), RailTrack.PositionAt(distance - 3)
	return CFrame.lookAlong(RailTrack.PositionAt(distance), ahead - behind)
end

-- Distance along the track of the point nearest to a position, and how far away that point is
function RailTrack.Nearest(position: Vector3): (number, number)
	local best, bestIndex = math.huge, 1
	for index, sample in samples do
		local gap = (sample - position).Magnitude
		if gap < best then
			best, bestIndex = gap, index
		end
	end
	local centre = (bestIndex - 1) * spacing
	local bestDistance = centre
	for offset = -spacing, spacing, spacing / 8 do
		local gap = (RailTrack.PositionAt(centre + offset) - position).Magnitude
		if gap < best then
			best, bestDistance = gap, centre + offset
		end
	end
	return RailTrack.Wrap(bestDistance), best
end

-- Shortest signed way round the loop from one distance to another
function RailTrack.Between(from: number, to: number): number
	return (to - from + length / 2) % length - length / 2
end

local stations: { Station } = {}
for _, station in STATIONS do
	local best, bestDistance = math.huge, 0
	for index, sample in samples do
		local gap = (Vector2.new(sample.X, sample.Z) - Vector2.new(station.X, station.Z)).Magnitude
		if gap < best then
			best, bestDistance = gap, (index - 1) * spacing
		end
	end
	table.insert(stations, { Id = station.Id, Name = station.Name, Distance = bestDistance, Side = station.Side })
end
table.sort(stations, function(a: Station, b: Station)
	return a.Distance < b.Distance
end)
RailTrack.Stations = stations

return RailTrack
