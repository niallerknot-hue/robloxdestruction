--!strict
-- Front gardens, woodpiles and seats around a cottage. Local +Z is the front, the gate faces the door.
local Builder = require(script.Parent.Builder)

local Garden = {}

export type Options = {
	front: boolean, -- false where the front of the cottage opens onto the paved square
	hedge: boolean, -- a hedge, otherwise a picket fence
	woodSide: number, -- -1 or 1: the side with the woodpile, the seat goes on the other
	bench: boolean, -- a bench, otherwise a water butt
	flowers: Color3,
}

local FENCE_Z = 15.5
local WOOD = Color3.fromRGB(105, 70, 40)
local PICKET = Color3.fromRGB(225, 218, 200)
local HEDGE = Color3.fromRGB(55, 105, 45)
local SOIL = Color3.fromRGB(85, 60, 40)

local function fence(site: Builder.Site, hedge: boolean)
	local options = { health = 40, reward = 3, structural = true }
	local function piece(name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material)
		Builder.Part(site, name, size, CFrame.new(at), color, material, options)
	end

	-- Two runs leave a gate gap, 6 wide, in front of the door
	for _, side in { -1, 1 } do
		if hedge then
			local leaves = Enum.Material.Grass
			piece("Hedge", Vector3.new(8, 2.4, 1.2), Vector3.new(side * 7, 1.2, FENCE_Z), HEDGE, leaves)
			piece("Hedge", Vector3.new(1.2, 2.4, 2.8), Vector3.new(side * 10.4, 1.2, 13.5), HEDGE, leaves)
		else
			local planks = Enum.Material.WoodPlanks
			piece("FenceRail", Vector3.new(7.9, 0.35, 0.25), Vector3.new(side * 7, 2, FENCE_Z), PICKET, planks)
			for _, x in { 3.3, 7, 10.7 } do
				piece("FencePost", Vector3.new(0.6, 2.8, 0.6), Vector3.new(side * x, 1.4, FENCE_Z), PICKET, planks)
			end
			piece("FenceRail", Vector3.new(0.25, 0.35, 3.4), Vector3.new(side * 10.7, 2, 13.5), PICKET, planks)
		end
	end
end

function Garden.Build(site: Builder.Site, options: Options)
	local function prop(name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material)
		Builder.Part(site, name, size, CFrame.new(at), color, material, { health = 30, reward = 3 })
	end

	if options.front then
		fence(site, options.hedge)
		for _, side in { -1, 1 } do
			local x = side * 6.6
			prop("FlowerBed", Vector3.new(5, 0.6, 1.6), Vector3.new(x, 0.3, 14), SOIL, Enum.Material.Ground)
			prop("Flowers", Vector3.new(4.4, 0.7, 1), Vector3.new(x, 0.95, 14), options.flowers, Enum.Material.Grass)
		end
	end

	-- Three stacked logs against the side wall
	local woodX = options.woodSide * 10.4
	for _, offset in { Vector2.new(-0.65, 0.65), Vector2.new(0.65, 0.65), Vector2.new(0, 1.7) } do
		Builder.Part(
			site,
			"Log",
			Vector3.new(if offset.Y > 1 then 3.6 else 4, 1.3, 1.3),
			CFrame.new(woodX + offset.X, offset.Y, -4) * CFrame.Angles(0, math.rad(90), 0),
			WOOD,
			Enum.Material.Wood,
			{ health = 30, reward = 3, structural = true, shape = Enum.PartType.Cylinder }
		)
	end

	local seatX = -options.woodSide * 10.4
	if options.bench then
		prop("GardenBench", Vector3.new(1.4, 1.4, 4), Vector3.new(seatX, 0.7, 4), WOOD, Enum.Material.WoodPlanks)
		local backX = seatX + options.woodSide * 0.55
		prop("GardenBenchBack", Vector3.new(0.3, 1.4, 4), Vector3.new(backX, 2.1, 4), WOOD, Enum.Material.WoodPlanks)
	else
		Builder.Barrel(site, "WaterButt", Vector3.new(seatX, 1.6, 4), 2, 3.2, WOOD)
	end
end

return Garden
