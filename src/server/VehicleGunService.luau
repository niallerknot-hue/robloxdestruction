--!strict
-- Firing the guns on rail carts and rowboats. The server decides who is driving, how often they may fire and what
-- the shot hits. Nothing here yields, so a player's requests can never overlap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local BoatService = require(script.Parent.World.BoatService)
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)
local RailService = require(script.Parent.RailService)
local Transport = require(script.Parent.Transport)

local VehicleGunService = {}

local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
-- How early a shot may arrive, for network jitter. Less than any reload, and it shortens no later one.
local JITTER_SLACK = 0.15

local Gun = VehicleData.Gun

-- When each player's next shot is due
local nextShots: { [Player]: number } = {}

-- The first solid thing along the barrel's line, ignoring the shooter's vehicle and all characters
local function trace(vehicle: Model, origin: Vector3, offset: Vector3): RaycastResult?
	local ignored: { Instance } = { vehicle }
	local debris = workspace:FindFirstChild(DEBRIS_FOLDER)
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
	-- Skips broken (hidden) parts and anything that can be walked through
	params.RespectCanCollide = true
	return workspace:Raycast(origin, offset, params)
end

-- Towards the target, with the barrel dipping no further than it can
local function aim(from: Vector3, target: Vector3, forward: Vector3): Vector3?
	local offset = target - from
	if offset.Magnitude < 0.01 then
		return nil
	end
	local direction = offset.Unit
	local lowest = math.rad(Gun.MaxPitchDown)
	if direction.Y >= -math.sin(lowest) then
		return direction
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(forward.X, 0, forward.Z)
	end
	return flat.Unit * math.cos(lowest) - Vector3.yAxis * math.sin(lowest)
end

local function fire(player: Player, target: unknown)
	-- A request can arrive after the player has left; don't recreate their entry
	if not player:IsDescendantOf(Players) or typeof(target) ~= "Vector3" then
		return
	end
	-- False for NaN and infinities too
	if not (math.abs(target.X) < 1e5 and math.abs(target.Y) < 1e5 and math.abs(target.Z) < 1e5) then
		return
	end
	if not Transport.Body(player) then
		return
	end

	local kind: VehicleData.VehicleId = "Cart"
	local vehicle = RailService.GetDriven(player)
	if not vehicle then
		kind = "Boat"
		vehicle = BoatService.GetDriven(player)
	end
	local data = EconomyManager.GetPlayerData(player)
	if not vehicle or not data then
		return
	end
	local swivel = vehicle:FindFirstChild(Gun.SwivelName)
	local muzzle = swivel and swivel:FindFirstChild(Gun.MuzzleName)
	if not swivel or not swivel:IsA("BasePart") or not muzzle or not muzzle:IsA("Attachment") then
		return
	end

	local now = os.clock()
	local due = nextShots[player] or now
	if now < due - JITTER_SLACK then
		return
	end

	-- The server's swivel never turns, so the muzzle is found along the shot from the swivel's centre
	local pivot = swivel.Position
	local direction = aim(pivot, target, vehicle:GetPivot().LookVector)
	if not direction then
		return
	end
	nextShots[player] = math.max(due, now) + 1 / VehicleData.GetValue(data.VehicleUpgrades, kind, "FireRate")

	local barrel = muzzle.Position.Magnitude
	local origin = pivot + direction * barrel
	-- Traced from the swivel, so a wall the barrel pokes into still stops the shot
	local result = trace(vehicle, pivot, direction * (barrel + Gun.Range))
	local impact = if result then result.Position else origin + direction * Gun.Range
	local flightTime = math.max(0, (impact - pivot).Magnitude - barrel) / Gun.BallSpeed

	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.VehicleGunFired) :: RemoteEvent?
	if remote then
		local shot: Types.GunShot = {
			Shooter = player.UserId,
			Model = vehicle,
			Origin = origin,
			Impact = impact,
			FlightTime = flightTime,
			Hit = result ~= nil,
		}
		remote:FireAllClients(shot)
	end

	if result then
		local damage = VehicleData.GetValue(data.VehicleUpgrades, kind, "Power")
		-- A shot in flight still lands after the vehicle is gone
		task.delay(flightTime, function()
			if player:IsDescendantOf(Players) then
				DestructionEngine.Strike(player, {
					Id = Gun.Id,
					Damage = damage,
					Radius = Gun.Radius,
					AlwaysFx = false,
				}, impact)
			end
		end)
	end
end

function VehicleGunService.Init()
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.FireVehicleGun) :: RemoteEvent?
	if remote then
		remote.OnServerEvent:Connect(fire)
	else
		warn("[VehicleGunService] FireVehicleGun remote is missing")
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		nextShots[player] = nil
	end)
end

return VehicleGunService
