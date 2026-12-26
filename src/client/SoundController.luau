--!strict
-- Plays the sounds listed in SoundData. A missing key plays nothing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundData"))

local MAX_VOICES = 16
local MIN_REPEAT_SECONDS = 0.05
local MAX_VOICE_SECONDS = 6
local ROLLOFF_MIN = 20
local ROLLOFF_MAX = 260

local SoundController = {}

local group: SoundGroup? = nil
local muted = false
local voices = 0
local lastPlayed: { [string]: number } = {}
local loops: { [string]: Sound } = {}

local function soundGroup(): SoundGroup
	if group then
		return group
	end
	local created = Instance.new("SoundGroup")
	created.Name = "GameSounds"
	created.Volume = if muted then 0 else 1
	created.Parent = SoundService
	group = created
	return created
end

local function createSound(name: string, volumeScale: number): Sound?
	local info = SoundData[name]
	if not info then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = info.Id
	sound.Volume = info.Volume * volumeScale
	sound.SoundGroup = soundGroup()
	return sound
end

-- With a position the sound is heard from that point and fades with distance
function SoundController.Play(name: string, position: Vector3?, volumeScale: number?)
	local now = os.clock()
	if muted or voices >= MAX_VOICES or now - (lastPlayed[name] or 0) < MIN_REPEAT_SECONDS then
		return
	end
	local sound = createSound(name, volumeScale or 1)
	if not sound then
		return
	end
	lastPlayed[name] = now
	sound.PlaybackSpeed = 0.9 + math.random() * 0.2

	local holder: Instance = sound
	if position then
		local attachment = Instance.new("Attachment")
		attachment.Position = position -- Terrain sits at the origin, so this is a world position
		attachment.Parent = workspace.Terrain
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = ROLLOFF_MIN
		sound.RollOffMaxDistance = ROLLOFF_MAX
		sound.Parent = attachment
		holder = attachment
	else
		sound.Parent = soundGroup()
	end

	voices += 1
	local finished = false
	local function finish()
		if not finished then
			finished = true
			voices -= 1
			holder:Destroy()
		end
	end
	sound.Ended:Once(finish)
	task.delay(MAX_VOICE_SECONDS, finish)
	sound:Play()
end

-- Starts (or re-levels) a looping sound. Level 0 pauses it.
function SoundController.SetLoop(name: string, level: number)
	local sound = loops[name]
	if not sound then
		local created = createSound(name, 1)
		if not created then
			return
		end
		created.Looped = true
		created.Parent = soundGroup()
		loops[name] = created
		sound = created
	end
	sound.Volume = SoundData[name].Volume * level
	if level <= 0 then
		if sound.IsPlaying then
			sound:Pause()
		end
	elseif not sound.IsPlaying then
		if sound.TimePosition > 0 then
			sound:Resume()
		else
			sound:Play()
		end
	end
end

function SoundController.SetMuted(value: boolean)
	muted = value
	soundGroup().Volume = if value then 0 else 1
end

function SoundController.IsMuted(): boolean
	return muted
end

function SoundController.Init()
	SoundController.SetLoop("Music", 1)
	SoundController.SetLoop("Ambience", 1)
end

return SoundController
