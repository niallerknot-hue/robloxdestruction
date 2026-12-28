--!strict
-- The fall of something dropped from the balloon. The server uses it for the hit and the client for the landing
-- marker, so the two agree.
local Constants = require(script.Parent.Constants)

local DropPath = {}

local STEP_SECONDS = 0.05
local MAX_SECONDS = 5

function DropPath.At(origin: Vector3, velocity: Vector3, t: number): Vector3
	return origin + velocity * t - Vector3.new(0, Constants.Siege.Gravity * t * t / 2, 0)
end

-- Where it lands, how long it takes, and what it struck (nil if it met nothing)
function DropPath.Trace(origin: Vector3, velocity: Vector3, params: RaycastParams): (Vector3, number, RaycastResult?)
	local previous = origin
	local t = 0
	while t < MAX_SECONDS do
		local point = DropPath.At(origin, velocity, t + STEP_SECONDS)
		local offset = point - previous
		local hit = workspace:Raycast(previous, offset, params)
		if hit then
			return hit.Position, t + hit.Distance / math.max(offset.Magnitude, 1e-3) * STEP_SECONDS, hit
		end
		previous = point
		t += STEP_SECONDS
	end
	return previous, t, nil
end

return DropPath
