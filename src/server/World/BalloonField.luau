--!strict
-- The balloon field: a round, flat pad the hot air balloon stands on, with open sky above it
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BalloonData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BalloonData"))
local PartBuilder = require(script.Parent.PartBuilder)
local RailKit = require(script.Parent.RailKit)
local RailLayout = require(script.Parent.RailLayout)

local BalloonField = {}

local FIELD = RailLayout.Balloon
local WOOD = Color3.fromRGB(128, 92, 58)
local RED = Color3.fromRGB(190, 55, 50)
local WHITE = Color3.fromRGB(235, 232, 222)

function BalloonField.Build(parent: Instance)
	local centre = Vector3.new(FIELD.X, 0, FIELD.Z)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	local function disc(name: string, diameter: number, top: number, color: Color3, material: Enum.Material): Part
		local part = PartBuilder.Solid(
			parent,
			name,
			Vector3.new(0.5, diameter, diameter),
			CFrame.new(centre + Vector3.new(0, top - 0.25, 0)) * upright,
			color,
			material
		)
		part.Shape = Enum.PartType.Cylinder
		return part
	end
	local pad = disc("BalloonPad", FIELD.Radius * 2, 0.5, Color3.fromRGB(160, 148, 128), Enum.Material.Cobblestone)
	CollectionService:AddTag(pad, BalloonData.PadTag)
	disc("PadRim", FIELD.Radius * 2 + 2, 0.4, WHITE, Enum.Material.Concrete)

	local s = PartBuilder.Structure(parent, "balloon_field", "Balloon Field", "Village", 0, 45)

	-- A low fence, left open where the paths come in
	local function open(point: Vector3): boolean
		return RailLayout.PathDistance(point.X, point.Z) < RailLayout.PathHalfWidth + 1.5
	end
	local posts = 22
	local function spot(i: number): Vector3
		local angle = i / posts * math.pi * 2
		return centre + Vector3.new(math.cos(angle) * FIELD.Fence, 0, math.sin(angle) * FIELD.Fence)
	end
	for i = 0, posts - 1 do
		local a, b = spot(i), spot(i + 1)
		if not open(a) then
			PartBuilder.Post(s, CFrame.new(a), 2.6, 0.5, WOOD)
			if not open(b) and not open((a + b) / 2) then
				PartBuilder.Piece(
					s,
					"FenceRail",
					Vector3.new(0.25, 0.4, (b - a).Magnitude),
					CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, 2.1, 0),
					WHITE,
					Enum.Material.WoodPlanks,
					"Timber"
				)
			end
		end
	end

	-- The sign, beside the path from the square and facing it
	local sign = CFrame.lookAlong(centre + Vector3.new(9, 0, 17), Vector3.zAxis)
	for _, x in { -3.5, 3.5 } do
		PartBuilder.Post(s, sign * CFrame.new(x, 0, 0), 4, 0.4, WOOD)
	end
	RailKit.Board(s, sign * CFrame.new(0, 5, 0), 9, 2.6, "BALLOON FIELD")

	-- A windsock on a pole, well below the sky the balloon needs
	local pole = CFrame.new(centre + Vector3.new(-19, 0, 9))
	PartBuilder.Post(s, pole, 12, 0.4, Color3.fromRGB(60, 60, 66), Enum.Material.Metal)
	for i, width in { 1.8, 1.4, 1 } do
		PartBuilder.Piece(
			s,
			"Windsock",
			Vector3.new(1.6, width, width),
			pole * CFrame.new(0.2 + (i - 0.5) * 1.6, 11.3 - i * 0.15, 0),
			if i % 2 == 1 then RED else WHITE,
			Enum.Material.Fabric,
			"Timber"
		)
	end
end

return BalloonField
