--!strict
-- The walled town as data: the wall line, gates, lanes and every building. tools/town_check.py reads the same tables.
-- A house is placed by the middle of its ground-floor front, so rows line up with their lane.

local TownPlan = {}

-- Centre lines of the town wall
TownPlan.Bounds = { MinX = -75, MaxX = 112, MinZ = -34, MaxZ = 108 }
TownPlan.Square = { MinX = -25, MaxX = 25, MinZ = -29, MaxZ = 24 }

export type Gate = {
	Id: string,
	Name: string,
	X: number,
	Z: number,
	AlongX: boolean, -- true when the wall it pierces runs along X
	Width: number,
	Clear: number, -- height under the arch
	Height: number, -- of the flanking towers
}

TownPlan.Gates = {
	{ Id = "east", Name = "East Gate", X = 112, Z = 0, AlongX = false, Width = 16, Clear = 20, Height = 26 },
	{ Id = "south", Name = "South Gate", X = 20, Z = 108, AlongX = true, Width = 10, Clear = 12, Height = 20 },
	{ Id = "west", Name = "River Gate", X = -75, Z = 22, AlongX = false, Width = 10, Clear = 12, Height = 20 },
	{ Id = "north", Name = "North Gate", X = 17, Z = -34, AlongX = true, Width = 10, Clear = 12, Height = 20 },
} :: { Gate }

TownPlan.GateTower = 6 -- length of a gate tower along the wall
TownPlan.GateDepth = 8
TownPlan.CornerTower = 9

-- Corner towers. The north-west one stays low: it stands close to the balloon field.
TownPlan.Towers = {
	{ Id = "nw", X = -75, Z = -34, Height = 12 },
	{ Id = "ne", X = 112, Z = -34, Height = 19 },
	{ Id = "se", X = 112, Z = 108, Height = 19 },
	{ Id = "sw", X = -75, Z = 108, Height = 19 },
}

-- Wall stretches between towers and gate towers: { x1, z1, x2, z2 }
TownPlan.Walls = {
	{ -70.5, -34, -32, -34 },
	{ -32, -34, 6, -34 },
	{ 28, -34, 68, -34 },
	{ 68, -34, 107.5, -34 },
	{ 112, -29.5, 112, -14 },
	{ 112, 14, 112, 59 },
	{ 112, 59, 112, 103.5 },
	{ 107.5, 108, 69, 108 },
	{ 69, 108, 31, 108 },
	{ 9, 108, -31, 108 },
	{ -31, 108, -70.5, 108 },
	{ -75, 103.5, -75, 68 },
	{ -75, 68, -75, 33 },
	{ -75, 11, -75, -29.5 },
}

-- Ways through the town. Width is the least clear width the check accepts.
export type Lane = { Name: string, Width: number, Points: { { number } } }

TownPlan.Lanes = {
	{ Name = "High Street", Width = 14, Points = { { 25, 0 }, { 118, 0 } } },
	{ Name = "River Lane", Width = 8, Points = { { -27, 12 }, { -70, 22 }, { -80, 22 } } },
	{
		Name = "Smithy Row",
		Width = 8,
		Points = {
			{ -71, 49.9 },
			{ -48, 47 },
			{ -20, 51 },
			{ 12, 48.5 },
			{ 27, 50 },
			{ 50, 53.5 },
			{ 80, 49.5 },
			{ 108, 52.3 },
		},
	},
	{
		Name = "Sheep Street",
		Width = 8,
		Points = {
			{ -70, 80.8 },
			{ -45, 78 },
			{ -15, 82 },
			{ 12, 79 },
			{ 27, 79.5 },
			{ 48, 82 },
			{ 74, 78.5 },
			{ 108, 81.3 },
		},
	},
	{ Name = "South Street", Width = 8, Points = { { 19, 25 }, { 22, 51 }, { 17.5, 79 }, { 20, 100 }, { 20, 112 } } },
} :: { Lane }

export type House = {
	X: number,
	Z: number, -- middle of the ground-floor front
	Yaw: number, -- degrees, 0 faces +Z
	Width: number,
	Depth: number,
	Storeys: number,
	Gable: boolean, -- gable to the street, otherwise eaves to the street
	Shop: string?,
	Sign: boolean?, -- a sign hanging under the jetty
}

local function house(x: number, z: number, yaw: number, w: number, d: number, storeys: number, roof: string): House
	return { X = x, Z = z, Yaw = yaw, Width = w, Depth = d, Storeys = storeys, Gable = roof == "gable" }
end

local function shop(kind: string, plan: House): House
	plan.Shop = kind
	return plan
end

TownPlan.Houses = {
	-- High Street, north side
	shop("blacksmith", house(34.8, -8.4, 1, 14.5, 18, 2, "eaves")),
	house(50.1, -9.7, 3.5, 14, 17, 3, "gable"),
	house(64.9, -8.6, -3, 14, 18, 2, "eaves"),
	house(84.4, -10, 2.5, 13.5, 17, 2, "gable"),
	house(98.9, -9, -4, 13.5, 18, 3, "gable"),
	-- High Street, south side
	shop("general", house(34.8, 8.4, 180, 15, 17.5, 2, "gable")),
	house(49.8, 9.1, 183, 13.5, 17, 2, "eaves"),
	house(69.1, 8.4, 176.5, 14, 17.5, 3, "gable"),
	house(84, 9, 182, 13.5, 17, 2, "gable"),
	house(99.1, 8.5, 177.5, 13.5, 17.5, 2, "eaves"),
	-- Smithy Row, north side, east of South Street
	house(34.8, 46.6, -5.4, 13, 18, 2, "gable"),
	house(50.8, 48.8, 4.3, 13, 17, 2, "eaves"),
	house(66.7, 46.7, 7, 14.5, 18.5, 3, "gable"),
	house(82.6, 45.2, -5.5, 15, 17, 2, "gable"),
	house(98.7, 46.8, -2.8, 15, 18, 2, "eaves"),
	-- The square's south side
	shop("tavern", house(-16.5, 25.8, 180, 15, 18, 3, "eaves")),
	shop("bakery", house(4.3, 25.8, 180, 15, 17, 2, "gable")),
	-- River Lane, south side
	house(-34.4, 19, 192.5, 13, 17, 2, "gable"),
	house(-47.9, 22, 192.5, 13, 16.5, 3, "gable"),
	house(-61.4, 25, 192.5, 13, 16, 2, "eaves"),
	-- Smithy Row, south side
	house(-64.6, 54.1, 187.5, 15, 18, 2, "eaves"),
	house(-48.5, 52.1, 183.6, 14.5, 17, 3, "gable"),
	house(-27.8, 54.9, 174.5, 15.5, 18, 2, "gable"),
	house(-11.5, 55.3, 182.5, 15, 17.5, 2, "eaves"),
	house(5, 54, 185.7, 15.5, 18, 3, "gable"),
	house(34.8, 56.2, 171.7, 15.5, 17, 2, "eaves"),
	house(51, 58.4, 187.5, 15, 16.5, 2, "gable"),
	house(67.2, 56.2, 184, 14, 17, 3, "gable"),
	house(83.75, 54.9, 176.1, 14, 16.5, 2, "eaves"),
	house(99.6, 56.5, 173.7, 15, 17, 2, "gable"),
	-- Sheep Street, south side
	house(-63.9, 85, 181.5, 15, 17.5, 2, "gable"),
	house(-48.3, 83.2, 187.2, 14.5, 17.5, 2, "eaves"),
	house(-15.5, 86.7, 172.5, 15, 18, 3, "gable"),
	house(0.2, 85.1, 186.5, 14, 17.5, 2, "gable"),
	house(34.8, 85.2, 172.5, 15.5, 18, 2, "gable"),
	house(51.2, 86.4, 186.8, 15, 17, 3, "eaves"),
	house(67.2, 84.2, 184.4, 13.5, 18.5, 2, "gable"),
	house(83.4, 84.1, 177.9, 14, 17.5, 2, "eaves"),
	house(99.6, 85.4, 174.1, 15, 18, 2, "gable"),
} :: { House }

for _, index in { 3, 9, 18, 24, 29, 37 } do
	TownPlan.Houses[index].Sign = true
end

-- The church: tower at the east end, on the square
TownPlan.Church = { X = -48, Z = -16, Length = 42, Width = 22 }

return TownPlan
