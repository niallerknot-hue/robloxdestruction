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
	PriceRobux: number?,
	GamePassId: number?,
	Description: string,
	ModelColor: Color3?,
	HeadMaterial: Enum.Material?,
	AimMode: "Melee" | "Mouse",
}

export type AuraInfo = {
	Id: string,
	Name: string,
	PriceDollars: number,
	PriceRobux: number?,
	GamePassId: number?,
	Color: Color3,
	SecondaryColor: Color3?,
	ParticleType: string,
	Description: string,
}

export type SkinInfo = {
	Id: string,
	Name: string,
	PriceDollars: number,
	PriceRobux: number?,
	GamePassId: number?,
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

-- One entry in the PlayDestructionFX batch
export type DestructionFxEvent = {
	Position: Vector3,
	Color: Color3,
	Material: Enum.Material,
	Count: number, -- how many broken parts this entry stands for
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
}

return {}
