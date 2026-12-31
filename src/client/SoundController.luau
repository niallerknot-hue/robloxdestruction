--!strict
-- Plays the entries in SoundData: preloading, variants, voice limits by priority, loops and mute.
local ContentProvider = game:GetService("ContentProvider")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SoundData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundData"))
local Types = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Types"))

local MAX_VOICES = 24
local DEFAULT_MIN_INTERVAL = 0.05
local FADE_SECONDS = 0.15
local LOOP_FADE_SECONDS = 0.25
local ROLLOFF_MIN = 28
local ROLLOFF_MAX = 420
local OWN_PRIORITY = 100 -- added for the player's own strikes, so they are the last to be stopped
-- Entries heard from much further than the rest: where they start to fade, and where they are gone
local FAR_ROLLOFF: { [string]: NumberRange } = {
	BalloonExplode = NumberRange.new(150, 3000),
	BalloonExplodeBoom = NumberRange.new(150, 3000),
	BalloonExplodeTear = NumberRange.new(150, 3000),
	HornCall = NumberRange.new(120, 1500),
	HornFanfare = NumberRange.new(120, 1500),
	DragonGrowl = NumberRange.new(90, 1200),
	DragonRoar = NumberRange.new(90, 1200),
	DragonWing = NumberRange.new(50, 600),
}

export type PlayOptions = {
	Volume: number?, -- scales the entry's volume
	Pitch: number?, -- scales the entry's pitch
	Source: string?, -- who made it, for the repeat limit
	Strike: boolean?, -- a strike is never dropped
	Own: boolean?,
	Parent: BasePart?, -- play from this part, following it
}

export type NameStats = { Requested: number, Played: number, Dropped: number }
export type Stats = { Requested: number, Played: number, Dropped: number, ByName: { [string]: NameStats } }

type Voice = { Sound: Sound, Holder: Instance, Name: string, Priority: number, Started: number }

local SoundController = {}

local group: SoundGroup? = nil
local muted = false
local voices: { Voice } = {}
local lastPlayed: { [string]: number } = {} -- by name and source
local lastVariant: { [string]: Types.SoundVariant } = {}
local failed: { [string]: boolean } = {} -- asset ids that did not load
local loops: { [string]: { Sound: Sound, Name: string, Volume: number } } = {} -- by key
local stats: Stats = { Requested = 0, Played = 0, Dropped = 0, ByName = {} }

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

-- Counting is off unless workspace has the attribute SoundDebug. The totals are then also written, as JSON, to the
-- SoundStats attribute of SoundService.GameSounds, where a test outside this script can read them.
local function count(name: string, field: "Requested" | "Played" | "Dropped")
	if workspace:GetAttribute("SoundDebug") ~= true then
		return
	end
	local entry = stats.ByName[name]
	if not entry then
		entry = { Requested = 0, Played = 0, Dropped = 0 }
		stats.ByName[name] = entry
	end
	local named = entry :: any
	local totals = stats :: any
	named[field] += 1
	totals[field] += 1
	soundGroup():SetAttribute("SoundStats", HttpService:JSONEncode(stats))
end

function SoundController.GetStats(): Stats
	return stats
end

-- A variant that loaded, not the one used last time. Falls back to another entry if none did.
local function chooseVariant(name: string): Types.SoundVariant?
	local current: string? = name
	local tried: { [string]: boolean } = {}
	while current and not tried[current] do
		tried[current] = true
		local info: Types.SoundEntry? = SoundData[current]
		if not info then
			return nil
		end
		local usable: { Types.SoundVariant } = {}
		for _, variant in info.Variants do
			if not failed[variant.Id] then
				table.insert(usable, variant)
			end
		end
		if #usable > 0 then
			local last = lastVariant[name]
			local previous = if #usable > 1 and last then table.find(usable, last) else nil
			if previous then
				table.remove(usable, previous)
			end
			local chosen = usable[math.random(#usable)]
			lastVariant[name] = chosen
			return chosen
		end
		current = info.Fallback
	end
	return nil
end

local function release(voice: Voice)
	local index = table.find(voices, voice)
	if index then
		table.remove(voices, index)
		voice.Holder:Destroy()
	end
end

-- The least important, then oldest, voice (only those of one name if given), and how many matched
local function weakest(name: string?): (Voice?, number)
	local found: Voice? = nil
	local matching = 0
	for _, voice in voices do
		if name and voice.Name ~= name then
			continue
		end
		matching += 1
		if
			not found
			or voice.Priority < found.Priority
			or (voice.Priority == found.Priority and voice.Started < found.Started)
		then
			found = voice
		end
	end
	return found, matching
end

-- Frees a voice for a new sound if the limits are reached. False means the new sound has to be dropped.
local function makeRoom(name: string, info: Types.SoundEntry, priority: number, strike: boolean): boolean
	-- Voices whose part was destroyed under them never end
	for index = #voices, 1, -1 do
		if not voices[index].Holder.Parent then
			table.remove(voices, index)
		end
	end
	local victim, copies = weakest(name)
	if victim and copies >= info.MaxCopies then
		if not strike and victim.Priority > priority then
			return false
		end
		release(victim)
	end
	if #voices >= MAX_VOICES then
		local quietest = weakest(nil)
		if quietest then
			if not strike and quietest.Priority > priority then
				return false
			end
			release(quietest)
		end
	end
	return true
end

local function newSound(name: string, variant: Types.SoundVariant): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = variant.Id
	sound.SoundGroup = soundGroup()
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	local far = FAR_ROLLOFF[name]
	sound.RollOffMinDistance = if far then far.Min else ROLLOFF_MIN
	sound.RollOffMaxDistance = if far then far.Max else ROLLOFF_MAX
	return sound
end

-- Plays and skips the leading silence, again once loaded in case the first seek was ignored
local function start(sound: Sound, offset: number)
	sound:Play()
	if offset > 0 then
		sound.TimePosition = offset
		if not sound.IsLoaded then
			sound.Loaded:Once(function()
				sound.TimePosition = offset
			end)
		end
	end
end

-- With a position (or a part) the sound is heard from there and fades with distance
function SoundController.Play(name: string, position: Vector3?, options: PlayOptions?)
	local info = SoundData[name]
	if not info then
		return
	end
	count(name, "Requested")
	local settings: PlayOptions = options or {}
	local strike = settings.Strike == true
	local own = settings.Own == true
	local now = os.clock()
	local repeatKey = name .. "/" .. (settings.Source or "")
	local interval = info.MinInterval or DEFAULT_MIN_INTERVAL
	local repeated = not (strike and own) and now - (lastPlayed[repeatKey] or 0) < interval
	if muted or repeated then
		count(name, "Dropped")
		return
	end
	local priority = info.Priority + (if strike and own then OWN_PRIORITY else 0)
	local variant = chooseVariant(name)
	if not variant or not makeRoom(name, info, priority, strike) then
		count(name, "Dropped")
		return
	end
	lastPlayed[repeatKey] = now

	local sound = newSound(name, variant)
	sound.Volume = info.Volume * variant.Gain * (settings.Volume or 1)
	local pitch = info.PitchMin + math.random() * (info.PitchMax - info.PitchMin)
	sound.PlaybackSpeed = pitch * (settings.Pitch or 1)
	-- Faded out where the recording has died away, or at the entry's limit
	local length = info.MaxLength
	if variant.End then
		-- The short tail covers the time a sound takes to start
		length = math.min(length, (variant.End - variant.Start) / sound.PlaybackSpeed + 0.08)
	end
	local fade = math.min(FADE_SECONDS, length * 0.3)

	local holder: Instance = sound
	local parent = settings.Parent
	if parent then
		sound.Parent = parent
	elseif position then
		local attachment = Instance.new("Attachment")
		attachment.Position = position -- Terrain sits at the origin, so this is a world position
		attachment.Parent = workspace.Terrain
		sound.Parent = attachment
		holder = attachment
	else
		sound.Parent = soundGroup()
	end

	local voice: Voice = { Sound = sound, Holder = holder, Name = name, Priority = priority, Started = now }
	table.insert(voices, voice)
	sound.Ended:Once(function()
		release(voice)
	end)
	task.delay(length - fade, function()
		if sound.Parent and sound.IsPlaying then
			TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
		end
		task.delay(fade, release, voice)
	end)
	start(sound, variant.Start)
	count(name, "Played")
end

function SoundController.StopLoop(key: string)
	local loop = loops[key]
	if not loop then
		return
	end
	loops[key] = nil
	local sound = loop.Sound
	TweenService:Create(sound, TweenInfo.new(LOOP_FADE_SECONDS), { Volume = 0 }):Play()
	task.delay(LOOP_FADE_SECONDS, function()
		sound:Destroy()
	end)
end

-- A looping sound under a key of the caller's choosing, following parent if given. Calling again keeps it running.
function SoundController.StartLoop(key: string, name: string, parent: BasePart?)
	local holder: Instance = parent or soundGroup()
	local existing = loops[key]
	if existing then
		if existing.Name == name and existing.Sound.Parent == holder then
			return
		end
		SoundController.StopLoop(key)
	end
	local info = SoundData[name]
	local variant = info and chooseVariant(name)
	if not info or not variant then
		return
	end
	local sound = newSound(name, variant)
	sound.Looped = true
	sound.Volume = info.Volume * variant.Gain
	sound.PlaybackSpeed = info.PitchMin
	sound.Parent = holder
	loops[key] = { Sound = sound, Name = name, Volume = sound.Volume }
	if variant.End then
		local region = NumberRange.new(variant.Start, variant.End)
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = region
		sound.LoopRegion = region
		sound:Play()
	else
		start(sound, variant.Start)
	end
end

-- Volume and pitch of a running loop, as shares of its entry's
function SoundController.SetLoopLevel(key: string, level: number, pitch: number?)
	local loop = loops[key]
	if loop then
		loop.Sound.Volume = loop.Volume * level
		loop.Sound.PlaybackSpeed = SoundData[loop.Name].PitchMin * (pitch or 1)
	end
end

-- Starts (or re-levels) a background loop. Level 0 pauses it.
function SoundController.SetLoop(name: string, level: number)
	local loop = loops[name]
	if not loop then
		SoundController.StartLoop(name, name)
		loop = loops[name]
		if not loop then
			return
		end
	end
	local sound = loop.Sound
	sound.Volume = loop.Volume * level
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

-- One copy of every sound stays alive for the whole session. Without it Roblox unloads the audio between plays, and
-- each play then starts about 0.3 seconds late (measured).
local function preload()
	local cache = Instance.new("Folder")
	cache.Name = "SoundCache"
	cache.Parent = SoundService
	local sounds: { Instance } = {}
	local seen: { [string]: boolean } = {}
	for name, info in SoundData do
		for _, variant in info.Variants do
			if not seen[variant.Id] then
				seen[variant.Id] = true
				local sound = newSound(name, variant)
				sound.Parent = cache
				table.insert(sounds, sound)
			end
		end
	end
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(sounds, function(id: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				failed[id] = true
				warn("[Sound] could not load " .. id)
			end
		end)
	end)
	if not ok then
		warn("[Sound] preload failed: " .. tostring(err))
	end
end

function SoundController.Init()
	task.spawn(preload)
	SoundController.SetLoop("Music", 1)
	SoundController.SetLoop("Ambience", 1)
end

return SoundController
