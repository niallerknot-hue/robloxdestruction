--!strict
export type DestructibleConfig = {
	MaxHealth: number,
	CurrentHealth: number,
	DollarReward: number,
	RespawnTime: number?,
	ParentModel: Model?,
	OriginalCFrame: CFrame?,
	OriginalSize: Vector3?,
	OriginalColor: Color3?,
	OriginalMaterial: Enum.Material?,
	OriginalTransparency: number?,
}

export type WeaponInfo = {
	Id: string,
	Name: string,
	Damage: number,
	Radius: number,
	Cooldown: number,
	PriceDollars: number,
	GamePassId: number?, -- no longer sold in the game; owners of the pass keep the item
	Description: string,
	ModelColor: Color3?,
	HeadMaterial: Enum.Material?,
	AimMode: "Melee" | "Mouse",
}

export type AuraInfo = {
	Id: string,
	Name: string,
	PriceDollars: number,
	GamePassId: number?, -- no longer sold in the game; owners of the pass keep the item
	Color: Color3,
	SecondaryColor: Color3?,
	ParticleType: string,
	Description: string,
}

export type SkinInfo = {
	Id: string,
	Name: string,
	PriceDollars: number,
	GamePassId: number?, -- no longer sold in the game; owners of the pass keep the item
	Color: Color3,
	Material: Enum.Material,
	Description: string,
}

export type QuestKind = "DestroyParts" | "DestroyInZone" | "LevelStructures" | "EarnDollars" | "ReachCombo"

export type QuestState = {
	TemplateId: string,
	Kind: QuestKind,
	Title: string,
	ZoneId: string?,
	Goal: number,
	Progress: number,
	Reward: number,
}

-- One recording of a sound. Times are seconds into the file.
export type SoundVariant = {
	Id: string,
	Start: number, -- the lead-in to skip; for a loop, where the loop region begins
	End: number?, -- where it has faded out; for a loop, where the loop region ends
	Gain: number, -- levels this recording against the others, from its measured peak
}

export type SoundEntry = {
	Variants: { SoundVariant },
	Volume: number,
	PitchMin: number,
	PitchMax: number,
	MaxLength: number, -- seconds before it is faded out. Ignored for loops
	Priority: number, -- a full mixer stops the lowest, oldest voice first
	MaxCopies: number,
	MinInterval: number?, -- between two plays from one source
	Fallback: string?, -- entry to use if none of the variants load
}

-- One entry in the PlayDestructionFX batch
export type DestructionFxEvent = {
	Position: Vector3,
	Color: Color3,
	Material: Enum.Material,
	Count: number, -- broken parts this entry stands for. 0: a part was struck and damaged, and nothing broke
}

-- Fired once per attack that broke at least one part
export type AttackSummary = {
	WeaponId: string,
	Position: Vector3,
	DestroyedCount: number,
	BaseDollars: number,
	Dollars: number, -- after multipliers
	DestroyedByZone: { [string]: number },
	LevelledStructures: { string }, -- names of structures that just passed the regeneration threshold
}

export type EventInfo = {
	Active: boolean,
	ZoneId: string,
	ZoneName: string,
	Multiplier: number,
	EndsAt: number, -- workspace:GetServerTimeNow() timestamp
}

export type PlayerData = {
	Dollars: number,
	EquippedWeapon: string,
	EquippedSkin: string,
	EquippedAura: string,
	OwnedWeapons: { [string]: boolean },
	OwnedSkins: { [string]: boolean },
	OwnedAuras: { [string]: boolean },
	Stats: {
		TotalDestroyed: number,
		TotalEarnings: number,
	},
	ProcessedReceipts: { [string]: boolean }?,
	Rebirths: number,
	Quests: { QuestState },
	Daily: {
		LastClaim: number, -- os.time() of the last claim, 0 if never
		Streak: number,
	},
	ZonesFound: { [string]: boolean },
	SiegeTime: { [string]: number }, -- seconds left per siege engine id
	VehicleUpgrades: { [string]: { [string]: number } }, -- level by vehicle id, then upgrade id; missing is 0
}

export type SiegeSegment = {
	Id: string,
	Label: string,
	Minutes: number,
	PriceFactor: number,
}

export type SiegeEngineInfo = {
	Id: string,
	Name: string,
	Description: string,
	Damage: number,
	Radius: number,
	Cooldown: number,
	MinRange: number,
	MaxRange: number, -- 0 for engines that strike straight ahead
	LaunchSpeed: number,
	DriveSpeed: number,
	TurnRate: number,
	PricePerMinute: number,
}

-- Sent to the player whenever their siege state changes
export type SiegeStatus = {
	ActiveId: string?, -- the engine standing in the world
	Model: Model?,
	Remaining: { [string]: number }, -- seconds left per engine, at ServerTime
	ServerTime: number, -- workspace:GetServerTimeNow()
}

-- Sent to every client for one shot. Position at t is Origin + Velocity * t - (0, Gravity * t^2 / 2, 0)
export type SiegeShot = {
	EngineId: string,
	Model: Model?,
	Origin: Vector3,
	Velocity: Vector3,
	FlightTime: number,
	Impact: Vector3,
}

-- Sent to every client for one shot from a cart or boat gun. The ball flies straight.
export type GunShot = {
	Shooter: number, -- UserId
	Model: Model?, -- the cart or boat
	Origin: Vector3,
	Impact: Vector3,
	FlightTime: number,
	Hit: boolean, -- false when it reached its range in open air
}

export type BalloonDrop = {
	Pilot: number, -- UserId
	Weapon: number, -- index in BalloonData.Weapons
	Origin: Vector3,
	Velocity: Vector3,
	Impact: Vector3,
	FlightTime: number,
}

return {}
