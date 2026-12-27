--!strict
-- The camera while driving or piloting. Roblox follows a VehicleSeat with its own vehicle camera, which ignores the
-- zoom limits, so this follows the driver instead, pushes out far enough to see the vehicle, then leaves zooming
-- free. The old zoom comes back when the driver gets off.
local Players = game:GetService("Players")

local VehicleCamera = {}

local player = Players.LocalPlayer
local token = 0
local saved: { Min: number, Max: number, Distance: number }? = nil

local function setLimits(minimum: number, maximum: number)
	-- Widen first so the minimum never passes the maximum
	player.CameraMaxZoomDistance = math.max(maximum, player.CameraMaxZoomDistance, minimum)
	player.CameraMinZoomDistance = minimum
	player.CameraMaxZoomDistance = maximum
end

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function VehicleCamera.Enter(distance: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	token += 1
	local mine = token
	local before = saved
		or {
			Min = player.CameraMinZoomDistance,
			Max = player.CameraMaxZoomDistance,
			Distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude,
		}
	saved = before
	-- Once the seat has taken the camera
	task.delay(0.15, function()
		local driver = humanoid()
		if mine ~= token or not driver then
			return
		end
		camera.CameraSubject = driver
		task.wait(0.1)
		if mine ~= token then
			return
		end
		setLimits(distance, math.max(before.Max, distance))
		task.wait(0.4)
		if mine == token then
			setLimits(before.Min, before.Max)
		end
	end)
end

function VehicleCamera.Leave()
	local before = saved
	if not before then
		return
	end
	token += 1
	local mine = token
	-- The seat may have been destroyed under the driver
	local camera = workspace.CurrentCamera
	local driver = humanoid()
	if camera and driver then
		camera.CameraSubject = driver
	end
	local distance = math.clamp(before.Distance, before.Min, before.Max)
	setLimits(distance, distance)
	task.delay(0.3, function()
		if mine == token then
			setLimits(before.Min, before.Max)
			saved = nil
		end
	end)
end

return VehicleCamera
