--!strict
-- Sounds used by the client. A missing key plays nothing. Asset IDs were checked as public audio on 2026-12-26.
local SoundData: { [string]: { Id: string, Volume: number } } = {
	WoodHit = { Id = "rbxassetid://9126242477", Volume = 0.6 },
	StoneHit = { Id = "rbxassetid://9125402735", Volume = 0.5 },
	GlassBreak = { Id = "rbxassetid://124695435769496", Volume = 0.5 },
	MetalHit = { Id = "rbxassetid://9119072660", Volume = 0.5 },
	Explosion = { Id = "rbxasset://sounds/impact_explosion_03.mp3", Volume = 0.8 },
	Swing = { Id = "rbxassetid://12222200", Volume = 0.5 },
	Cash = { Id = "rbxassetid://113730061669739", Volume = 0.35 },
	Fanfare = { Id = "rbxassetid://72113358333237", Volume = 0.6 },
	Click = { Id = "rbxassetid://88442833509532", Volume = 0.4 },
	Ambience = { Id = "rbxassetid://9112832297", Volume = 0.2 },
	Water = { Id = "rbxassetid://9119647236", Volume = 0.3 },
	Music = { Id = "rbxassetid://80388954716054", Volume = 0.15 },
}

return SoundData
