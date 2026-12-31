--!strict
-- Every sound the client plays. Most are from the Pro Sound Effects library on Roblox; the ids, start offsets,
-- fade points, loop regions and peaks were measured in Studio on 2026-12-26 (tasks/022-sound-effects.md).
-- An entry's Volume sets its layer: strikes loudest, then breaks and collapse, then whooshes, then money.
local Types = require(script.Parent.Types)

type Variant = Types.SoundVariant

local REFERENCE_PEAK = 300 -- recordings are levelled to this measured loudness

local function clip(id: number, start: number, peak: number, finish: number?): Variant
	return {
		Id = "rbxassetid://" .. tostring(id),
		Start = start,
		End = finish,
		Gain = REFERENCE_PEAK / peak,
	}
end

local STONE_HIT = {
	clip(9113225476, 0.05, 701, 0.7),
	clip(9113225486, 0.07, 862, 0.7),
	clip(9113225186, 0.09, 629, 0.51),
	clip(9118617342, 0.09, 826, 0.58),
}
local DIRT_HIT = {
	clip(9118616114, 0.06, 166, 0.12),
	clip(9118616398, 0.03, 203, 0.1),
	clip(9118616650, 0.06, 135, 0.12),
	clip(9118616704, 0.15, 297, 0.22),
}
local WOOD_HIT = {
	clip(9126267420, 0, 164, 0.19),
	clip(9120885468, 0, 263, 0.26),
	clip(9113225986, 0.07, 469, 0.72),
	clip(9113225734, 0.09, 349, 0.36),
	clip(9120888980, 0, 293, 0.12),
}
local METAL_HIT = {
	clip(9119072660, 0, 699, 0.3),
	clip(9119072674, 0, 427, 0.34),
	clip(9125672726, 0, 240, 0.23),
	clip(9116673678, 0.01, 844, 0.68),
}
local GLASS_BREAK = {
	clip(124695435769496, 0.02, 606, 1.09),
	clip(9114592102, 0.71, 173, 1.24),
	clip(9114592103, 0.6, 194, 1.28),
}
local WOOD_BREAK = {
	clip(9120801707, 0.17, 295, 0.47),
	clip(9120826936, 0.06, 528, 0.94),
	clip(9120801590, 0.02, 447, 0.77),
}
local STONE_BREAK = {
	clip(9118693444, 0.4, 667, 2.03),
	clip(9118588165, 0.09, 240, 0.94),
	clip(9118587494, 0.2, 216, 0.83),
	clip(9118608146, 0, 100, 0.26),
}
local COLLAPSE = {
	clip(9120479801, 0.02, 539, 3.29),
	clip(9118657617, 0.23, 155, 2.92),
	clip(9118657619, 0.32, 134, 3.12),
}
local COLLAPSE_TIMBER = table.clone(COLLAPSE)
table.insert(COLLAPSE_TIMBER, clip(9120828393, 0.17, 424, 2.09))
local WHOOSH_HEAVY = {
	clip(9120728815, 0.08, 304, 0.23),
	clip(9120728883, 0.1, 313, 0.23),
	clip(9120729007, 0.08, 245, 0.23),
	clip(9120742716, 0.04, 378, 0.34),
}
local DYNAMITE_FIRE = { clip(9116973607, 0, 265, 0.79), clip(9116973611, 0, 269, 0.62) }
local CATAPULT_FIRE = { clip(17283613561, 0, 311, 1.15) }
local BOULDER_IMPACT = {
	clip(9118584349, 0, 273, 0.79),
	clip(9118585250, 0, 261, 2.56),
	clip(9118584627, 0, 181, 1.36),
}
-- The explosion file was not measured for loudness
local EXPLOSION: { Variant } = { { Id = "rbxasset://sounds/impact_explosion_03.mp3", Start = 0.05, Gain = 1 } }

local function plain(id: number): { Variant }
	return { { Id = "rbxassetid://" .. tostring(id), Start = 0, Gain = 1 } }
end

-- Volume, pitch range, maximum length, priority and maximum copies
local function entry(
	variants: { Variant },
	volume: number,
	pitchMin: number,
	pitchMax: number,
	maxLength: number,
	priority: number,
	maxCopies: number
): Types.SoundEntry
	return {
		Variants = variants,
		Volume = volume,
		PitchMin = pitchMin,
		PitchMax = pitchMax,
		MaxLength = maxLength,
		Priority = priority,
		MaxCopies = maxCopies,
	}
end

local SoundData: { [string]: Types.SoundEntry } = {
	-- The weapon landing on something
	StrikeWood = entry(WOOD_HIT, 0.95, 0.94, 1.08, 1, 80, 6),
	StrikeStone = entry(STONE_HIT, 0.95, 0.94, 1.08, 1, 80, 6),
	StrikeGlass = entry(GLASS_BREAK, 0.7, 1.1, 1.25, 0.5, 80, 4),
	StrikeMetal = entry(METAL_HIT, 0.85, 0.92, 1.08, 0.8, 80, 4),
	StrikeSoft = entry(DIRT_HIT, 0.7, 0.92, 1.08, 0.5, 70, 3), -- dull thud on ground

	-- Layered over the strike when parts break
	BreakWood = entry(WOOD_BREAK, 0.6, 0.9, 1.05, 1.5, 55, 4),
	BreakStone = entry(STONE_BREAK, 0.6, 0.9, 1.05, 2.2, 55, 4),
	BreakGlass = entry(GLASS_BREAK, 0.6, 0.92, 1.04, 1.8, 55, 4),
	BreakMetal = entry(METAL_HIT, 0.55, 0.68, 0.8, 1.4, 55, 4),
	Collapse = entry(COLLAPSE, 0.65, 0.9, 1.05, 3.5, 65, 2),
	CollapseTimber = entry(COLLAPSE_TIMBER, 0.65, 0.9, 1.05, 3.5, 65, 2),

	-- Weapons
	SwingSledge = entry(WHOOSH_HEAVY, 0.35, 0.95, 1.05, 0.5, 40, 3),
	SwingDemolisher = entry(WHOOSH_HEAVY, 0.45, 0.72, 0.8, 0.6, 40, 3),
	FireDynamite = entry(DYNAMITE_FIRE, 0.6, 0.95, 1.05, 1, 60, 4),
	Explosion = entry(EXPLOSION, 0.85, 0.9, 1.05, 2.5, 75, 4),

	-- War Hammer: the charge rises in pitch, then a bell says it is ready
	ChargeLoop = entry({ clip(9119462937, 0.5, 82, 17.5) }, 0.7, 1, 1, 0, 90, 1),
	ChargeReady = entry({ clip(9113584861, 0.02, 306, 1.09) }, 0.3, 1.7, 1.75, 0.6, 70, 1),
	SlamBoom = entry(BOULDER_IMPACT, 1.2, 0.7, 0.8, 2.5, 85, 4),
	CrackBurst = entry(STONE_HIT, 0.8, 0.6, 0.75, 0.7, 60, 4),

	-- Grapple Chain
	ChainThrow = entry(WHOOSH_HEAVY, 0.55, 1.15, 1.3, 0.5, 50, 3),
	ChainBite = entry(METAL_HIT, 0.9, 0.7, 0.8, 0.7, 70, 3),
	ChainCreakLoop = entry({ clip(9126282474, 0.5, 214, 4.8) }, 0.6, 1.3, 1.3, 0, 70, 1),
	ChainTear = entry(STONE_BREAK, 1.1, 0.65, 0.75, 2.5, 75, 3),

	-- Powder Barrels
	BarrelStick = entry({ clip(9116675967, 0.02, 229, 0.21) }, 0.8, 0.7, 0.8, 0.5, 50, 4),
	FuseLoop = entry({ clip(9114428740, 0.6, 176, 2.4) }, 0.2, 2.4, 2.4, 0, 30, 1),

	-- Dragon Horn. The horn is the station whistle far below its pitch; the roar is a chainsaw and a burner, slowed.
	HornCall = entry({ clip(9119628064, 0.27, 79, 3.69) }, 1.3, 0.42, 0.43, 3.5, 190, 3),
	HornFanfare = entry(plain(72113358333237), 0.5, 0.55, 0.55, 3, 180, 2),
	DragonGrowl = entry({ clip(9113764695, 0.3, 29, 1.7) }, 1.3, 0.3, 0.33, 2.2, 190, 4),
	DragonRoar = entry({ clip(9114554766, 0.8, 495, 4.08) }, 1.6, 0.45, 0.5, 3, 190, 4),
	DragonFireLoop = entry({ clip(9114428740, 0.6, 176, 2.4) }, 1.3, 0.65, 0.65, 0, 150, 1),
	DragonWing = entry(WHOOSH_HEAVY, 0.9, 0.35, 0.42, 1, 100, 4),
	FireImpact = entry(EXPLOSION, 0.7, 0.55, 0.7, 1.6, 90, 4),

	-- Siege engines. The ballista is its two recordings over a quiet catapult release.
	SiegeReleaseBallista = entry({ clip(9114001369, 0.03, 164, 0.13) }, 0.6, 0.95, 1.05, 0.4, 60, 3),
	SiegeReleaseBallistaString = entry({ clip(9114001863, 0.03, 173, 0.21) }, 0.6, 0.95, 1.05, 0.4, 60, 3),
	SiegeReleaseCatapult = entry(CATAPULT_FIRE, 0.8, 0.95, 1.05, 1.4, 60, 3),
	SiegeReleaseTrebuchet = entry(CATAPULT_FIRE, 0.95, 0.7, 0.78, 1.8, 60, 3),
	SiegeWhoosh = entry(WHOOSH_HEAVY, 0.4, 0.45, 0.55, 1, 45, 3),
	SiegeImpactBolt = entry({ clip(9113998001, 0.03, 213, 0.1) }, 0.9, 0.9, 1.05, 0.4, 78, 4),
	SiegeImpactStone = entry(BOULDER_IMPACT, 0.95, 0.9, 1.05, 2.8, 78, 4),
	SiegeCreakLoop = entry({ clip(9126282474, 0.5, 214, 4.8) }, 0.12, 1, 1, 0, 20, 1),
	RamThud = entry(WOOD_HIT, 1.1, 0.55, 0.65, 1.3, 80, 3),

	-- Railway and balloon (tasks/023-railway-and-balloon.md)
	RailRollLoop = entry({ clip(9125741937, 1, 161, 8.8) }, 0.45, 1, 1, 0, 30, 1),
	RailWindLoop = entry({ clip(9119462937, 0.5, 82, 17.5) }, 0.18, 1, 1, 0, 25, 1),
	RailBrake = entry({ clip(9116799448, 4.2, 126, 4.93) }, 0.25, 0.95, 1.05, 0.8, 45, 2),
	StationBell = entry(
		{ clip(9113584861, 0.02, 306, 1.09), clip(9113584742, 0.04, 269, 1.49) },
		0.6,
		1,
		1,
		1.6,
		50,
		2
	),
	StationWhistle = entry({ clip(9119628064, 0.27, 79, 3.69) }, 0.6, 1, 1, 3.5, 60, 1),
	CartPlaced = entry({ clip(9116675967, 0.02, 229, 0.21) }, 0.7, 0.95, 1.05, 0.4, 60, 3),
	CartPlacedClank = entry({ clip(9125669515, 0, 222, 0.17) }, 0.7, 0.95, 1.05, 0.4, 60, 3),
	BurnerLoop = entry({ clip(9114428740, 0.6, 176, 2.4) }, 0.5, 1, 1, 0, 30, 1),
	BalloonWindLoop = entry({ clip(9119462937, 0.5, 82, 17.5) }, 0.18, 1, 1, 0, 20, 1),
	BalloonHit = entry({ clip(9113716572, 0.1, 454, 0.28) }, 0.95, 0.9, 1.05, 0.5, 70, 3),
	BalloonHitSnap = entry({ clip(9113263647, 0, 524, 0.17) }, 0.3, 0.9, 1.1, 0.4, 60, 3),
	-- All at once when it blows up, the boom a moment later. The loudest thing in the game, heard across the map.
	BalloonExplode = entry({ clip(9126102254, 0, 709, 4.74) }, 2.6, 1, 1, 5, 200, 2),
	BalloonExplodeBoom = entry({ clip(9114361755, 0, 670, 3.26) }, 2.2, 1, 1, 3.5, 200, 2),
	BalloonExplodeTear = entry({ clip(9113716572, 0.1, 454, 0.28) }, 2, 0.6, 0.7, 0.8, 200, 2),
	BalloonBurning = entry({ clip(9114554766, 0.8, 495, 4.08) }, 0.5, 0.95, 1.05, 3.5, 60, 2),

	-- Money and menus
	Cash = entry({ clip(9113849651, 0.02, 254, 0.6) }, 0.15, 0.97, 1.03, 1, 20, 1),
	Fanfare = entry(plain(72113358333237), 0.6, 1, 1, 4, 35, 1),
	Click = entry(plain(88442833509532), 0.4, 0.95, 1.05, 0.5, 30, 2),

	-- Background loops
	Ambience = entry(plain(9112832297), 0.2, 1, 1, 0, 100, 1),
	Water = entry(plain(9119647236), 0.3, 1, 1, 0, 100, 1),
	Music = entry(plain(80388954716054), 0.15, 1, 1, 0, 100, 1),
}

SoundData.Cash.MinInterval = 0.9
SoundData.BalloonHit.MinInterval = 0.25
SoundData.BalloonHitSnap.MinInterval = 0.25

-- What to use instead if none of an entry's own recordings load
local FALLBACKS: { [string]: string } = {
	StrikeWood = "StrikeStone",
	StrikeStone = "StrikeWood",
	StrikeGlass = "StrikeStone",
	StrikeMetal = "StrikeStone",
	StrikeSoft = "StrikeWood",
	BreakWood = "StrikeWood",
	BreakStone = "StrikeStone",
	BreakGlass = "StrikeGlass",
	BreakMetal = "StrikeMetal",
	Collapse = "BreakStone",
	CollapseTimber = "BreakWood",
	FireDynamite = "SwingDemolisher",
	SlamBoom = "Explosion",
	FireImpact = "Explosion",
	DragonRoar = "Collapse",
	DragonGrowl = "DragonRoar",
	SiegeReleaseTrebuchet = "SwingDemolisher",
	SiegeReleaseCatapult = "SwingDemolisher",
	SiegeImpactStone = "Explosion",
	SiegeImpactBolt = "StrikeWood",
	RamThud = "StrikeStone",
}
for name, fallback in FALLBACKS do
	SoundData[name].Fallback = fallback
end

return SoundData
