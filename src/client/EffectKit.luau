--!strict
-- Shared by the weapon effects: inert parts, a pool for them, and one frame step for everything that moves.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type Pool = { Take: () -> Part, Give: (Part) -> () }

local EffectKit = {}

local folder: Folder? = nil
local jobs: { (now: number) -> boolean } = {}
local stepper: RBXScriptConnection? = nil

function EffectKit.Folder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "WeaponEffects"
	created.Parent = workspace
	folder = created
	return created
end

-- Seen only: nothing collides with it, hits it or aims at it
function EffectKit.Inert(part: BasePart, size: Vector3, color: Color3, material: Enum.Material)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

function EffectKit.Part(size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	if shape then
		part.Shape = shape
	end
	EffectKit.Inert(part, size, color, material)
	return part
end

-- Parts that are used over and over. Past `limit` kept spare, the extra ones are destroyed on return.
function EffectKit.Pool(limit: number, create: () -> Part): Pool
	local free: { Part } = {}
	return {
		Take = function(): Part
			local part = table.remove(free) or create()
			part.Parent = EffectKit.Folder()
			return part
		end,
		Give = function(part: Part)
			if #free < limit then
				part.Parent = nil
				table.insert(free, part)
			else
				part:Destroy()
			end
		end,
	}
end

local function step()
	local now = workspace:GetServerTimeNow()
	for index = #jobs, 1, -1 do
		local ok, done = pcall(jobs[index], now)
		if not ok then
			warn("[EffectKit] " .. tostring(done))
		end
		if not ok or done then
			table.remove(jobs, index)
		end
	end
	if #jobs == 0 and stepper then
		stepper:Disconnect()
		stepper = nil
	end
end

-- Calls `job` every frame with the server's time until it returns true
function EffectKit.Run(job: (now: number) -> boolean)
	table.insert(jobs, job)
	if not stepper then
		stepper = RunService.RenderStepped:Connect(step)
	end
end

-- The height of whatever solid thing lies under a point, ignoring effects, debris and characters
function EffectKit.Ground(point: Vector3, above: number): number
	local ignored: { Instance } = { EffectKit.Folder() }
	local debris = workspace:FindFirstChild("DestructionDebris")
	if debris then
		table.insert(ignored, debris)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local from = point + Vector3.new(0, above, 0)
	local result = workspace:Raycast(from, Vector3.new(0, -(above + 30), 0), params)
	return if result then result.Position.Y else point.Y
end

return EffectKit
