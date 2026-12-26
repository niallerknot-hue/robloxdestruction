--!strict
-- Shared building helpers for the outer areas: structures, walls, roofs, houses, towers and trees.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local BrickWall = require(script.Parent.Parent.BrickWall)
local DestructionEngine = require(script.Parent.Parent.DestructionEngine)

local PartBuilder = {}

export type Structure = { Model: Model, Id: string }

export type HouseStyle = {
	Width: number,
	Depth: number,
	Storeys: number, -- 1, or 2 with a jettied upper floor
	StoreyHeight: number,
	RoofRise: number,
	Wall: Color3,
	Frame: Color3,
	Roof: Color3,
	RoofMaterial: Enum.Material,
	WallMaterial: Enum.Material?,
	WallType: string?,
	BrickSize: number?,
	Chimney: boolean?,
}

local MAX_TIMBER = 8 -- longest single beam or post
local WALL = 1 -- house wall thickness
local GLASS_COLOR = Color3.fromRGB(150, 195, 215)
local LANTERN_COLOR = Color3.fromRGB(255, 205, 110)

local function typeStats(brickType: string): (number, number)
	local types = Constants.BrickTypes :: { [string]: { Health: number, Reward: number } }
	local stats = types[brickType] or types.Plaster
	return stats.Health, stats.Reward
end

function PartBuilder.Structure(
	parent: Instance,
	id: string,
	name: string,
	zoneId: string,
	baseY: number,
	respawnTime: number?
): Structure
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	DestructionEngine.RegisterStructure(id, name, respawnTime, baseY, zoneId)
	return { Model = model, Id = id }
end

local function configure(
	part: BasePart,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
)
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

-- Never destructible: floors, stairs, paving, bridge decks, piers
function PartBuilder.Solid(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	configure(part, name, size, cf, color, material)
	part.Parent = parent
	return part
end

-- Decoration that nothing collides with or can hit (flowers, ropes)
function PartBuilder.Deco(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local part = PartBuilder.Solid(parent, "Decoration", size, cf, color, material)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	return part
end

local function register(s: Structure, part: BasePart, brickType: string, structural: boolean)
	if structural then
		part:SetAttribute("Structural", true)
	end
	part.Parent = s.Model
	local health, reward = typeStats(brickType)
	DestructionEngine.RegisterDestructiblePart(part, health, reward, s.Id)
end

-- A destructible part that falls when it loses its connection to the ground
function PartBuilder.Piece(
	s: Structure,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	brickType: string,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	if shape then
		part.Shape = shape
	end
	configure(part, name, size, cf, color, material)
	register(s, part, brickType, true)
	return part
end

-- A destructible part that only breaks when hit (parapet stones, boulders)
function PartBuilder.Loose(
	s: Structure,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	brickType: string
): Part
	local part = Instance.new("Part")
	configure(part, name, size, cf, color, material)
	register(s, part, brickType, false)
	return part
end

-- A structural part standing on uneven ground, marked as ground-supported whatever the structure's base height
function PartBuilder.Rooted(
	s: Structure,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	brickType: string,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	if shape then
		part.Shape = shape
	end
	configure(part, name, size, cf, color, material)
	part:SetAttribute("Grounded", true)
	register(s, part, brickType, true)
	return part
end

-- Vertical cylinder: cf is its centre
function PartBuilder.Drum(
	s: Structure,
	name: string,
	diameter: number,
	height: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	brickType: string
): Part
	return PartBuilder.Piece(
		s,
		name,
		Vector3.new(height, diameter, diameter),
		cf * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		brickType,
		Enum.PartType.Cylinder
	)
end

-- Horizontal timber along cf's X axis, split into short lengths
function PartBuilder.Beam(
	s: Structure,
	cf: CFrame,
	length: number,
	height: number,
	depth: number,
	color: Color3,
	material: Enum.Material?
)
	local count = math.max(1, math.ceil(length / MAX_TIMBER))
	local step = length / count
	for i = 1, count do
		PartBuilder.Piece(
			s,
			"Beam",
			Vector3.new(step, height, depth),
			cf * CFrame.new(-length / 2 + (i - 0.5) * step, 0, 0),
			color,
			material or Enum.Material.Wood,
			"Timber"
		)
	end
end

-- Vertical timber standing on cf, split into short lengths
function PartBuilder.Post(
	s: Structure,
	cf: CFrame,
	height: number,
	width: number,
	color: Color3,
	material: Enum.Material?
)
	local count = math.max(1, math.ceil(height / MAX_TIMBER))
	local step = height / count
	for i = 1, count do
		PartBuilder.Piece(
			s,
			"Post",
			Vector3.new(width, step, width),
			cf * CFrame.new(0, (i - 0.5) * step, 0),
			color,
			material or Enum.Material.Wood,
			"Timber"
		)
	end
end

function PartBuilder.Wall(
	s: Structure,
	origin: CFrame,
	length: number,
	height: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	brickType: string,
	brickSize: number,
	openings: { BrickWall.Opening }?,
	grounded: boolean?
)
	BrickWall.Build(s.Model, origin, length, height, thickness, color, material, s.Id, {
		BrickSize = brickSize,
		Type = brickType,
		Openings = openings,
		Grounded = grounded ~= false,
	})
end

function PartBuilder.Panel(
	s: Structure,
	centre: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	brickType: string,
	brickSize: number
)
	BrickWall.BuildPanel(s.Model, centre, size, color, material, s.Id, { BrickSize = brickSize, Type = brickType })
end

function PartBuilder.Opening(centreX: number, width: number, minY: number, height: number): BrickWall.Opening
	return { MinX = centreX - width / 2, MaxX = centreX + width / 2, MinY = minY, MaxY = minY + height }
end

-- Glass, sill and mullion filling a window opening. origin is the wall's origin.
function PartBuilder.Window(s: Structure, origin: CFrame, opening: BrickWall.Opening, thickness: number, frame: Color3)
	local width, height = opening.MaxX - opening.MinX, opening.MaxY - opening.MinY
	local centre = origin * CFrame.new((opening.MinX + opening.MaxX) / 2, (opening.MinY + opening.MaxY) / 2, 0)
	PartBuilder.Piece(
		s,
		"WindowGlass",
		Vector3.new(width, height, 0.2),
		centre,
		GLASS_COLOR,
		Enum.Material.Glass,
		"Glass"
	).Transparency =
		0.35
	local bar = Vector3.new(0.25, height, thickness * 0.6)
	PartBuilder.Piece(s, "Mullion", bar, centre, frame, Enum.Material.Wood, "Timber")
	PartBuilder.Piece(
		s,
		"Sill",
		Vector3.new(width + 0.6, 0.3, thickness + 0.5),
		centre * CFrame.new(0, -height / 2 + 0.15, 0),
		frame,
		Enum.Material.Wood,
		"Timber"
	)
end

-- Two tiled slopes, a ridge and filled gable ends. top is the centre of the wall tops;
-- the ridge runs along local X and the underside of each slope meets the outer edge of the walls.
function PartBuilder.GableRoof(
	s: Structure,
	top: CFrame,
	width: number,
	depth: number,
	rise: number,
	overhang: number,
	roofColor: Color3,
	roofMaterial: Enum.Material,
	gableColor: Color3,
	gableMaterial: Enum.Material,
	gableType: string,
	brickSize: number?
)
	local angle = math.atan(rise / (depth / 2))
	local thickness = 0.8
	local run = depth / 2 + overhang
	local slopeLength = run / math.cos(angle)
	local midY = (rise - overhang * math.tan(angle)) / 2
	for _, side in { 1, -1 } do
		local centre = top
			* CFrame.new(0, midY + math.cos(angle) * thickness / 2, side * (run / 2 + math.sin(angle) * thickness / 2))
			* CFrame.Angles(side * angle, 0, 0)
		PartBuilder.Panel(
			s,
			centre,
			Vector3.new(width + overhang * 2, thickness, slopeLength),
			roofColor,
			roofMaterial,
			"Roof",
			brickSize or 5
		)
	end
	PartBuilder.Beam(
		s,
		top * CFrame.new(0, rise + thickness * 0.8, 0),
		width + overhang * 2,
		0.7,
		0.9,
		roofColor:Lerp(Color3.new(0, 0, 0), 0.35)
	)
	for _, endX in { width / 2 - WALL / 2, -width / 2 + WALL / 2 } do
		for _, side in { 1, -1 } do
			local wedge = Instance.new("WedgePart")
			local cf = top * CFrame.new(endX, rise / 2, side * depth / 4)
			if side == 1 then
				cf *= CFrame.Angles(0, math.pi, 0)
			end
			configure(wedge, "Gable", Vector3.new(WALL, rise, depth / 2), cf, gableColor, gableMaterial)
			register(s, wedge, gableType, true)
		end
	end
end

-- Timber-framed house. ground is the centre of its footprint at ground level; the front faces local +Z.
function PartBuilder.House(s: Structure, ground: CFrame, style: HouseStyle)
	local width, depth, storey = style.Width, style.Depth, style.StoreyHeight
	local wallMaterial = style.WallMaterial or Enum.Material.Plaster
	local wallType = style.WallType or "Plaster"
	local brickSize = style.BrickSize or 5
	local frame = style.Frame
	local side = CFrame.Angles(0, math.pi / 2, 0)

	local function walls(
		base: CFrame,
		storeyDepth: number,
		front: { BrickWall.Opening },
		sides: { BrickWall.Opening },
		grounded: boolean
	)
		local frontOrigin = base * CFrame.new(0, 0, storeyDepth / 2 - WALL / 2)
		local backOrigin = base * CFrame.new(0, 0, -storeyDepth / 2 + WALL / 2) * CFrame.Angles(0, math.pi, 0)
		local function wall(origin: CFrame, length: number, openings: { BrickWall.Opening })
			PartBuilder.Wall(
				s,
				origin,
				length,
				storey,
				WALL,
				style.Wall,
				wallMaterial,
				wallType,
				brickSize,
				openings,
				grounded
			)
			for _, opening in openings do
				if opening.MinY > 0 then
					PartBuilder.Window(s, origin, opening, WALL, frame)
				end
			end
		end
		wall(frontOrigin, width, front)
		wall(backOrigin, width, {})
		for _, direction in { 1, -1 } do
			local origin = base * CFrame.new(direction * (width / 2 - WALL / 2), 0, 0) * side
			wall(origin, storeyDepth - WALL * 2, sides)
		end
		for _, x in { -width / 2, width / 2 } do
			for _, z in { -storeyDepth / 2, storeyDepth / 2 } do
				PartBuilder.Post(s, base * CFrame.new(x, 0, z), storey, 0.8, frame)
			end
		end
	end

	-- A ring of timbers on top of a storey. outer is how far it reaches past a wall of the given depth.
	local function ring(base: CFrame, wallDepth: number, outer: number)
		local beamDepth = WALL + outer
		for _, direction in { 1, -1 } do
			PartBuilder.Beam(
				s,
				base * CFrame.new(0, 0.3, direction * (wallDepth / 2 - WALL / 2 + outer / 2)),
				width + 0.4,
				0.6,
				beamDepth,
				frame
			)
			PartBuilder.Beam(
				s,
				base * CFrame.new(direction * (width / 2 - WALL / 2), 0.3, 0) * side,
				wallDepth - WALL * 2,
				0.6,
				WALL + 0.4,
				frame
			)
		end
	end

	local doorWidth, doorHeight = 4, math.min(7, storey - 1)
	local windowX = width / 2 - 3
	local front = {
		PartBuilder.Opening(0, doorWidth, 0, doorHeight),
		PartBuilder.Opening(-windowX, 2.5, 3, 3),
		PartBuilder.Opening(windowX, 2.5, 3, 3),
	}
	walls(ground, depth, front, {}, true)
	-- Door, set back inside its frame
	PartBuilder.Piece(
		s,
		"Door",
		Vector3.new(doorWidth, doorHeight, 0.4),
		ground * CFrame.new(0, doorHeight / 2, depth / 2 - WALL / 2),
		frame:Lerp(Color3.fromRGB(150, 90, 45), 0.35),
		Enum.Material.WoodPlanks,
		"Timber"
	)

	local top = ground * CFrame.new(0, storey, 0)
	local roofDepth = depth
	if style.Storeys >= 2 then
		roofDepth = depth + 2
		ring(top, depth, 1)
		local upper = top * CFrame.new(0, 0.6, 0)
		local upperFront = {
			PartBuilder.Opening(-windowX, 2.8, 2.5, 3),
			PartBuilder.Opening(windowX, 2.8, 2.5, 3),
		}
		walls(upper, roofDepth, upperFront, { PartBuilder.Opening(0, 2.8, 2.5, 3) }, false)
		PartBuilder.Post(s, upper * CFrame.new(0, 0, roofDepth / 2), storey, 0.6, frame)
		for _, direction in { 1, -1 } do
			PartBuilder.Piece(
				s,
				"Brace",
				Vector3.new(0.45, storey * 0.75, 0.3),
				upper
					* CFrame.new(direction * 1.4, storey / 2, roofDepth / 2)
					* CFrame.Angles(0, 0, -direction * math.rad(28)),
				frame,
				Enum.Material.Wood,
				"Timber"
			)
		end
		top = upper * CFrame.new(0, storey, 0)
	end
	ring(top, roofDepth, 0.2)

	PartBuilder.GableRoof(
		s,
		top * CFrame.new(0, 0.6, 0),
		width,
		roofDepth + 0.4,
		style.RoofRise,
		1,
		style.Roof,
		style.RoofMaterial,
		style.Wall,
		wallMaterial,
		wallType
	)

	if style.Chimney then
		local height = (top.Position.Y - ground.Position.Y) + style.RoofRise + 2
		local stack = ground * CFrame.new(width / 2 + 0.9, 0, -depth / 4)
		local count = math.ceil(height / 6)
		for i = 1, count do
			PartBuilder.Piece(
				s,
				"Chimney",
				Vector3.new(1.8, height / count, 2.4),
				stack * CFrame.new(0, (i - 0.5) * height / count, 0),
				Color3.fromRGB(150, 85, 65),
				Enum.Material.Brick,
				"Stone"
			)
		end
		PartBuilder.Piece(
			s,
			"ChimneyCap",
			Vector3.new(2.4, 0.6, 3),
			stack * CFrame.new(0, height + 0.3, 0),
			Color3.fromRGB(95, 90, 85),
			Enum.Material.Slate,
			"Stone"
		)
	end
end

-- Crenellations along cf's X axis, standing on cf
function PartBuilder.Merlons(
	s: Structure,
	cf: CFrame,
	length: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	brickType: string
)
	local count = math.max(2, math.floor((length + 2.5) / 4.5))
	local gap = (length - 2.2) / (count - 1)
	for i = 1, count do
		PartBuilder.Piece(
			s,
			"Merlon",
			Vector3.new(2.2, 2.6, thickness),
			cf * CFrame.new(-length / 2 + 1.1 + (i - 1) * gap, 1.3, 0),
			color,
			material,
			brickType
		)
	end
end

-- Eight-sided stone tower with arrow slits, crenellations and an optional pointed roof
function PartBuilder.Tower(
	s: Structure,
	base: CFrame,
	apothem: number,
	height: number,
	color: Color3,
	trim: Color3,
	brickType: string,
	roof: Color3?
)
	local thickness = 2
	local side = 2 * apothem * math.tan(math.pi / 8)
	for i = 0, 7 do
		local face = base * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, apothem - thickness / 2)
		local slits = {}
		if i % 2 == 0 then
			table.insert(slits, PartBuilder.Opening(0, 0.9, height * 0.45, 4))
		end
		PartBuilder.Wall(s, face, side, height, thickness, color, Enum.Material.Cobblestone, brickType, 6, slits)
		-- Projecting trim course and a merlon on every face
		PartBuilder.Piece(
			s,
			"Cornice",
			Vector3.new(side + 0.5, 1.2, thickness + 1),
			face * CFrame.new(0, height + 0.6, 0.2),
			trim,
			Enum.Material.Slate,
			brickType
		)
		PartBuilder.Piece(
			s,
			"Merlon",
			Vector3.new(side * 0.55, 2.4, 1.2),
			face * CFrame.new(0, height + 2.4, 0.6),
			color,
			Enum.Material.Cobblestone,
			brickType
		)
	end
	if not roof then
		return
	end
	local y = height + 1.2
	-- Drum under the roof so the cone rests on the cornice
	for i, diameter in { apothem * 2, apothem * 1.55, apothem * 1.1, apothem * 0.65 } do
		local tier = if i == 1 then 3 else 2.4
		PartBuilder.Drum(
			s,
			"TowerRoof",
			diameter,
			tier,
			base * CFrame.new(0, y + tier / 2, 0),
			roof:Lerp(Color3.new(1, 1, 1), (i - 1) * 0.04),
			Enum.Material.Slate,
			"Roof"
		)
		y += tier
	end
	PartBuilder.Post(s, base * CFrame.new(0, y, 0), 6, 0.35, Color3.fromRGB(60, 50, 40))
	PartBuilder.Piece(
		s,
		"Pennant",
		Vector3.new(3.4, 1.8, 0.2),
		base * CFrame.new(1.8, y + 5, 0),
		Color3.fromRGB(165, 35, 40),
		Enum.Material.Fabric,
		"Timber"
	)
end

-- A lantern on a post standing on cf. The client looks for "Lantern" in the name to light it at night.
function PartBuilder.LanternPost(s: Structure, cf: CFrame, height: number)
	local iron = Color3.fromRGB(40, 40, 45)
	PartBuilder.Post(s, cf, height, 0.5, iron, Enum.Material.Metal)
	PartBuilder.Piece(
		s,
		"Lantern",
		Vector3.new(1.2, 1.4, 1.2),
		cf * CFrame.new(0, height + 0.7, 0),
		LANTERN_COLOR,
		Enum.Material.Neon,
		"Glass"
	)
	PartBuilder.Piece(
		s,
		"LampCap",
		Vector3.new(1.6, 0.3, 1.6),
		cf * CFrame.new(0, height + 1.55, 0),
		iron,
		Enum.Material.Metal,
		"Timber"
	)
end

function PartBuilder.Barrel(s: Structure, cf: CFrame)
	PartBuilder.Drum(
		s,
		"Barrel",
		2.2,
		3,
		cf * CFrame.new(0, 1.5, 0),
		Color3.fromRGB(125, 80, 42),
		Enum.Material.WoodPlanks,
		"Timber"
	)
end

function PartBuilder.Crate(s: Structure, cf: CFrame, size: number)
	PartBuilder.Piece(
		s,
		"Crate",
		Vector3.new(size, size, size),
		cf * CFrame.new(0, size / 2, 0),
		Color3.fromRGB(165, 122, 72),
		Enum.Material.WoodPlanks,
		"Timber"
	)
end

local LEAVES = {
	Color3.fromRGB(62, 118, 48),
	Color3.fromRGB(84, 136, 52),
	Color3.fromRGB(46, 98, 44),
	Color3.fromRGB(106, 140, 50),
}

-- One tree with its trunk base at position: "oak", "pine" or "birch"
function PartBuilder.Tree(s: Structure, kind: string, position: Vector3, rng: Random)
	local scale = rng:NextNumber(0.8, 1.25)
	local base = CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	local leaf = LEAVES[rng:NextInteger(1, #LEAVES)]
	local trunkHeight = (if kind == "pine" then 6 elseif kind == "birch" then 11 else 8) * scale
	local trunkWidth = (if kind == "oak" then 2.4 elseif kind == "pine" then 1.6 else 1.2) * scale
	local bark = if kind == "birch" then Color3.fromRGB(218, 214, 200) else Color3.fromRGB(95, 66, 42)
	PartBuilder.Rooted(
		s,
		"Trunk",
		Vector3.new(trunkHeight, trunkWidth, trunkWidth),
		base * CFrame.new(0, trunkHeight / 2 - 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		bark,
		Enum.Material.Wood,
		"Timber",
		Enum.PartType.Cylinder
	)
	local top = base * CFrame.new(0, trunkHeight - 0.5, 0)
	local function foliage(diameter: number, offset: Vector3, color: Color3)
		PartBuilder.Piece(
			s,
			"Leaves",
			Vector3.new(diameter, diameter, diameter) * scale,
			top * CFrame.new(offset * scale),
			color,
			Enum.Material.Grass,
			"Roof",
			Enum.PartType.Ball
		)
	end
	if kind == "pine" then
		local dark = leaf:Lerp(Color3.fromRGB(20, 55, 40), 0.55)
		local y = -1 * scale
		for _, diameter in { 8.5, 6.2, 3.8 } do
			local tier = 3.4 * scale
			PartBuilder.Drum(
				s,
				"Needles",
				diameter * scale,
				tier,
				top * CFrame.new(0, y + tier / 2, 0),
				dark,
				Enum.Material.Grass,
				"Roof"
			)
			y += tier
		end
	elseif kind == "birch" then
		local light = leaf:Lerp(Color3.fromRGB(170, 190, 70), 0.4)
		foliage(5.5, Vector3.new(0, 1.5, 0), light)
		foliage(3.8, Vector3.new(0.4, 4.2, 0.2), light:Lerp(Color3.new(1, 1, 1), 0.08))
	else
		foliage(9, Vector3.new(0, 2.8, 0), leaf)
		foliage(6.5, Vector3.new(3.4, 1.6, 1), leaf:Lerp(Color3.new(0, 0, 0), 0.12))
		foliage(6, Vector3.new(-2.8, 3.6, -1.6), leaf:Lerp(Color3.new(1, 1, 1), 0.08))
	end
end

return PartBuilder
