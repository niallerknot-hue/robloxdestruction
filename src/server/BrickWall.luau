--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local DestructionEngine = require(script.Parent.DestructionEngine)

local BrickWall = {}

export type Opening = { MinX: number, MaxX: number, MinY: number, MaxY: number }
export type Options = {
	BrickSize: number?, -- default Constants.Destruction.BrickSize
	Type: string?, -- key of Constants.BrickTypes, sets health and reward. Default "Plaster"
	Openings: { Opening }?, -- doors and windows, wall-local: X from -length/2 to length/2, Y from 0 to height
	Grounded: boolean?, -- default true. False for upper storeys: no ground support and base height left alone
}

type Span = { Min: number, Max: number }

-- Gaps narrower than this produce no brick
local MIN_PIECE = 0.05
local MIN_BRICK_SIZE = 0.5
local DEFAULT_TYPE = "Plaster"

local brickTypes = Constants.BrickTypes :: { [string]: { Health: number, Reward: number } }

local function getBrickSize(options: Options?): number
	local size = if options and options.BrickSize then options.BrickSize else Constants.Destruction.BrickSize
	return math.max(MIN_BRICK_SIZE, size)
end

local function getBrickType(options: Options?): { Health: number, Reward: number }
	local name = if options and options.Type then options.Type else DEFAULT_TYPE
	local brickType = brickTypes[name]
	if not brickType then
		warn(string.format("[BrickWall] Unknown brick type '%s', using %s", name, DEFAULT_TYPE))
		return brickTypes[DEFAULT_TYPE]
	end
	return brickType
end

-- Splits a span into equal pieces no longer than brickSize, so there are no thin leftovers
local function split(min: number, max: number, brickSize: number): { Span }
	local pieces: { Span } = {}
	local length = max - min
	if length < MIN_PIECE then
		return pieces
	end

	local count = math.max(1, math.ceil(length / brickSize - 0.001))
	local step = length / count
	for i = 1, count do
		table.insert(pieces, { Min = min + (i - 1) * step, Max = min + i * step })
	end
	return pieces
end

-- Heights of the brick rows. Opening sills and lintels always fall on a row boundary.
local function buildRows(height: number, openings: { Opening }, brickSize: number): { Span }
	local cuts = { 0, height }
	for _, opening in openings do
		for _, y in { opening.MinY, opening.MaxY } do
			if y > 0 and y < height then
				table.insert(cuts, y)
			end
		end
	end
	table.sort(cuts)

	local rows: { Span } = {}
	local previous = cuts[1]
	for i = 2, #cuts do
		if cuts[i] - previous >= MIN_PIECE then
			for _, row in split(previous, cuts[i], brickSize) do
				table.insert(rows, row)
			end
			previous = cuts[i]
		end
	end
	return rows
end

-- Solid stretches of one row: the whole length minus every opening that crosses the row
local function solidSpans(length: number, openings: { Opening }, row: Span): { Span }
	local holes: { Span } = {}
	for _, opening in openings do
		if opening.MinY < row.Max - MIN_PIECE and opening.MaxY > row.Min + MIN_PIECE then
			table.insert(holes, { Min = opening.MinX, Max = opening.MaxX })
		end
	end
	table.sort(holes, function(a: Span, b: Span): boolean
		return a.Min < b.Min
	end)

	local spans: { Span } = {}
	local start = -length / 2
	local finish = length / 2
	for _, hole in holes do
		if hole.Min > start then
			table.insert(spans, { Min = start, Max = math.min(hole.Min, finish) })
		end
		start = math.max(start, hole.Max)
	end
	if start < finish then
		table.insert(spans, { Min = start, Max = finish })
	end
	return spans
end

local function createBrick(
	parent: Instance,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	column: number,
	row: number
): Part
	local brick = Instance.new("Part")
	brick.Name = "Brick"
	brick.Size = size
	brick.CFrame = cframe
	brick.Color = color
	brick.Material = material
	brick.Anchored = true
	brick.CanCollide = true
	brick.TopSurface = Enum.SurfaceType.Smooth
	brick.BottomSurface = Enum.SurfaceType.Smooth
	brick:SetAttribute("GridColumn", column)
	brick:SetAttribute("GridRow", row)
	brick.Parent = parent
	return brick
end

-- origin is the bottom centre of the wall. Length runs along local X, thickness along local Z.
function BrickWall.Build(
	parent: Instance,
	origin: CFrame,
	length: number,
	height: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	structureId: string?,
	options: Options?
): { BasePart }
	local grounded = not (options and options.Grounded == false)
	local openings: { Opening } = if options and options.Openings then options.Openings else {}
	local brickSize = getBrickSize(options)
	local brickType = getBrickType(options)

	if grounded and structureId then
		DestructionEngine.NoteGroundLevel(structureId, origin.Position.Y)
	end

	local bricks: { BasePart } = {}
	for r, row in buildRows(height, openings, brickSize) do
		local column = 0
		for _, span in solidSpans(length, openings, row) do
			for _, piece in split(span.Min, span.Max, brickSize) do
				column += 1
				local brick = createBrick(
					parent,
					origin * CFrame.new((piece.Min + piece.Max) / 2, (row.Min + row.Max) / 2, 0),
					Vector3.new(piece.Max - piece.Min, row.Max - row.Min, thickness),
					color,
					material,
					column,
					r
				)
				if grounded and r == 1 then
					brick:SetAttribute("Grounded", true)
				end
				DestructionEngine.RegisterDestructiblePart(brick, brickType.Health, brickType.Reward, structureId)
				table.insert(bricks, brick)
			end
		end
	end
	return bricks
end

-- Splits any box into bricks along its two longest axes. For roofs, floors and sloped slabs. Never grounded.
function BrickWall.BuildPanel(
	parent: Instance,
	centre: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	structureId: string?,
	options: Options?
): { BasePart }
	local brickSize = getBrickSize(options)
	local brickType = getBrickType(options)

	local thinAxis = if size.X <= size.Y and size.X <= size.Z then 1 elseif size.Y <= size.Z then 2 else 3
	local extents = { size.X, size.Y, size.Z }
	local pieces: { { Span } } = {}
	for axis = 1, 3 do
		local half = extents[axis] / 2
		pieces[axis] = if axis == thinAxis then { { Min = -half, Max = half } } else split(-half, half, brickSize)
	end

	local bricks: { BasePart } = {}
	for ix, x in pieces[1] do
		for iy, y in pieces[2] do
			for iz, z in pieces[3] do
				local offset = Vector3.new(x.Min + x.Max, y.Min + y.Max, z.Min + z.Max) / 2
				local column = if thinAxis == 1 then iz else ix
				local row = if thinAxis == 2 then iz else iy
				local brick = createBrick(
					parent,
					centre * CFrame.new(offset),
					Vector3.new(x.Max - x.Min, y.Max - y.Min, z.Max - z.Min),
					color,
					material,
					column,
					row
				)
				DestructionEngine.RegisterDestructiblePart(brick, brickType.Health, brickType.Reward, structureId)
				table.insert(bricks, brick)
			end
		end
	end
	return bricks
end

return BrickWall
