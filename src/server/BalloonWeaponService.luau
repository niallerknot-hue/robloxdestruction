--!strict
-- What the balloon's pilot drops. The server decides what they own, how often they may drop it and where it lands.
-- Nothing here yields, so a player's requests can never overlap.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local BalloonData = require(Shared:WaitForChild("BalloonData"))
local DropPath = require(Shared:WaitForChild("DropPath"))
local VehicleData = require(Shared:WaitForChild("VehicleData"))
local BalloonService = require(script.Parent.BalloonService)
local DestructionEngine = require(script.Parent.DestructionEngine)
local EconomyManager = require(script.Parent.EconomyManager)
local Transport = require(script.Parent.Transport)

local BalloonWeaponService = {}

local DEBRIS_FOLDER = "DestructionDebris" -- DestructionEngine's folder
-- How early a drop may arrive, for network jitter. Less than any reload, and it shortens no later one.
local JITTER_SLACK = 0.15
local CAST_LIFT = 0.5 -- above the ground point, so the height check never starts inside the ground

-- When each player's next drop is due, set by the reload of what they dropped last
local nextDrops: { [Player]: number } = {}

local function fallParams(balloon: Model): RaycastParams
	local ignored: { Instance } = { balloon }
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
	return params
end

local function drop(player: Player, index: unknown)
	-- A request can arrive after the player has left; don't recreate their entry
	if not player:IsDescendantOf(Players) or type(index) ~= "number" then
		return
	end
	-- NaN and infinities fail the remainder test
	if index % 1 ~= 0 or index < 1 or index > #BalloonData.Weapons then
		return
	end
	if not Transport.Body(player) then
		return
	end
	local balloon, ground, velocity = BalloonService.GetPiloted(player)
	local data = EconomyManager.GetPlayerData(player)
	if not balloon or not data then
		return
	end
	-- The first weapon is free; each upgrade level unlocks the next
	if index > VehicleData.GetLevel(data.VehicleUpgrades, "Balloon", "Weapon") + 1 then
		return
	end

	local now = os.clock()
	local due = nextDrops[player] or now
	if now < due - JITTER_SLACK then
		return
	end

	local origin = ground + Vector3.new(0, BalloonData.DropOffset, 0)
	local params = fallParams(balloon)
	-- Cast from above the release point, which is inside the ground when the balloon has landed
	local top = ground + Vector3.new(0, CAST_LIFT, 0)
	local depth = top.Y - origin.Y + BalloonData.MinDropHeight
	if workspace:Raycast(top, Vector3.new(0, -depth, 0), params) then
		return
	end

	local weapon = BalloonData.Weapons[index]
	nextDrops[player] = math.max(due, now) + weapon.Cooldown
	local impact, flightTime, result = DropPath.Trace(origin, velocity, params)

	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.BalloonWeaponDropped) :: RemoteEvent?
	if remote then
		local dropped: Types.BalloonDrop = {
			Pilot = player.UserId,
			Weapon = index,
			Origin = origin,
			Velocity = velocity,
			Impact = impact,
			FlightTime = flightTime,
		}
		remote:FireAllClients(dropped)
	end

	if result then
		-- Something already falling still lands after the balloon is gone
		task.delay(flightTime, function()
			if player:IsDescendantOf(Players) then
				DestructionEngine.Strike(player, {
					Id = weapon.Id,
					Damage = weapon.Damage,
					Radius = weapon.Radius,
					AlwaysFx = false,
				}, impact)
			end
		end)
	end
end

function BalloonWeaponService.Init()
	local remote = ReplicatedStorage:FindFirstChild(Constants.Remotes.DropBalloonWeapon) :: RemoteEvent?
	if remote then
		remote.OnServerEvent:Connect(drop)
	else
		warn("[BalloonWeaponService] DropBalloonWeapon remote is missing")
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		nextDrops[player] = nil
	end)
end

return BalloonWeaponService
