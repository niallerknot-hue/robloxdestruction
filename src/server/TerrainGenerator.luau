--!strict
local Workspace = game:GetService("Workspace")

local TerrainGenerator = {}

-- Overall map bounds (in studs)
local MAP_MIN_X = -300
local MAP_MAX_X = 640
local MAP_MIN_Z = -340
local MAP_MAX_Z = 360
local MAP_MIN_Y = -32
local MAP_MAX_Y = 56

-- Voxel resolution (Roblox smooth terrain requires resolution 4)
local RESOLUTION = 4

-- Slice dimensions in voxels (40x40 voxels = 160x160 studs)
local SLICE_VOXELS_X = 40
local SLICE_VOXELS_Z = 40

-- Village pad specification: x -220 to 140, z -150 to 190, flat at y = 0
local PAD_MIN_X = -220
local PAD_MAX_X = 140
local PAD_MIN_Z = -150
local PAD_MAX_Z = 190
local PAD_BLEND = 20

-- North-east hills specification: Centre (250, -200), radius 130, height 40 above land
local HILL_CENTER_X = 250
local HILL_CENTER_Z = -200
local HILL_RADIUS = 130
local HILL_HEIGHT = 40

-- Castle plateau specification: flat at exactly y = 35 inside radius 120, sloped down to radius 160
local PLATEAU_CENTER_X = 460
local PLATEAU_CENTER_Z = -60
local PLATEAU_RADIUS = 160
local PLATEAU_INNER_RADIUS = 120
local PLATEAU_TOP_Y = 35

-- Roads painted into the terrain. The castle road also reshapes the ground into a steady climb.
local CASTLE_ROAD_POINTS = {
	{ 140, 0 },
	{ 250, -30 },
	{ 345, -60 },
}
local CASTLE_ROAD_HALF_WIDTH = 8
local CASTLE_ROAD_MIN_BANK = 8
local CASTLE_ROAD_BANK_PER_STUD = 1.2
local CASTLE_ROAD_RAMP_START = 8 -- distance along the road before it starts climbing
local CASTLE_ROAD_RAMP_END = 204 -- reaches the top just outside the flat plateau

local LAKE_PATH_POINTS = {
	{ 140, 110 },
	{ 183, 130 },
	{ 227, 130 },
	{ 294, 112 },
	{ 334, 132 },
	{ 366, 162 },
}
local LAKE_PATH_HALF_WIDTH = 4

-- Village lanes on the flat pad, between the building footprints in docs/MAP.md. Material only.
local STREET_HALF_WIDTH = 4
local VILLAGE_STREETS: { { points: { { number } }, material: Enum.Material } } = {
	-- Plaza to the castle road
	{
		points = { { 28, 8 }, { 60, 8 }, { 76, -7 }, { 118, -7 }, { 132, 0 }, { 140, 0 } },
		material = Enum.Material.Cobblestone,
	},
	-- East street to the lake path
	{
		points = { { 76, -7 }, { 72, 30 }, { 72, 102 }, { 92, 108 }, { 140, 110 } },
		material = Enum.Material.Cobblestone,
	},
	-- Church, past the west side of the barn
	{ points = { { -20, -28 }, { -20, -102 }, { 16, -105 } }, material = Enum.Material.Cobblestone },
	-- Farm yard
	{ points = { { -20, -50 }, { 2, -50 } }, material = Enum.Material.Ground },
	-- South row
	{ points = { { 2, 28 }, { 2, 102 } }, material = Enum.Material.Cobblestone },
	{ points = { { -44, 102 }, { 72, 102 } }, material = Enum.Material.Cobblestone },
	-- Hamlet
	{ points = { { -44, 102 }, { -101, 120 }, { -101, 165 } }, material = Enum.Material.Ground },
	{ points = { { -101, 120 }, { -134, 110 } }, material = Enum.Material.Ground },
	-- River dock
	{
		points = { { -28, 10 }, { -60, 10 }, { -140, 40 }, { -220, 60 }, { -244, 60 } },
		material = Enum.Material.Ground,
	},
}

-- Cobbles under the plateau's buildings and square, so no grass pokes through their floors: { x0, x1, z0, z1 }
local PAVED = {
	{ 439, 546, -129, -41 }, -- castle bailey
	{ 382, 428, -26, 18 }, -- market square
	{ 391, 419, -51, -35 }, -- guildhall
	{ 366, 382, -39, -5 }, -- houses west of the square
	{ 392, 424, 16, 32 },
	{ 429, 445, -23, 12 },
	{ 390, 424, -111, -93 },
	{ 425, 441, -114, -98 },
}

-- Hills around the edge of the map, so it doesn't end in a bare cliff
local RIM_WIDTH = 30
local RIM_HEIGHT = 18

-- Level building spots. A nil Height keeps the natural height at the centre.
export type Pad = { X: number, Z: number, Radius: number, Blend: number, Height: number? }

local PADS: { [string]: Pad } = {
	Watchtower = { X = 250, Z = -200, Radius = 14, Blend = 12 },
	Abbey = { X = 196, Z = -240, Radius = 25, Blend = 14 },
	StoneCircle = { X = 302, Z = -244, Radius = 19, Blend = 12 },
	Boathouse = { X = 379, Z = 158, Radius = 16, Blend = 10, Height = 0.5 },
	Dock = { X = -236, Z = 62, Radius = 20, Blend = 8, Height = 0.5 },
	Bridge1West = { X = 183, Z = 130, Radius = 6, Blend = 8, Height = 0.5 },
	Bridge1East = { X = 227, Z = 130, Radius = 6, Blend = 8, Height = 0.5 },
	Bridge2West = { X = 294, Z = 112, Radius = 6, Blend = 8, Height = 0.5 },
	Bridge2East = { X = 334, Z = 132, Radius = 6, Blend = 8, Height = 0.5 },
}
TerrainGenerator.Pads = PADS

-- River specification: polyline route through 12 points
-- Width 24 (half-width 12, bank width 8)
-- Surface at y = -2, channel floor at y = -6
local RIVER_HALF_WIDTH = 12
local RIVER_BANK_WIDTH = 8
local RIVER_SURFACE_Y = -2
local RIVER_FLOOR_Y = -6

type RiverSegment = {
	AX: number,
	AZ: number,
	VX: number,
	VZ: number,
	LenSq: number,
}

local RIVER_POINTS = {
	{ -289, -292 }, -- springs from the northern rim
	{ -285, -150 },
	{ -270, 0 },
	{ -265, 120 },
	{ -265, 200 },
	{ -215, 250 },
	{ -120, 255 },
	{ 0, 255 },
	{ 130, 260 },
	{ 200, 170 },
	{ 210, 90 },
	{ 290, 60 },
	{ 330, 70 },
	{ 320, 110 },
	{ 300, 150 },
}

local RIVER_SEGMENTS: { RiverSegment } = {}
for i = 1, #RIVER_POINTS - 1 do
	local p1 = RIVER_POINTS[i]
	local p2 = RIVER_POINTS[i + 1]
	local vx = p2[1] - p1[1]
	local vz = p2[2] - p1[2]
	table.insert(RIVER_SEGMENTS, {
		AX = p1[1],
		AZ = p1[2],
		VX = vx,
		VZ = vz,
		LenSq = vx * vx + vz * vz,
	})
end

local function getDistanceToRiverPolyline(x: number, z: number): number
	local minDist = math.huge
	for _, seg in RIVER_SEGMENTS do
		local apX = x - seg.AX
		local apZ = z - seg.AZ
		local t = math.clamp((apX * seg.VX + apZ * seg.VZ) / seg.LenSq, 0, 1)
		local cX = seg.AX + t * seg.VX
		local cZ = seg.AZ + t * seg.VZ
		local dx = x - cX
		local dz = z - cZ
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < minDist then
			minDist = dist
		end
	end
	return minDist
end

-- Lake specification: Centre (300, 240), radius 110, flat basin radius 80
-- Surface at y = -2, basin floor at y = -10
local LAKE_CENTER_X = 300
local LAKE_CENTER_Z = 240
local LAKE_RADIUS = 110
local LAKE_INNER_RADIUS = 80
local LAKE_SURFACE_Y = -2
local LAKE_FLOOR_Y = -10

-- Distance to a polyline, and how far along it the nearest point lies
local function distanceToPath(points: { { number } }, x: number, z: number): (number, number)
	local best, bestAlong = math.huge, 0
	local travelled = 0
	for i = 1, #points - 1 do
		local ax, az = points[i][1], points[i][2]
		local vx, vz = points[i + 1][1] - ax, points[i + 1][2] - az
		local length = math.sqrt(vx * vx + vz * vz)
		local t = math.clamp(((x - ax) * vx + (z - az) * vz) / (length * length), 0, 1)
		local dx, dz = x - (ax + t * vx), z - (az + t * vz)
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist < best then
			best, bestAlong = dist, travelled + t * length
		end
		travelled += length
	end
	return best, bestAlong
end

local function smoothStep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rolling ground, north-east hills and the castle plateau, before pads, roads and water
local function naturalHeight(x: number, z: number): number
	-- Base gentle ground noise (roughly 6 studs variation)
	local height = math.noise(x * 0.012, z * 0.012, 1.25) * 6

	-- North-east hills (rolling hills, bell curve with secondary noise)
	local dxHills, dzHills = x - HILL_CENTER_X, z - HILL_CENTER_Z
	local distHills = math.sqrt(dxHills * dxHills + dzHills * dzHills)
	if distHills < HILL_RADIUS then
		local bell = (1 + math.cos(math.pi * distHills / HILL_RADIUS)) * 0.5
		local rolling = 0.85 + 0.3 * math.noise(x * 0.025, z * 0.025, 2.5)
		height += HILL_HEIGHT * bell * rolling
	end

	-- Castle plateau: blends everything else away so the top is exactly flat
	local dxPlateau, dzPlateau = x - PLATEAU_CENTER_X, z - PLATEAU_CENTER_Z
	local distPlateau = math.sqrt(dxPlateau * dxPlateau + dzPlateau * dzPlateau)
	if distPlateau < PLATEAU_RADIUS then
		local weight = smoothStep((PLATEAU_RADIUS - distPlateau) / (PLATEAU_RADIUS - PLATEAU_INNER_RADIUS))
		height = height * (1 - weight) + PLATEAU_TOP_Y * weight
	end

	return height
end

local padHeights: { [string]: number } = {}
for name, pad in PADS do
	padHeights[name] = pad.Height or naturalHeight(pad.X, pad.Z)
end

type HeightSample = {
	GroundHeight: number,
	WaterSurface: number?,
	IsPlateauSlope: boolean,
	Road: Enum.Material?,
}

local function sampleHeight(x: number, z: number): HeightSample
	-- 1 to 3. Noise, hills and plateau
	local landHeight = naturalHeight(x, z)

	for name, pad in PADS do
		local reach = pad.Radius + pad.Blend
		local dx, dz = x - pad.X, z - pad.Z
		if math.abs(dx) < reach and math.abs(dz) < reach then
			local weight = smoothStep((reach - math.sqrt(dx * dx + dz * dz)) / pad.Blend)
			landHeight = landHeight * (1 - weight) + padHeights[name] * weight
		end
	end

	local dxPlateau, dzPlateau = x - PLATEAU_CENTER_X, z - PLATEAU_CENTER_Z
	local distPlateau = math.sqrt(dxPlateau * dxPlateau + dzPlateau * dzPlateau)
	local isPlateauSlope = distPlateau > PLATEAU_INNER_RADIUS and distPlateau < PLATEAU_RADIUS

	-- Castle road: a level cross-section climbing at a steady grade, with banks wide enough to stay gentle
	local road: Enum.Material? = nil
	local roadDist, along = distanceToPath(CASTLE_ROAD_POINTS, x, z)
	local climb = math.clamp((along - CASTLE_ROAD_RAMP_START) / (CASTLE_ROAD_RAMP_END - CASTLE_ROAD_RAMP_START), 0, 1)
	local roadHeight = PLATEAU_TOP_Y * climb
	local bank = math.max(CASTLE_ROAD_MIN_BANK, math.abs(roadHeight - landHeight) * CASTLE_ROAD_BANK_PER_STUD)
	if roadDist < CASTLE_ROAD_HALF_WIDTH + bank then
		local weight = smoothStep((CASTLE_ROAD_HALF_WIDTH + bank - roadDist) / bank)
		landHeight = landHeight * (1 - weight) + roadHeight * weight
		if roadDist <= CASTLE_ROAD_HALF_WIDTH then
			road = Enum.Material.Cobblestone
			isPlateauSlope = false
		end
	end
	if not road and distanceToPath(LAKE_PATH_POINTS, x, z) <= LAKE_PATH_HALF_WIDTH then
		road = Enum.Material.Ground
	end
	if not road then
		for _, street in VILLAGE_STREETS do
			if distanceToPath(street.points, x, z) <= STREET_HALF_WIDTH then
				road = street.material
				break
			end
		end
	end
	if not road then
		for _, area in PAVED do
			if x >= area[1] and x <= area[2] and z >= area[3] and z <= area[4] then
				road = Enum.Material.Cobblestone
				break
			end
		end
	end

	-- Boundary rim. The river and lake are carved afterwards, so they still cut through it.
	local edge = math.min(x - MAP_MIN_X, MAP_MAX_X - x, z - MAP_MIN_Z, MAP_MAX_Z - z)
	if edge < RIM_WIDTH then
		local weight = smoothStep((RIM_WIDTH - edge) / (RIM_WIDTH - 6))
		local hills = RIM_HEIGHT + math.noise(x * 0.03, z * 0.03, 4.5) * 10
		landHeight = math.min(landHeight + weight * hills, MAP_MAX_Y - 4)
	end

	-- 4. Village pad blending (flat at 0, edges blend over 20 studs)
	local dxPad = math.max(0, math.max(PAD_MIN_X - x, x - PAD_MAX_X))
	local dzPad = math.max(0, math.max(PAD_MIN_Z - z, z - PAD_MAX_Z))
	local distPad = math.sqrt(dxPad * dxPad + dzPad * dzPad)

	local padWeight = 0
	if distPad <= 0 then
		padWeight = 1
	elseif distPad < PAD_BLEND then
		local t = 1 - (distPad / PAD_BLEND)
		padWeight = t * t * (3 - 2 * t)
	end

	local groundHeight = landHeight * (1 - padWeight)

	-- 5. River channel carving and water surface
	local waterSurface: number? = nil
	local distRiver = getDistanceToRiverPolyline(x, z)
	if distRiver < (RIVER_HALF_WIDTH + RIVER_BANK_WIDTH) then
		local channelFactor = 0
		if distRiver <= RIVER_HALF_WIDTH then
			channelFactor = 1
		else
			local t = (RIVER_HALF_WIDTH + RIVER_BANK_WIDTH - distRiver) / RIVER_BANK_WIDTH
			channelFactor = t * t * (3 - 2 * t)
		end

		-- Ensure channel does not cut into village pad
		local effectiveChannel = channelFactor * (1 - padWeight)
		if effectiveChannel > 0 then
			groundHeight = (1 - effectiveChannel) * groundHeight + effectiveChannel * RIVER_FLOOR_Y

			if distRiver <= (RIVER_HALF_WIDTH + 2) and padWeight <= 0 and groundHeight < RIVER_SURFACE_Y then
				waterSurface = RIVER_SURFACE_Y
			end
		end
	end

	-- 6. Lake basin carving and water surface
	local dxLake = x - LAKE_CENTER_X
	local dzLake = z - LAKE_CENTER_Z
	local distLake = math.sqrt(dxLake * dxLake + dzLake * dzLake)
	if distLake < LAKE_RADIUS then
		local basinFactor = 0
		if distLake <= LAKE_INNER_RADIUS then
			basinFactor = 1
		else
			local t = (LAKE_RADIUS - distLake) / (LAKE_RADIUS - LAKE_INNER_RADIUS)
			basinFactor = t * t * (3 - 2 * t)
		end

		local effectiveBasin = basinFactor * (1 - padWeight)
		if effectiveBasin > 0 then
			groundHeight = (1 - effectiveBasin) * groundHeight + effectiveBasin * LAKE_FLOOR_Y

			if distLake <= (LAKE_RADIUS - 2) and groundHeight < LAKE_SURFACE_Y then
				waterSurface = LAKE_SURFACE_Y
			end
		end
	end

	-- Water exists only where ground is lower than water surface
	if waterSurface ~= nil and groundHeight >= waterSurface then
		waterSurface = nil
	end

	return {
		GroundHeight = groundHeight,
		WaterSurface = waterSurface,
		IsPlateauSlope = isPlateauSlope,
		Road = road,
	}
end

-- Roblox renders a solid surface this far above the height its voxel occupancies describe
local SURFACE_OFFSET = 2

local function determineVoxel(sample: HeightSample, voxelCenterY: number): (Enum.Material, number, number)
	local groundHeight = sample.GroundHeight
	local waterSurface = sample.WaterSurface
	local voxelBottom = voxelCenterY - 2
	local voxelTop = voxelCenterY + 2
	-- The height written to voxels, so that the visible surface lands on groundHeight
	local solidHeight = groundHeight - SURFACE_OFFSET

	-- Solid ground occupancy
	local solidOcc = 0.0
	local material = Enum.Material.Air

	if voxelBottom >= solidHeight then
		solidOcc = 0.0
	elseif voxelTop <= solidHeight then
		solidOcc = 1.0
	else
		solidOcc = math.clamp((solidHeight - voxelBottom) / 4, 0.05, 1.0)
	end

	-- Material assignment for solid voxels
	if solidOcc > 0 then
		local depth = solidHeight - voxelCenterY
		if waterSurface ~= nil and math.abs(groundHeight - waterSurface) <= 3 then
			material = Enum.Material.Sand
		elseif sample.Road and depth <= 6 then
			material = sample.Road
		elseif depth > 20 or sample.IsPlateauSlope then
			material = Enum.Material.Rock
		elseif depth > 6 then
			material = Enum.Material.Ground
		else
			material = Enum.Material.Grass
		end
	end

	-- Liquid water occupancy
	local liquidOcc = 0.0
	if waterSurface ~= nil and voxelBottom < waterSurface and voxelTop > solidHeight then
		local waterTop = math.min(voxelTop, waterSurface)
		local waterBottom = math.max(voxelBottom, solidHeight)
		if waterTop > waterBottom then
			local rawLiquid = (waterTop - waterBottom) / 4
			liquidOcc = math.clamp(rawLiquid, 0.0, 1.0 - solidOcc)
		end
	end

	-- Pure water voxels use SolidMaterial = Air and LiquidOccupancy in WriteVoxelChannels
	if solidOcc <= 0.02 and liquidOcc > 0 then
		solidOcc = 0.0
		material = Enum.Material.Air
	end

	return material, solidOcc, liquidOcc
end

TerrainGenerator.Bounds = { MinX = MAP_MIN_X, MaxX = MAP_MAX_X, MinZ = MAP_MIN_Z, MaxZ = MAP_MAX_Z }

-- Ground height (not counting water) at a world position
function TerrainGenerator.GetHeight(x: number, z: number): number
	return sampleHeight(x, z).GroundHeight
end

-- Height of the water surface at a position, or nil on dry land
function TerrainGenerator.GetWaterSurface(x: number, z: number): number?
	return sampleHeight(x, z).WaterSurface
end

-- True if a circle of the given radius stays clear of water, roads, level pads, the plateau and the village pad
function TerrainGenerator.IsOpenLand(x: number, z: number, radius: number): boolean
	local reach = radius + 8
	if x - reach < MAP_MIN_X or x + reach > MAP_MAX_X or z - reach < MAP_MIN_Z or z + reach > MAP_MAX_Z then
		return false
	end
	if x > PAD_MIN_X - radius and x < PAD_MAX_X + radius and z > PAD_MIN_Z - radius and z < PAD_MAX_Z + radius then
		return false
	end
	if getDistanceToRiverPolyline(x, z) < RIVER_HALF_WIDTH + RIVER_BANK_WIDTH + radius then
		return false
	end
	if math.sqrt((x - LAKE_CENTER_X) ^ 2 + (z - LAKE_CENTER_Z) ^ 2) < LAKE_RADIUS + radius then
		return false
	end
	if math.sqrt((x - PLATEAU_CENTER_X) ^ 2 + (z - PLATEAU_CENTER_Z) ^ 2) < PLATEAU_RADIUS + radius then
		return false
	end
	if distanceToPath(CASTLE_ROAD_POINTS, x, z) < CASTLE_ROAD_HALF_WIDTH + 8 + radius then
		return false
	end
	if distanceToPath(LAKE_PATH_POINTS, x, z) < LAKE_PATH_HALF_WIDTH + 3 + radius then
		return false
	end
	for _, pad in PADS do
		if math.sqrt((x - pad.X) ^ 2 + (z - pad.Z) ^ 2) < pad.Radius + radius + 4 then
			return false
		end
	end
	return true
end

function TerrainGenerator.Generate()
	local terrain = Workspace.Terrain
	terrain:Clear()

	local totalVoxelsX = math.floor((MAP_MAX_X - MAP_MIN_X) / RESOLUTION)
	local totalVoxelsZ = math.floor((MAP_MAX_Z - MAP_MIN_Z) / RESOLUTION)
	local totalVoxelsY = math.floor((MAP_MAX_Y - MAP_MIN_Y) / RESOLUTION)

	local slicesX = math.ceil(totalVoxelsX / SLICE_VOXELS_X)
	local slicesZ = math.ceil(totalVoxelsZ / SLICE_VOXELS_Z)

	for sx = 1, slicesX do
		local vxStart = (sx - 1) * SLICE_VOXELS_X + 1
		local vxEnd = math.min(sx * SLICE_VOXELS_X, totalVoxelsX)
		local countX = vxEnd - vxStart + 1

		local minX = MAP_MIN_X + (vxStart - 1) * RESOLUTION
		local maxX = MAP_MIN_X + vxEnd * RESOLUTION

		for sz = 1, slicesZ do
			local vzStart = (sz - 1) * SLICE_VOXELS_Z + 1
			local vzEnd = math.min(sz * SLICE_VOXELS_Z, totalVoxelsZ)
			local countZ = vzEnd - vzStart + 1

			local minZ = MAP_MIN_Z + (vzStart - 1) * RESOLUTION
			local maxZ = MAP_MIN_Z + vzEnd * RESOLUTION

			local minCorner = Vector3.new(minX, MAP_MIN_Y, minZ)
			local maxCorner = Vector3.new(maxX, MAP_MAX_Y, maxZ)
			local region = Region3.new(minCorner, maxCorner):ExpandToGrid(RESOLUTION)

			local materials: { { { Enum.Material } } } = {}
			local solidOccupancy: { { { number } } } = {}
			local liquidOccupancy: { { { number } } } = {}
			local hasWaterInSlice = false

			for xIdx = 1, countX do
				materials[xIdx] = {}
				solidOccupancy[xIdx] = {}
				liquidOccupancy[xIdx] = {}
				for yIdx = 1, totalVoxelsY do
					materials[xIdx][yIdx] = {}
					solidOccupancy[xIdx][yIdx] = {}
					liquidOccupancy[xIdx][yIdx] = {}
				end

				local wx = minX + (xIdx - 0.5) * RESOLUTION

				for zIdx = 1, countZ do
					local wz = minZ + (zIdx - 0.5) * RESOLUTION
					local sample = sampleHeight(wx, wz)

					for yIdx = 1, totalVoxelsY do
						local wy = MAP_MIN_Y + (yIdx - 0.5) * RESOLUTION
						local mat, sOcc, lOcc = determineVoxel(sample, wy)

						materials[xIdx][yIdx][zIdx] = mat
						solidOccupancy[xIdx][yIdx][zIdx] = sOcc
						liquidOccupancy[xIdx][yIdx][zIdx] = lOcc

						if lOcc > 0 then
							hasWaterInSlice = true
						end
					end
				end
			end

			if hasWaterInSlice then
				local channels = {
					SolidMaterial = materials,
					SolidOccupancy = solidOccupancy,
					LiquidOccupancy = liquidOccupancy,
				}
				local success, err = pcall(function()
					terrain:WriteVoxelChannels(region, RESOLUTION, channels)
				end)

				if not success then
					warn(
						string.format(
							"[TerrainGenerator] WriteVoxelChannels failed, falling back to WriteVoxels: %s",
							tostring(err)
						)
					)
					-- Fallback to standard WriteVoxels with Enum.Material.Water
					for vx = 1, countX do
						for vy = 1, totalVoxelsY do
							for vz = 1, countZ do
								if liquidOccupancy[vx][vy][vz] > 0 and solidOccupancy[vx][vy][vz] == 0 then
									materials[vx][vy][vz] = Enum.Material.Water
									solidOccupancy[vx][vy][vz] = liquidOccupancy[vx][vy][vz]
								end
							end
						end
					end
					terrain:WriteVoxels(region, RESOLUTION, materials, solidOccupancy)
				end
			else
				terrain:WriteVoxels(region, RESOLUTION, materials, solidOccupancy)
			end

			task.wait()
		end
	end
end

return TerrainGenerator
