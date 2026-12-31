--!strict
-- A narrow terraced house or shop with jettied upper floors. Local +Z is the front, y = 0 is the street.
local Builder = require(script.Parent.Builder)
local TownPlan = require(script.Parent.TownPlan)
local RailKit = require(script.Parent.Parent.World.RailKit)

local TownHouse = {}

local FLOOR = 0.5 -- top of the ground floor, a single easy step
local GROUND_HEIGHT = 9
local UPPER_HEIGHT = 8
local SLAB = 0.6
local THICKNESS = 0.8
local INSET = 0.1 -- wall faces sit this far inside the footprint, so neighbours never share a face
local JETTIES = { 0, 1.2, 1.8 } -- how far each storey stands out over the lane
local BRICK = 4.6
local PARTY_BRICK = 6.5 -- side and back walls, mostly hidden in a terrace
local FLOOR_BRICK = 8
local ROOF_BRICK = 7

local STONE = Color3.fromRGB(118, 114, 108)
local BRICKWORK = Color3.fromRGB(140, 72, 58)
local WOOD = Color3.fromRGB(100, 66, 40)
local LINEN = Color3.fromRGB(225, 218, 200)
local IRON = Color3.fromRGB(42, 42, 46)
local TIMBERS = { Color3.fromRGB(68, 40, 24), Color3.fromRGB(48, 34, 28), Color3.fromRGB(92, 58, 34) }
local WALLS = {
	Color3.fromRGB(236, 229, 208),
	Color3.fromRGB(222, 186, 118),
	Color3.fromRGB(214, 166, 152),
	Color3.fromRGB(178, 192, 160),
	Color3.fromRGB(240, 236, 224),
	Color3.fromRGB(176, 192, 202),
	Color3.fromRGB(206, 148, 106),
	Color3.fromRGB(228, 208, 164),
}
local ROOFS: { { color: Color3, material: Enum.Material } } = {
	{ color = Color3.fromRGB(152, 76, 54), material = Enum.Material.Slate },
	{ color = Color3.fromRGB(150, 118, 66), material = Enum.Material.WoodPlanks },
	{ color = Color3.fromRGB(72, 80, 94), material = Enum.Material.Slate },
	{ color = Color3.fromRGB(116, 62, 48), material = Enum.Material.Slate },
	{ color = Color3.fromRGB(104, 92, 62), material = Enum.Material.WoodPlanks },
}
local DOORS = {
	Color3.fromRGB(92, 52, 30),
	Color3.fromRGB(56, 90, 62),
	Color3.fromRGB(54, 74, 108),
	Color3.fromRGB(132, 42, 36),
}

local SHOPS: { [string]: { name: string, sign: string, awning: Color3 } } = {
	blacksmith = { name = "Blacksmith Forge", sign = "BLACKSMITH", awning = Color3.fromRGB(48, 48, 54) },
	tavern = { name = "The Red Lion Tavern", sign = "THE RED LION", awning = Color3.fromRGB(172, 32, 32) },
	bakery = { name = "Village Bakery", sign = "BAKERY", awning = Color3.fromRGB(214, 172, 58) },
	general = { name = "General Store", sign = "GENERAL STORE", awning = Color3.fromRGB(52, 100, 62) },
}

local NAMES = {
	"Cooper's",
	"Fletcher's",
	"Tanner's",
	"Chandler's",
	"Weaver's",
	"Mason's",
	"Thatcher's",
	"Miller's",
	"Carter's",
	"Dyer's",
	"Potter's",
	"Sawyer's",
	"Skinner's",
	"Glover's",
}

type Site = Builder.Site
type Style = Builder.Style
type Rect = Builder.Rect

type Shape = {
	plan: TownPlan.House,
	timber: Color3,
	wall: Style,
	half: number, -- half the width to the side wall centre lines
	back: number, -- z of the back wall's centre line
}

local function rect(x: number, width: number, minY: number, maxY: number): Rect
	return { MinX = x - width / 2, MaxX = x + width / 2, MinY = minY, MaxY = maxY }
end

local function frontZ(shape: Shape, storey: number): number
	return shape.plan.Depth / 2 + JETTIES[storey] - THICKNESS / 2 - INSET
end

local function storeyBase(storey: number): number
	if storey == 1 then
		return FLOOR
	end
	return FLOOR + GROUND_HEIGHT + SLAB + (storey - 2) * (UPPER_HEIGHT + SLAB)
end

local function storeyHeight(storey: number): number
	return if storey == 1 then GROUND_HEIGHT else UPPER_HEIGHT
end

local function beam(site: Site, shape: Shape, name: string, size: Vector3, at: CFrame)
	local options: Builder.PartOptions = { structural = true, health = 60, reward = 3 }
	Builder.Part(site, name, size, at, shape.timber, Enum.Material.Wood, options)
end

local function glazing(site: Site, shape: Shape, wall: CFrame, outward: number, opening: Rect)
	local width, height = opening.MaxX - opening.MinX, opening.MaxY - opening.MinY
	local centre = wall * CFrame.new((opening.MinX + opening.MaxX) / 2, (opening.MinY + opening.MaxY) / 2, 0)
	Builder.Part(
		site,
		"WindowGlass",
		Vector3.new(width + 0.1, height + 0.1, 0.25),
		centre,
		Color3.fromRGB(176, 208, 220),
		Enum.Material.Glass,
		{ brickType = "Glass", structural = true, transparency = 0.35 }
	)
	local face = outward * (THICKNESS / 2 + 0.1)
	local sill = Vector3.new(width + 0.6, 0.35, 0.3)
	beam(site, shape, "WindowSill", sill, centre * CFrame.new(0, -height / 2 - 0.15, face))
end

-- One storey's four walls, posts and windows
local function storey(site: Site, shape: Shape, index: number)
	local plan = shape.plan
	local base, height = storeyBase(index), storeyHeight(index)
	local front, back, half = frontZ(shape, index), shape.back, shape.half
	local length = 2 * half - THICKNESS
	local turned = CFrame.Angles(0, math.rad(90), 0)

	local openings: { Rect } = {}
	local windows: { Rect } = {}
	if index == 1 then
		table.insert(openings, rect(-(plan.Width / 2 - 3.6), 4, 0, 7.6))
		if plan.Shop then
			table.insert(openings, rect(plan.Width / 2 - 4.4, 6, 3.4, 7.6)) -- serving hatch
		else
			table.insert(windows, rect(plan.Width / 2 - 4, 4, 3.4, 6.8))
		end
	else
		for _, side in { -1, 1 } do
			table.insert(windows, rect(side * plan.Width / 4, 3, 2.8, 6))
		end
	end
	table.move(windows, 1, #windows, #openings + 1, openings)

	local frontWall = CFrame.new(0, base, front)
	Builder.Wall(site, frontWall, length, height, THICKNESS, shape.wall, BRICK, openings, index == 1)
	for _, opening in windows do
		glazing(site, shape, frontWall, 1, opening)
	end

	local backWall = CFrame.new(0, base, back)
	local rear: { Rect } = if index == 2 then { rect(0, 3, 2.8, 6) } else {}
	Builder.Wall(site, backWall, length, height, THICKNESS, shape.wall, PARTY_BRICK, rear, index == 1)
	for _, opening in rear do
		glazing(site, shape, backWall, -1, opening)
	end

	local depth = front - back - THICKNESS
	for _, side in { -1, 1 } do
		local wall = CFrame.new(side * half, base, (front + back) / 2) * turned
		Builder.Wall(site, wall, depth, height, THICKNESS, shape.wall, PARTY_BRICK, nil, index == 1)
		for _, z in { front, back } do
			local post = Vector3.new(0.9, height, 0.9)
			beam(site, shape, "CornerBeam", post, CFrame.new(side * half, base + height / 2, z))
		end
	end
end

-- Exposed framing on the front of an upper storey: rails, a stud and two braces
local function framing(site: Site, shape: Shape, index: number)
	local plan = shape.plan
	local base = storeyBase(index)
	local z = frontZ(shape, index) + THICKNESS / 2 + 0.1
	local length = 2 * shape.half - THICKNESS
	beam(site, shape, "Rail", Vector3.new(length, 0.5, 0.2), CFrame.new(0, base + 0.25, z))
	beam(site, shape, "Rail", Vector3.new(length, 0.5, 0.2), CFrame.new(0, base + 7.6, z))
	beam(site, shape, "Stud", Vector3.new(0.5, 6.85, 0.2), CFrame.new(0, base + 3.93, z))
	local run = plan.Width / 4 - 2.4
	if run > 0.6 then
		for _, side in { -1, 1 } do
			local x = side * (plan.Width / 4 + 1.7 + run / 2)
			local tilt = CFrame.Angles(0, 0, side * math.atan(run / 6.6))
			beam(site, shape, "Brace", Vector3.new(0.4, 6.8, 0.2), CFrame.new(x, base + 3.9, z) * tilt)
		end
	end
end

local function slab(site: Site, shape: Shape, index: number)
	local front = shape.plan.Depth / 2 + JETTIES[index] - INSET
	local back = -shape.plan.Depth / 2 + INSET
	Builder.Panel(
		site,
		CFrame.new(0, storeyBase(index) - SLAB / 2, (front + back) / 2),
		Vector3.new(shape.plan.Width - 2 * INSET, SLAB, front - back),
		{ color = WOOD, material = Enum.Material.WoodPlanks, brickType = "Timber" },
		FLOOR_BRICK
	)
end

-- Returns the height of the roof's underside a distance `out` from the ridge
local function roof(site: Site, shape: Shape, index: number): (number) -> number
	local plan = shape.plan
	local top = storeyBase(plan.Storeys + 1) - SLAB
	local front, back = frontZ(shape, plan.Storeys), shape.back
	local tile = ROOFS[(index * 2 + plan.Storeys) % #ROOFS + 1]
	local style = { color = tile.color, material = tile.material, brickType = "Roof" }
	local angle = math.rad(if plan.Gable then 46 + (index * 7) % 9 else 39 + (index * 5) % 8)
	local halfSpan: number, length: number, frame: CFrame
	local ends: { CFrame } = {}
	if plan.Gable then
		halfSpan = shape.half
		local nose = front + THICKNESS / 2 + 0.6
		local tail = -plan.Depth / 2 + INSET
		length = nose - tail
		frame = CFrame.new(0, 0, (nose + tail) / 2)
		ends = { CFrame.new(0, 0, front), CFrame.new(0, 0, back) }
	else
		halfSpan = (front - back) / 2
		length = plan.Width - 0.4
		local turned = CFrame.Angles(0, math.rad(90), 0)
		frame = CFrame.new(0, 0, (front + back) / 2) * turned
		for _, side in { -1, 1 } do
			table.insert(ends, CFrame.new(side * shape.half, 0, (front + back) / 2) * turned)
		end
	end
	local rise = halfSpan * math.tan(angle)
	for _, place in ends do
		Builder.Gable(site, place, 0, halfSpan, top, rise, THICKNESS, shape.wall)
	end
	local slope = Builder.Pitch(halfSpan, top, angle, -0.1)
	Builder.Roof(site, frame, { slope }, length, style, shape.timber, ROOF_BRICK)
	if plan.Gable then
		local z = front + THICKNESS / 2 + 0.1
		beam(site, shape, "TieBeam", Vector3.new(2 * halfSpan - THICKNESS, 0.5, 0.2), CFrame.new(0, top + 0.25, z))
		beam(site, shape, "KingPost", Vector3.new(0.5, rise - 1.2, 0.2), CFrame.new(0, top + rise / 2 - 0.1, z))
	end
	return function(out: number): number
		return top + (halfSpan - out) * math.tan(angle)
	end
end

local function chimney(site: Site, shape: Shape, index: number, surface: (number) -> number)
	local plan = shape.plan
	local side = if index % 2 == 0 then 1 else -1
	local x = side * (plan.Width / 2 - 2.6)
	local z = if plan.Gable then shape.back + 3 else shape.back + 2.6
	local middle = (frontZ(shape, plan.Storeys) + shape.back) / 2
	local low = surface(if plan.Gable then math.abs(x) else math.abs(z - middle)) - 0.6
	local height = 4.5 + index % 3
	local options: Builder.PartOptions = { brickType = "Stone", structural = true, health = 120 }
	local stack = CFrame.new(x, low + height / 2, z)
	Builder.Part(site, "BrickChimney", Vector3.new(2, height, 2), stack, BRICKWORK, Enum.Material.Brick, options)
	local cap = CFrame.new(x, low + height + 0.25, z)
	Builder.Part(site, "ChimneyCap", Vector3.new(2.6, 0.5, 2.6), cap, STONE, Enum.Material.Cobblestone, options)
end

local function piece(site: Site, name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material)
	Builder.Part(site, name, size, CFrame.new(at), color, material, { health = 40, reward = 8 })
end

local function furniture(site: Site, shape: Shape, pick: number)
	local right = shape.plan.Width / 2 - 2.8
	local rear = -shape.plan.Depth / 2 + 4
	local cloth = DOORS[pick % #DOORS + 1]
	piece(site, "Bed", Vector3.new(3.4, 1.4, 6), Vector3.new(right, FLOOR + 0.7, rear), cloth, Enum.Material.Fabric)
	local board = Vector3.new(-right + 1, FLOOR + 1.25, rear + 3)
	piece(site, "Table", Vector3.new(3.2, 2.5, 2.6), board, WOOD, Enum.Material.WoodPlanks)
	local stool = Vector3.new(-right + 4, FLOOR + 0.75, rear + 3)
	if shape.plan.Storeys < 3 then -- the tall houses are at their part limit
		piece(site, "Stool", Vector3.new(1.3, 1.5, 1.3), stool, WOOD, Enum.Material.Wood)
	end
	Builder.Barrel(site, "Barrel", Vector3.new(right, FLOOR + 1.3, rear + 6), 2, 2.6, WOOD)
end

local function wares(site: Site, shape: Shape, kind: string)
	local right = shape.plan.Width / 2 - 2.8
	local rear = -shape.plan.Depth / 2 + 3
	local planks = Enum.Material.WoodPlanks
	piece(site, "Shelving", Vector3.new(6, 5, 1.2), Vector3.new(-1, FLOOR + 2.5, rear - 1.5), WOOD, planks)
	if kind == "blacksmith" then
		local forge = Vector3.new(right, FLOOR + 1.5, rear + 2)
		piece(site, "ForgeHearth", Vector3.new(3.4, 3, 3.4), forge, BRICKWORK, Enum.Material.Brick)
		local embers = forge + Vector3.new(0, 1.75, 0)
		local glow = Color3.fromRGB(255, 120, 30)
		piece(site, "ForgeEmbers", Vector3.new(2.6, 0.5, 2.6), embers, glow, Enum.Material.Neon)
		local anvil = Vector3.new(0, FLOOR + 0.8, rear + 5)
		piece(site, "AnvilBase", Vector3.new(1.4, 1.6, 1.8), anvil, IRON, Enum.Material.Metal)
		piece(site, "Anvil", Vector3.new(2, 1, 3), anvil + Vector3.new(0, 1.3, 0), IRON, Enum.Material.Metal)
	elseif kind == "tavern" then
		for i = 0, 2 do
			Builder.Barrel(site, "AleBarrel", Vector3.new(right, FLOOR + 1.6, rear + i * 3), 2.4, 3.2, WOOD)
		end
		piece(site, "TavernTable", Vector3.new(4, 2.6, 4), Vector3.new(-2, FLOOR + 1.3, 0), WOOD, planks)
		piece(site, "TavernBench", Vector3.new(1.3, 1.5, 4), Vector3.new(-5, FLOOR + 0.75, 0), WOOD, planks)
	elseif kind == "bakery" then
		local oven = Vector3.new(right - 0.5, FLOOR + 2.3, rear)
		piece(site, "BreadOven", Vector3.new(4.4, 4.6, 3.4), oven, BRICKWORK, Enum.Material.Brick)
		local mouth = oven + Vector3.new(0, -0.5, 1.9)
		local fire = Color3.fromRGB(255, 140, 40)
		piece(site, "OvenMouth", Vector3.new(2.2, 1.4, 0.4), mouth, fire, Enum.Material.Neon)
		piece(site, "KneadingTable", Vector3.new(3, 2.8, 5), Vector3.new(-right + 1, FLOOR + 1.4, 0), LINEN, planks)
		for i = -1, 1 do
			local loaf = Vector3.new(-right + 1, FLOOR + 3.2, i * 1.5)
			local crust = Color3.fromRGB(196, 136, 70)
			piece(site, "BreadLoaf", Vector3.new(1.4, 0.8, 0.9), loaf, crust, Enum.Material.Sand)
		end
	else
		for i = 0, 2 do
			local crate = Vector3.new(right, FLOOR + 1.3, rear + i * 3)
			piece(site, "Crate", Vector3.new(2.6, 2.6, 2.6), crate, WOOD, planks)
			local sack = Vector3.new(-right, FLOOR + 1.2, rear + 2 + i * 2.4)
			piece(site, "Sack", Vector3.new(1.8, 2.4, 1.8), sack, LINEN, Enum.Material.Fabric)
		end
	end
end

local function shopFront(site: Site, shape: Shape, kind: string)
	local info = SHOPS[kind]
	local ground = shape.plan.Depth / 2
	local x = shape.plan.Width / 2 - 4.4
	local counter = CFrame.new(x, FLOOR + 1.7, ground - THICKNESS - 0.8)
	local sturdy = { health = 60, reward = 15 }
	Builder.Part(site, "ShopCounter", Vector3.new(6, 3.4, 1.2), counter, WOOD, Enum.Material.WoodPlanks, sturdy)
	local awning = CFrame.new(x, FLOOR + 8.2, ground + 0.75) * CFrame.Angles(math.rad(18), 0, 0)
	local cloth = { brickType = "Roof", structural = true }
	Builder.Part(site, "Awning", Vector3.new(7, 0.3, 1.9), awning, info.awning, Enum.Material.Fabric, cloth)
	-- Flat on the jettied wall, under its windows
	local front = frontZ(shape, 2) + THICKNESS / 2 + 0.35
	local sign = Builder.Part(
		site,
		"ShopSign",
		Vector3.new(math.min(10, shape.plan.Width - 3), 1.9, 0.3),
		CFrame.new(0, storeyBase(2) + 1.3, front),
		info.awning,
		Enum.Material.WoodPlanks,
		{ health = 50, reward = 12, structural = true }
	)
	RailKit.Letter(sign, info.sign, Enum.NormalId.Back)
end

-- Hangs under the jetty from an iron bracket, and comes down with the house
local function hangingSign(site: Site, shape: Shape, colour: Color3)
	local plan = shape.plan
	local bracket = CFrame.new(plan.Width / 2 - 1.6, 8.6, plan.Depth / 2 + 0.5)
	local options = { health = 30, reward = 3, structural = true }
	Builder.Part(site, "SignBracket", Vector3.new(0.2, 0.2, 1.2), bracket, IRON, Enum.Material.Metal, options)
	local board = bracket * CFrame.new(0, -0.9, 0.1)
	Builder.Part(site, "HangingSign", Vector3.new(0.3, 1.6, 1), board, colour, Enum.Material.WoodPlanks, options)
end

-- The door stands open against the inside of the front wall
local function door(site: Site, shape: Shape, pick: number)
	local x = -(shape.plan.Width / 2 - 3.6)
	local z = frontZ(shape, 1) - THICKNESS / 2
	local at = CFrame.new(x - 2, FLOOR + 3.7, z - 1.9) * CFrame.Angles(0, math.rad(90), 0)
	local colour = DOORS[pick % #DOORS + 1]
	local oak = { health = 60, reward = 10, structural = true }
	Builder.Part(site, "OakDoor", Vector3.new(3.8, 7.4, 0.35), at, colour, Enum.Material.WoodPlanks, oak)
end

function TownHouse.Build(parent: Instance, plan: TownPlan.House, index: number)
	local turn = CFrame.Angles(0, math.rad(plan.Yaw), 0)
	local origin = CFrame.new(plan.X, 0, plan.Z) * turn * CFrame.new(0, 0, -plan.Depth / 2)
	local kind = plan.Shop
	local id = if kind then "shop_" .. kind else "town_house_" .. index
	if kind == "general" then
		id = "shop_hamlet" -- the general store kept its old id when it moved into town
	end
	local name = if kind then SHOPS[kind].name else NAMES[index % #NAMES + 1] .. " House"
	local site = Builder.NewSite(parent, origin, id, name, 35, FLOOR)

	local shape: Shape = {
		plan = plan,
		timber = TIMBERS[index % #TIMBERS + 1],
		wall = { color = WALLS[(index * 3) % #WALLS + 1], material = Enum.Material.Concrete, brickType = "Plaster" },
		half = plan.Width / 2 - THICKNESS / 2 - INSET,
		back = -plan.Depth / 2 + THICKNESS / 2 + INSET,
	}

	local floor = Vector3.new(plan.Width, FLOOR, plan.Depth)
	Builder.Ground(site, "Floor", floor, CFrame.new(0, FLOOR / 2, 0), STONE, Enum.Material.Cobblestone)
	for level = 1, plan.Storeys do
		storey(site, shape, level)
		if level > 1 then
			slab(site, shape, level)
			framing(site, shape, level)
		end
	end
	chimney(site, shape, index, roof(site, shape, index))
	door(site, shape, index)
	if kind then
		shopFront(site, shape, kind)
		wares(site, shape, kind)
	else
		furniture(site, shape, index)
	end
	if plan.Sign then
		hangingSign(site, shape, DOORS[(index + 2) % #DOORS + 1])
	end
end

return TownHouse
