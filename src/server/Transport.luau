--!strict
-- What the rail carts and the balloon share: smooth movement of a server-owned assembly, seats and rate limits.
--
-- Why it's smooth: the assembly is unanchored, owned by the server and driven by velocity constraints. Every frame
-- it gets the velocity of the path plus a small correction. The velocity stays continuous across physics substeps,
-- so clients can interpolate the replicated motion, and humanoids standing on it are carried by its true floor
-- velocity. An anchored model moved by script has no velocity, and a rigid position constraint with a target that
-- jumps once a frame moves in bursts.
local Players = game:GetService("Players")

local Transport = {}

local CORRECTION = 10 -- share of the remaining error removed per second
local SNAP_DISTANCE = 12 -- further off the path than this is a glitch, so jump back

export type Glide = { Root: BasePart, Linear: LinearVelocity, Angular: AngularVelocity }

-- The root becomes the root of the assembly, even when characters are welded on through seats
function Transport.NewGlide(root: BasePart): Glide
	root.RootPriority = 127
	local attachment = Instance.new("Attachment")
	attachment.Name = "Glide"
	attachment.Parent = root

	local linear = Instance.new("LinearVelocity")
	linear.Attachment0 = attachment
	linear.RelativeTo = Enum.ActuatorRelativeTo.World
	linear.MaxForce = math.huge
	linear.VectorVelocity = Vector3.zero
	linear.Parent = root

	local angular = Instance.new("AngularVelocity")
	angular.Attachment0 = attachment
	angular.RelativeTo = Enum.ActuatorRelativeTo.World
	angular.MaxTorque = math.huge
	angular.AngularVelocity = Vector3.zero
	angular.Parent = root

	return { Root = root, Linear = linear, Angular = angular }
end

-- Keeps the assembly simulated by the server. Sitting down can hand a seat's assembly to the player, so this is
-- called again whenever someone sits or stands. The assembly must be unanchored and in the workspace.
function Transport.Claim(root: BasePart)
	local ok, err = pcall(function()
		if root:GetNetworkOwnershipAuto() or root:GetNetworkOwner() ~= nil then
			root:SetNetworkOwner(nil)
		end
	end)
	if not ok then
		warn(string.format("[Transport] could not take network ownership: %s", tostring(err)))
	end
end

local function turn(from: CFrame, to: CFrame): Vector3
	local axis, angle = (to.Rotation * from.Rotation:Inverse()):ToAxisAngle()
	return axis * angle
end

-- from is where the root should be now, to is where it should be after dt
function Transport.Steer(glide: Glide, from: CFrame, to: CFrame, dt: number)
	local root = glide.Root
	if (root.Position - from.Position).Magnitude > SNAP_DISTANCE then
		root.CFrame = from
	end
	glide.Linear.VectorVelocity = (to.Position - from.Position) / dt + (from.Position - root.Position) * CORRECTION
	glide.Angular.AngularVelocity = turn(from, to) / dt + turn(root.CFrame, from) * CORRECTION
end

function Transport.Unseat(seat: Seat | VehicleSeat)
	local humanoid = seat.Occupant
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	if humanoid then
		humanoid.Sit = false
	end
end

function Transport.PlayerOf(humanoid: Humanoid?): Player?
	local character = humanoid and humanoid.Parent
	return if character and character:IsA("Model") then Players:GetPlayerFromCharacter(character) else nil
end

-- The living humanoid and root of a player's character
function Transport.Body(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	if not character or not character:IsDescendantOf(workspace) then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not (humanoid.Health > 0) or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return humanoid, root
end

-- A token bucket per player. Call Forget when the player leaves.
function Transport.Limiter(rate: number, burst: number): ((Player) -> boolean, (Player) -> ())
	local buckets: { [Player]: { Tokens: number, Last: number } } = {}
	local function allow(player: Player): boolean
		-- A request can arrive after the player has left; don't recreate their entry
		if not player:IsDescendantOf(Players) then
			return false
		end
		local now = os.clock()
		local bucket = buckets[player]
		if not bucket then
			bucket = { Tokens = burst, Last = now }
			buckets[player] = bucket
		end
		bucket.Tokens = math.min(burst, bucket.Tokens + (now - bucket.Last) * rate)
		bucket.Last = now
		if bucket.Tokens < 1 then
			return false
		end
		bucket.Tokens -= 1
		return true
	end
	return allow, function(player: Player)
		buckets[player] = nil
	end
end

return Transport
