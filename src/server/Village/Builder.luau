--!strict
-- Shared part, wall, window and roof helpers for the village buildings.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Constants"))
local BrickWall = require(script.Parent.Parent.BrickWall)
local DestructionEngine = require(script.Parent.Parent.DestructionEngine)

local Builder = {}

local POST_SIZE = 1.2
local ROOF_THICKNESS = 0.8
local GLASS_COLOR = Color3.fromRGB(175, 215, 235)

export type Site = { model: Model, origin: CFrame, id: string }
export type Rect = { MinX: number, MaxX: number, MinY: number, MaxY: number }
export type PartOptions = {
	brickType: string?, -- key of Constants.BrickTypes, default "Timber"
	health: number?,
	reward: number?,
	structural: boolean?, -- falls when it loses its support
	transparency: number?,
	shape: Enum.PartType?,
	walkThrough: boolean?, -- soft planting that players and siege engines pass through
}
export type Style = { color: Color3, material: Enum.Material, brickType: string }
-- The line of a roof's underside, from the eave end to the ridge end
export type Slope = { fromX: number, fromY: number, toX: number, toY: number }

type Footprint = { minX: number, maxX: number, minZ: number, maxZ: number }
local footprints: { Footprint } = {}

function Builder.ResetFootprints()
	footprints = {}
end

function Builder.RegisterFootprint(minX: number, maxX: number, minZ: number, maxZ: number)
	table.insert(footprints, { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ })
end

function Builder.RegisterOrientedFootprint(origin: CFrame, halfWidth: number, halfLength: number)
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local corner = origin * Vector3.new(sx * halfWidth, 0, sz * halfLength)
			minX, maxX = math.min(minX, corner.X), math.max(maxX, corner.X)
			minZ, maxZ = math.min(minZ, corner.Z), math.max(maxZ, corner.Z)
		end
	end
	Builder.RegisterFootprint(minX, maxX, minZ, maxZ)
end

function Builder.OverlapsFootprint(x: number, z: number, radius: number): boolean
	for _, fp in footprints do
		local dx = x - math.clamp(x, fp.minX, fp.maxX)
		local dz = z - math.clamp(z, fp.minZ, fp.maxZ)
		if dx * dx + dz * dz < radius * radius then
			return true
		end
	end
	return false
end

-- baseHeight is the height above the origin at which structural parts count as standing on the ground
function Builder.NewSite(
	parent: Instance,
	origin: CFrame,
	id: string,
	name: string,
	respawnTime: number,
	baseHeight: number
): Site
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	DestructionEngine.RegisterStructure(id, name, respawnTime, origin.Position.Y + baseHeight, "Village")
	return { model = model, origin = origin, id = id }
end

local function shape(part: BasePart, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, name: string)
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function register(site: Site, part: BasePart, options: PartOptions)
	local stats = (Constants.BrickTypes :: any)[options.brickType or "Timber"]
	if options.structural then
		part:SetAttribute("Structural", true)
	end
	part.Transparency = options.transparency or 0
	if options.walkThrough then
		part.CanCollide = false
	end
	part.Parent = site.model
	DestructionEngine.RegisterDestructiblePart(
		part,
		options.health or stats.Health,
		options.reward or stats.Reward,
		site.id
	)
end

-- Walkable foundations, floors and steps: never registered, so never destructible
function Builder.Ground(site: Site, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material)
	local part = Instance.new("Part")
	shape(part, size, site.origin * offset, color, material, name)
	part.Parent = site.model
end

-- A destructible box, placed relative to the site origin
function Builder.Part(
	site: Site,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	options: PartOptions?
): Part
	local resolved: PartOptions = options or {}
	local part = Instance.new("Part")
	if resolved.shape then
		part.Shape = resolved.shape
	end
	shape(part, size, site.origin * offset, color, material, name)
	register(site, part, resolved)
	return part
end

-- An upright wooden barrel
function Builder.Barrel(site: Site, name: string, centre: Vector3, diameter: number, height: number, color: Color3)
	Builder.Part(
		site,
		name,
		Vector3.new(height, diameter, diameter),
		CFrame.new(centre) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		Enum.Material.WoodPlanks,
		{ shape = Enum.PartType.Cylinder, health = 45, reward = 15 }
	)
end

function Builder.Wall(
	site: Site,
	offset: CFrame,
	length: number,
	height: number,
	thickness: number,
	style: Style,
	brickSize: number,
	openings: { Rect }?,
	grounded: boolean?
)
	BrickWall.Build(
		site.model,
		site.origin * offset,
		length,
		height,
		thickness,
		style.color,
		style.material,
		site.id,
		{ BrickSize = brickSize, Type = style.brickType, Openings = openings, Grounded = grounded ~= false }
	)
end

function Builder.Panel(site: Site, centre: CFrame, size: Vector3, style: Style, brickSize: number)
	BrickWall.BuildPanel(
		site.model,
		site.origin * centre,
		size,
		style.color,
		style.material,
		site.id,
		{ BrickSize = brickSize, Type = style.brickType }
	)
end

-- Glass, mullion, sill and lintel for an opening of a wall. `wall` is the offset passed to Builder.Wall,
-- `outward` is the sign of the wall's local Z that faces outside.
function Builder.Window(
	site: Site,
	wall: CFrame,
	thickness: number,
	outward: number,
	rect: Rect,
	trim: Color3,
	glassColor: Color3?
)
	local width, height = rect.MaxX - rect.MinX, rect.MaxY - rect.MinY
	local cx, cy = (rect.MinX + rect.MaxX) / 2, (rect.MinY + rect.MaxY) / 2
	local face = outward * (thickness / 2 + 0.175)
	local frame: PartOptions = { health = 40, reward = 3, structural = true }

	Builder.Part(
		site,
		"WindowGlass",
		Vector3.new(width + 0.1, height + 0.1, 0.3),
		wall * CFrame.new(cx, cy, 0),
		glassColor or GLASS_COLOR,
		Enum.Material.Glass,
		{ brickType = "Glass", structural = true, transparency = 0.35 }
	)
	Builder.Part(
		site,
		"WindowMullion",
		Vector3.new(0.25, height + 0.2, 0.5),
		wall * CFrame.new(cx, cy, 0),
		trim,
		Enum.Material.Wood,
		frame
	)
	for _, y in { rect.MinY - 0.15, rect.MaxY + 0.15 } do
		Builder.Part(
			site,
			"WindowFrame",
			Vector3.new(width + 0.8, 0.4, 0.35),
			wall * CFrame.new(cx, y, face),
			trim,
			Enum.Material.Wood,
			frame
		)
	end
end

-- Timber corner posts, cut into pieces no longer than segmentSize
function Builder.CornerPosts(
	site: Site,
	halfX: number,
	halfZ: number,
	baseY: number,
	height: number,
	segmentSize: number,
	color: Color3
)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local y = 0
			while y < height - 0.001 do
				local segment = math.min(segmentSize, height - y)
				Builder.Part(
					site,
					"CornerBeam",
					Vector3.new(POST_SIZE, segment, POST_SIZE),
					CFrame.new(sx * halfX, baseY + y + segment / 2, sz * halfZ),
					color,
					Enum.Material.Wood,
					{ brickType = "Timber", structural = true }
				)
				y += segment
			end
		end
	end
end

-- A right triangle of gable wall. `side` is -1 or 1 (which half), the tall edge is the one nearer the ridge.
function Builder.Wedge(
	site: Site,
	frame: CFrame,
	side: number,
	innerX: number,
	baseY: number,
	z: number,
	run: number,
	rise: number,
	thickness: number,
	style: Style
)
	local position = Vector3.new(side * (innerX + run / 2), baseY + rise / 2, z)
	local turned = CFrame.fromMatrix(position, Vector3.new(0, 0, side), Vector3.yAxis, Vector3.new(-side, 0, 0))
	local part = Instance.new("WedgePart")
	shape(part, Vector3.new(thickness, rise, run), site.origin * frame * turned, style.color, style.material, "Brick")
	register(site, part, { brickType = style.brickType, structural = true })
end

-- Fills the gable above a wall whose centre line is at local z. halfSpan is the distance to the eave wall's
-- centre line. With kneeX and kneeY it fills a two-pitch (gambrel) outline, without them a plain triangle.
function Builder.Gable(
	site: Site,
	frame: CFrame,
	z: number,
	halfSpan: number,
	baseY: number,
	rise: number,
	thickness: number,
	style: Style,
	kneeX: number?,
	kneeY: number?
)
	local splitX = kneeX or halfSpan / 2
	local splitY = kneeY or rise / 2
	for _, side in { -1, 1 } do
		local block = Instance.new("Part")
		local centre = CFrame.new(side * splitX / 2, baseY + splitY / 2, z)
		local size = Vector3.new(splitX, splitY, thickness)
		shape(block, size, site.origin * frame * centre, style.color, style.material, "Brick")
		register(site, block, { brickType = style.brickType, structural = true })
		Builder.Wedge(site, frame, side, splitX, baseY, z, halfSpan - splitX, splitY, thickness, style)
		Builder.Wedge(site, frame, side, 0, baseY + splitY, z, splitX, rise - splitY, thickness, style)
	end
end

-- Roof slabs for both sides of a ridge running along the frame's Z axis. A slope that passes through
-- (wall centre line, wall top) rests on the wall.
function Builder.Roof(
	site: Site,
	frame: CFrame,
	slopes: { Slope },
	length: number,
	style: Style,
	ridgeColor: Color3,
	brickSize: number
)
	local ridgeY, ridgeAngle = 0, 0
	for _, slope in slopes do
		local run, rise = slope.fromX - slope.toX, slope.toY - slope.fromY
		local angle = math.atan2(rise, run)
		local span = math.sqrt(run * run + rise * rise)
		if slope.toX == 0 then
			ridgeY, ridgeAngle = slope.toY, angle
		end
		for _, side in { -1, 1 } do
			local x = side * ((slope.fromX + slope.toX) / 2 + math.sin(angle) * ROOF_THICKNESS / 2)
			local y = (slope.fromY + slope.toY) / 2 + math.cos(angle) * ROOF_THICKNESS / 2
			Builder.Panel(
				site,
				frame * CFrame.new(x, y, 0) * CFrame.Angles(0, 0, -side * angle),
				Vector3.new(span, ROOF_THICKNESS, length),
				style,
				brickSize
			)
		end
	end
	-- The ridge cap covers the notch where the two sides meet
	Builder.Panel(
		site,
		frame * CFrame.new(0, ridgeY + ROOF_THICKNESS / math.cos(ridgeAngle) - 0.1, 0),
		Vector3.new(1.4, 0.9, length + 0.2),
		{ color = ridgeColor, material = style.material, brickType = style.brickType },
		5.5
	)
end

-- The single pitch of an ordinary gable roof, running out past the wall by `overhang`
function Builder.Pitch(halfSpan: number, wallTop: number, angle: number, overhang: number): Slope
	local tangent = math.tan(angle)
	return {
		fromX = halfSpan + overhang,
		fromY = wallTop - overhang * tangent,
		toX = 0,
		toY = wallTop + halfSpan * tangent,
	}
end

return Builder
