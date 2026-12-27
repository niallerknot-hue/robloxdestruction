--!strict
-- The railway: track round the whole loop, and a station at every place but Grand Central, which GrandCentral builds
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RailData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailData"))
local RailTrack = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RailTrack"))
local PartBuilder = require(script.Parent.PartBuilder)
local RailKit = require(script.Parent.RailKit)
local RailLayout = require(script.Parent.RailLayout)
local TerrainGenerator = require(script.Parent.Parent.TerrainGenerator)

local Railway = {}

local STEEL = Color3.fromRGB(150, 152, 158)
local SLEEPER = Color3.fromRGB(78, 55, 38)
local BALLAST = Color3.fromRGB(122, 114, 104)
local TRESTLE = Color3.fromRGB(105, 72, 45)
local PLANK = Color3.fromRGB(128, 92, 58)

local HALF_GAUGE = RailData.Gauge / 2
local SLEEPER_SPACING = 6
local RAISED = 3 -- rail height above the ground at which ballast gives way to a trestle
-- Where the track is crossed on the level: the dock street, and a gap north of the church so siege engines can get
-- out to the hills
local CROSSINGS = { Vector3.new(-202, 0, 55), Vector3.new(-40, 0, -148) }
local CROSSING_HALF = 5
local LOW_STEP = 1.9 -- just under the tallest step a siege engine can climb

local function ground(position: Vector3): number
	return TerrainGenerator.GetHeight(position.X, position.Z)
end

-- The rail head's centre line and its level right-hand direction
local function frameAt(distance: number): (Vector3, Vector3)
	local frame = RailTrack.At(distance)
	local right = frame.RightVector
	return RailTrack.PositionAt(distance), Vector3.new(right.X, 0, right.Z).Unit
end

-- A box from a to b, its top face on that line
local function span(
	parent: Instance,
	name: string,
	a: Vector3,
	b: Vector3,
	width: number,
	height: number,
	color: Color3,
	material: Enum.Material
)
	local length = (b - a).Magnitude
	PartBuilder.Solid(
		parent,
		name,
		Vector3.new(width, height, length + 0.15),
		CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -height / 2, 0),
		color,
		material
	)
end

-- Long on the straights, short round the curves, so the rails never show their corners
local function pieceLength(distance: number): number
	local turn = RailTrack.At(distance).LookVector:Dot(RailTrack.At(distance + 8).LookVector)
	local angle = math.acos(math.clamp(turn, -1, 1))
	if angle < 0.001 then
		return 14
	end
	return math.clamp(math.sqrt(8 * (8 / angle) * 0.14), 6, 14)
end

local function buildTrack(parent: Instance)
	local total = RailTrack.Length
	local distance = 0
	while distance < total - 0.01 do
		local length = pieceLength(distance)
		if total - distance - length < 5 then
			length = total - distance
		end
		local a, rightA = frameAt(distance)
		local b, rightB = frameAt(distance + length)
		for _, side in { -1, 1 } do
			local from = a + rightA * (side * HALF_GAUGE)
			local to = b + rightB * (side * HALF_GAUGE)
			span(parent, "Rail", from, to, 0.4, 0.5, STEEL, Enum.Material.Metal)
		end
		local middle = RailTrack.PositionAt(distance + length / 2)
		local lowest = math.min(ground(a), ground(middle), ground(b))
		if middle.Y - ground(middle) <= RAISED then
			local top = Vector3.new(0, -0.85, 0)
			local depth = math.max(0.5, math.min(a.Y, b.Y) - 0.85 - lowest + 0.4)
			span(parent, "Ballast", a + top, b + top, 8, depth, BALLAST, Enum.Material.Pebble)
		else
			-- Two stringers carry the sleepers between the trestle's bents
			local drop = Vector3.new(0, -0.9, 0)
			for _, side in { -1, 1 } do
				local from = a + rightA * (side * HALF_GAUGE) + drop
				local to = b + rightB * (side * HALF_GAUGE) + drop
				span(parent, "Stringer", from, to, 0.7, 0.8, TRESTLE, Enum.Material.Wood)
			end
		end
		distance += length
	end

	local sleepers = math.floor(total / SLEEPER_SPACING)
	for i = 0, sleepers - 1 do
		local position, right = frameAt(i * total / sleepers)
		local forward = Vector3.new(0, 1, 0):Cross(right)
		PartBuilder.Solid(
			parent,
			"Sleeper",
			Vector3.new(7, 0.4, 1.4),
			CFrame.lookAlong(position - Vector3.new(0, 0.7, 0), forward),
			SLEEPER,
			Enum.Material.Wood
		)
	end
end

-- True where a bent's post would stand on a path or among the lake bridge's piers
local function postInTheWay(x: number, z: number): boolean
	if RailLayout.PathDistance(x, z) < 4 then
		return true
	end
	return x > 318 and x < 350 and z > 122 and z < 146
end

local function buildTrestles(parent: Instance)
	local distance = 0
	while distance < RailTrack.Length - 8 do
		local position, right = frameAt(distance)
		local floor = ground(position)
		local spacing = 16
		if position.Y - floor > RAISED then
			-- Wider bays over water, so boats have room between the posts
			if TerrainGenerator.GetWaterSurface(position.X, position.Z) then
				spacing = 24
			end
			local forward = Vector3.new(0, 1, 0):Cross(right)
			local standing = false
			for _, side in { -1, 1 } do
				local foot = position + right * (side * 3.2)
				if not postInTheWay(foot.X, foot.Z) then
					local bottom = ground(foot) - 1
					local top = position.Y - 2.1
					if top > bottom then
						PartBuilder.Solid(
							parent,
							"TrestlePost",
							Vector3.new(1, top - bottom, 1),
							CFrame.lookAlong(Vector3.new(foot.X, (top + bottom) / 2, foot.Z), forward),
							TRESTLE,
							Enum.Material.Wood
						)
						standing = true
					end
				end
			end
			if standing then
				PartBuilder.Solid(
					parent,
					"TrestleCap",
					Vector3.new(8, 0.8, 1.2),
					CFrame.lookAlong(position - Vector3.new(0, 1.7, 0), forward),
					TRESTLE,
					Enum.Material.Wood
				)
			end
		end
		distance += spacing
	end
end

-- Planks flush with the rails and a gentle ramp either side, so feet and siege engines roll over
local function buildCrossing(parent: Instance, where: Vector3)
	local best, bestGap = 0, math.huge
	for distance = 0, RailTrack.Length, 1 do
		local position = RailTrack.PositionAt(distance)
		local gap = Vector2.new(position.X - where.X, position.Z - where.Z).Magnitude
		if gap < bestGap then
			best, bestGap = distance, gap
		end
	end
	local position, right = frameAt(best)
	local forward = Vector3.new(0, 1, 0):Cross(right)
	local top = position.Y - 0.05
	local floor = ground(position)
	local height = top - floor + 0.2
	local function plank(offset: number, width: number)
		local centre = position + right * offset
		PartBuilder.Solid(
			parent,
			"CrossingPlank",
			Vector3.new(width, height, CROSSING_HALF * 2),
			CFrame.lookAlong(Vector3.new(centre.X, top - height / 2, centre.Z), forward),
			PLANK,
			Enum.Material.WoodPlanks
		)
	end
	plank(0, 4.5)
	for _, side in { -1, 1 } do
		plank(side * 3.45, 1.4)
		local outward = right * side
		local centre = position + outward * 6.9
		local wedge = Instance.new("WedgePart")
		wedge.Name = "CrossingRamp"
		wedge.Size = Vector3.new(CROSSING_HALF * 2, top - floor, 5.5)
		-- A wedge is low at its front, which here faces away from the track
		wedge.CFrame = CFrame.lookAlong(Vector3.new(centre.X, (top + floor) / 2, centre.Z), outward)
		wedge.Color = PLANK
		wedge.Material = Enum.Material.WoodPlanks
		wedge.Anchored = true
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Parent = parent
	end
end

-- Stations -------------------------------------------------------------------------------------------------------

type Style = {
	Zone: string,
	Deck: Color3,
	DeckMaterial: Enum.Material,
	Post: Color3,
	Roof: Color3,
	RoofMaterial: Enum.Material,
	Lit: boolean?, -- carries a real lantern
}

local STYLES: { [string]: Style } = {
	dock = {
		Zone = "Dock",
		Deck = Color3.fromRGB(125, 90, 58),
		DeckMaterial = Enum.Material.WoodPlanks,
		Post = Color3.fromRGB(82, 58, 40),
		Roof = Color3.fromRGB(110, 80, 55),
		RoofMaterial = Enum.Material.WoodPlanks,
		Lit = true,
	},
	south = {
		Zone = "Village",
		Deck = Color3.fromRGB(145, 135, 118),
		DeckMaterial = Enum.Material.Cobblestone,
		Post = Color3.fromRGB(62, 105, 72),
		Roof = Color3.fromRGB(78, 125, 85),
		RoofMaterial = Enum.Material.Slate,
		Lit = true,
	},
	lake = {
		Zone = "Lake",
		Deck = Color3.fromRGB(178, 150, 112),
		DeckMaterial = Enum.Material.WoodPlanks,
		Post = Color3.fromRGB(230, 230, 222),
		Roof = Color3.fromRGB(70, 120, 160),
		RoofMaterial = Enum.Material.Slate,
	},
	market = {
		Zone = "Market",
		Deck = Color3.fromRGB(150, 92, 72),
		DeckMaterial = Enum.Material.Brick,
		Post = Color3.fromRGB(85, 58, 40),
		Roof = Color3.fromRGB(180, 55, 50),
		RoofMaterial = Enum.Material.Fabric,
	},
	castle = {
		Zone = "Castle",
		Deck = Color3.fromRGB(140, 136, 128),
		DeckMaterial = Enum.Material.Cobblestone,
		Post = Color3.fromRGB(95, 92, 88),
		Roof = Color3.fromRGB(70, 72, 90),
		RoofMaterial = Enum.Material.Slate,
	},
	hills = {
		Zone = "Hills",
		Deck = Color3.fromRGB(122, 126, 108),
		DeckMaterial = Enum.Material.Slate,
		Post = Color3.fromRGB(100, 98, 94),
		Roof = Color3.fromRGB(95, 100, 70),
		RoofMaterial = Enum.Material.Grass,
	},
	siege = {
		Zone = "Hills",
		Deck = Color3.fromRGB(95, 68, 45),
		DeckMaterial = Enum.Material.WoodPlanks,
		Post = Color3.fromRGB(70, 50, 34),
		Roof = Color3.fromRGB(120, 40, 35),
		RoofMaterial = Enum.Material.Fabric,
		Lit = true,
	},
}

local STAIR_WIDTH = 6
local INNER, WIDTH, HALF = RailLayout.PlatformInner, RailLayout.PlatformWidth, RailLayout.PlatformHalf

local function buildStation(parent: Instance, station: RailTrack.Station, style: Style)
	local folder = Instance.new("Folder")
	folder.Name = station.Name
	folder.Parent = parent
	local top = RailTrack.PositionAt(station.Distance).Y + 1

	-- A point beside the track: "along" the track from the station's middle, "out" from the centre line. The frame
	-- looks away from the track, so its X axis runs along the platform.
	local function at(along: number, out: number, y: number): CFrame
		local position, right = frameAt(station.Distance + along)
		local outward = right * station.Side
		local point = position + outward * out
		return CFrame.lookAlong(Vector3.new(point.X, y, point.Z), outward)
	end

	local function solid(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material)
		PartBuilder.Solid(folder, name, size, cf, color, material)
	end

	-- The deck: a solid bank where it is low, or a floor on posts where it stands high
	local slabs = 4
	local slab = HALF * 2 / slabs
	for i = 1, slabs do
		local along = -HALF + (i - 0.5) * slab
		local middle = INNER + WIDTH / 2
		local floor = ground(at(along, middle, 0).Position)
		local thickness = if top - floor <= 4 then top - floor + 0.6 else 1
		solid(
			"Platform",
			Vector3.new(slab + 0.6, thickness, WIDTH),
			at(along, middle, top - thickness / 2),
			style.Deck,
			style.DeckMaterial
		)
		if thickness == 1 then
			for _, out in { INNER + 1.5, INNER + WIDTH - 1 } do
				local foot = ground(at(along, out, 0).Position) - 1
				solid(
					"PlatformPost",
					Vector3.new(1, top - 1 - foot, 1),
					at(along, out, (top - 1 + foot) / 2),
					style.Post,
					Enum.Material.Wood
				)
			end
		end
	end

	-- Steps down to the ground: along the platform at the lake, out from its back everywhere else
	if station.Id == "lake" then
		for step = 1, 40 do
			local along = -HALF - (step - 0.5) * 1.4
			local height = top - step
			local cf = at(along, INNER + WIDTH - STAIR_WIDTH / 2, 0)
			local floor = ground(cf.Position)
			if height <= floor + 0.3 then
				break
			end
			local size = Vector3.new(1.5, height - floor + 0.5, STAIR_WIDTH)
			local y = (height + floor - 0.5) / 2
			solid("Step", size, cf + Vector3.new(0, y, 0), style.Deck, style.DeckMaterial)
		end
	else
		for step = 1, 40 do
			local height = top - step * 0.9
			local out = INNER + WIDTH + (step - 0.5) * 1.3
			local floor = ground(at(0, out, 0).Position)
			if height <= floor + 0.3 then
				break
			end
			solid(
				"Step",
				Vector3.new(STAIR_WIDTH, height - floor + 0.5, 1.4),
				at(0, out, (height + floor - 0.5) / 2),
				style.Deck,
				style.DeckMaterial
			)
		end
	end

	local s =
		PartBuilder.Structure(folder, "rail_station_" .. station.Id, station.Name .. " Station", style.Zone, top, 45)

	-- Canopy: two posts at the back and a roof reaching forward over the bench
	for _, along in { 4, 14 } do
		PartBuilder.Post(s, at(along, 12.6, top), 8, 0.7, style.Post)
		PartBuilder.Piece(
			s,
			"Bracket",
			Vector3.new(0.5, 0.5, 5.4),
			at(along, 9.55, top + 7.75),
			style.Post,
			Enum.Material.Wood,
			"Timber"
		)
	end
	for _, along in { 6, 12 } do
		PartBuilder.Piece(
			s,
			"Canopy",
			Vector3.new(6.2, 0.5, 8),
			at(along, 9.8, top + 8.25),
			style.Roof,
			style.RoofMaterial,
			"Roof"
		)
	end

	RailKit.Bench(s, at(9, 11.8, top) * CFrame.Angles(0, math.pi, 0), style.Post)
	if style.Lit then
		PartBuilder.LanternPost(s, at(-14.5, 12.4, top), 7)
	else
		RailKit.Lamp(s, at(-14.5, 12.4, top), 7)
	end

	-- The name board, at the back of the platform and facing the track
	for _, along in { -12, -5 } do
		PartBuilder.Post(s, at(along, 13, top), 4, 0.4, style.Post)
	end
	RailKit.Board(s, at(-8.5, 13, top + 5.5) * CFrame.Angles(0, math.pi, 0), 11, 3, station.Name)

	-- Something that belongs to the place
	if station.Id == "dock" then
		PartBuilder.Barrel(s, at(-14, 7.5, top))
		PartBuilder.Barrel(s, at(-11.5, 7.8, top))
		PartBuilder.Crate(s, at(14, 9, top), 2.4)
	elseif station.Id == "south" then
		for _, along in { -13, -9, -5 } do
			PartBuilder.Piece(
				s,
				"FlowerBox",
				Vector3.new(3, 1.1, 1.2),
				at(along, 10.8, top + 0.55),
				Color3.fromRGB(100, 68, 44),
				Enum.Material.WoodPlanks,
				"Timber"
			)
			PartBuilder.Piece(
				s,
				"Flowers",
				Vector3.new(2.8, 0.7, 1),
				at(along, 10.8, top + 1.45),
				Color3.fromRGB(225, 85, 110),
				Enum.Material.LeafyGrass,
				"Glass"
			)
		end
	elseif station.Id == "lake" then
		PartBuilder.Post(s, at(15.2, 9, top), 12, 0.4, style.Post)
		PartBuilder.Piece(
			s,
			"Pennant",
			Vector3.new(3, 1.8, 0.2),
			at(13.5, 9, top + 11),
			style.Roof,
			Enum.Material.Fabric,
			"Timber"
		)
	elseif station.Id == "market" then
		PartBuilder.Crate(s, at(-14, 8.5, top), 2.2)
		PartBuilder.Crate(s, at(-11.5, 8.8, top), 1.8)
		for _, along in { 6, 12 } do
			PartBuilder.Piece(
				s,
				"Awning",
				Vector3.new(6.2, 1, 0.25),
				at(along, 5.9, top + 7.6),
				Color3.fromRGB(240, 234, 215),
				Enum.Material.Fabric,
				"Roof"
			)
		end
	elseif station.Id == "castle" then
		-- A battlemented wall along the back, left of the steps
		PartBuilder.Beam(s, at(-9.5, 12.95, top + 0.75), 12, 1.5, 0.9, style.Deck, Enum.Material.Cobblestone)
		PartBuilder.Beam(s, at(9.5, 12.95, top + 0.75), 12, 1.5, 0.9, style.Deck, Enum.Material.Cobblestone)
		for _, along in { -14.5, -11, -7.5, -4.5, 4.5, 7.5, 11, 14.5 } do
			PartBuilder.Piece(
				s,
				"Merlon",
				Vector3.new(1.6, 1.4, 0.9),
				at(along, 12.95, top + 2.2),
				style.Deck,
				Enum.Material.Cobblestone,
				"Stone"
			)
		end
	elseif station.Id == "hills" then
		for i, size in { 2.6, 1.9, 1.2 } do
			PartBuilder.Piece(
				s,
				"Cairn",
				Vector3.new(size, 1.1, size),
				at(14, 7, top + (i - 1) * 1.1 + 0.55),
				style.Post,
				Enum.Material.Slate,
				"Stone"
			)
		end
	elseif station.Id == "siege" then
		for i = 0, 6 do
			PartBuilder.Post(s, at(-15.5 + i * 2, 12.9, top), 4 + i % 2 * 0.5, 1, style.Post)
		end
	end
end

-- Marks track that lies on the ground, so SiegeService lets engines roll over it instead of treating it as a wall
local function markLowSteps(track: Instance)
	for _, part in track:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "TrestlePost" and part.Name ~= "TrestleCap" then
			local top = part.Position.Y + part.Size.Y / 2
			if top - ground(part.Position) <= LOW_STEP then
				part:SetAttribute("LowStep", true)
			end
		end
	end
end

function Railway.Build(parent: Instance)
	local track = Instance.new("Folder")
	track.Name = "Track"
	track.Parent = parent
	buildTrack(track)
	buildTrestles(track)
	for _, crossing in CROSSINGS do
		buildCrossing(track, crossing)
	end
	markLowSteps(track)
	for _, station in RailTrack.Stations do
		local style = STYLES[station.Id]
		if style then
			buildStation(parent, station, style)
		end
	end
end

return Railway
