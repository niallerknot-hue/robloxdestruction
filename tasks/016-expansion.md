# 016: Expansion (covers tasks 009, 010, 011, 015, 016, 017, 018)

**Orchestrator:** Opus plans, reviews and integrates. Sonnet agents implement. Read AGENTS.md first.

## Rules for every worker

- Edit only the files your section owns. Other workers are editing the rest of the repo right now.
- `src/shared/Constants.luau` and `src/shared/Types.luau` are finished contracts. Read them. Don't edit them.
  If you need another tuning number, put a named local constant at the top of your own module and report it.
- `src/server/init.server.luau` and `src/client/init.client.luau` are wired up by the orchestrator. Export `Init()` or `Generate()`.
- `--!strict` on line 1. Tabs. 120 columns. The server is authoritative. Disconnect connections you no longer need.
- Don't commit, push, stash, reset or check out anything. Don't touch Roblox Studio.
- To check your work, put rokit on the PATH (`$env:Path = "$env:USERPROFILE\.rokit\bin;" + $env:Path`), then run
  `stylua <your files>`, `selene <your files>` and `scripts/validate.ps1`. Errors in files you don't own may be
  another worker's half-finished work. Ignore them, but your own files must be clean.
- Nothing you write has been run in Roblox. Say what you checked and how. Never call something tested if it wasn't.

## Contracts

### DestructionEngine (owner: ENGINE)

- `RegisterStructure(id, name, respawnTime?, baseHeight?, zoneId?)`. `zoneId` is an `Id` from `Constants.Zones`, default `"Village"`.
- `RegisterDestructiblePart(part, health?, reward?, structureId?)`. A part is structural ("IsBrick") if it's named
  `Brick`, or has a `GridColumn` attribute, or has the attribute `Structural = true`. Structural parts fall when they lose
  every path of touching structural parts back to the ground or to an `S_` part. Other parts only break when hit.
- `AddRoot(instance)`: every folder that holds destructible parts must be added once. Attacks only search these roots.
- `SetRewardModifier(fn: (player: Player, summary: Types.AttackSummary) -> number)`: returns the final dollars.
- `DestructionEngine.AttackResolved`: an RBXScriptSignal, fired as `(player, summary: Types.AttackSummary)` after paying.

### BrickWall (owner: ENGINE)

```luau
export type Opening = { MinX: number, MaxX: number, MinY: number, MaxY: number }
export type Options = {
	BrickSize: number?,   -- default Constants.Destruction.BrickSize
	Type: string?,        -- key of Constants.BrickTypes, sets health and reward. Default "Plaster"
	Openings: { Opening }?, -- doors and windows, wall-local: X from -length/2 to length/2, Y from 0 to height
	Grounded: boolean?,   -- default true. False for upper storeys: no ground support and base height left alone
}
BrickWall.Build(parent, origin, length, height, thickness, color, material, structureId?, options?): { BasePart }
	-- origin is the bottom centre of the wall. Length runs along local X, thickness along local Z.
BrickWall.BuildPanel(parent, centre: CFrame, size: Vector3, color, material, structureId?, options?): { BasePart }
	-- splits any box into bricks along its two longest axes. For roofs, floors, sloped slabs. Never grounded.
```

### WeaponModels (owner: CLIENT, called by PROGRESSION)

`WeaponModels.Build(weapon: Types.WeaponInfo, skin: Types.SkinInfo): Tool` in `src/server/WeaponModels.luau`. Returns an
unparented Tool with a `Handle`, welded parts and a correct `Grip`. ShopServer sets the name and attributes and parents it.

### SoundData (owner: orchestrator)

`src/shared/SoundData.luau` returns `{ [string]: { Id: string, Volume: number } }`. Keys: `WoodHit`, `StoneHit`, `GlassBreak`,
`MetalHit`, `Explosion`, `Swing`, `Cash`, `Fanfare`, `Click`, `Ambience`, `Water`, `Music`. Any key can be missing, so
check for nil and play nothing.

### Remotes (created by the orchestrator in init.server.luau)

| Remote | Kind | Payload |
|---|---|---|
| PlayDestructionFX | Event, server to all | `(events: { Types.DestructionFxEvent }, hitPosition: Vector3, weaponId: string)`, once per attack |
| DamageDealt | Event, server to attacker | `(position, amount, isKill)`, at most two per attack: total dollars, and total damage if nothing broke |
| ComboChanged | Event, server to player | `(hits: number, multiplier: number, windowSeconds: number)`, hits 0 when it ends |
| EventChanged | Event, server to all, and to a player on join | `(info: Types.EventInfo)` |
| NotifyMessage | Event, server to player | `(message: string, kind: "info" \| "success" \| "error")` |
| RequestRebirth, ClaimDaily | Function | no arguments, returns `{ Success: boolean, Message: string }` |
| SyncInventory | Event, server to player | the full `Types.PlayerData`, including Rebirths, Quests, Daily and ZonesFound |

## ENGINE (task 016)

Owns `src/server/DestructionEngine.luau`, `src/server/BrickWall.luau`, `src/server/KitLoader.luau`. The map grows from about
500 destructible parts to about 7,000, so per-attack cost matters.

1. Implement the contracts above.
2. Structural links. Axis-aligned bricks link on face contact, as now, and also when they overlap each other. Bricks at an
   angle to each other (a pitched roof on a wall) link when their oriented boxes, grown by `LooseContactTolerance`, intersect
   (separating axis test, all 15 axes, guard near-zero cross products). An intact building must never drop a brick when
   something else in it breaks. Size the spatial grid cells sensibly for bricks up to 8 studs.
3. Attack query: `OverlapParams` including the roots only, not the full tag list. Fragments and falling debris go in one
   `DestructionDebris` folder in workspace, so they never use up `MaxParts`.
4. Pay once per attack through `EconomyManager.RecordDestruction(player, count, dollars)` (PROGRESSION adds it; it does one
   client sync). Bricks that collapse pay the attacker `CollapseRewardFraction` of their reward.
5. One `PlayDestructionFX` per attack, with up to `MaxFxEventsPerAttack` entries. Cluster nearby parts and use `Count`.
6. At most `MaxFragmentsPerAttack` fragments per attack. Broken bricks past the cap just vanish.
7. Bricks that fall are hidden and anchored after `FallingBrickLifetime`, not destroyed, so meshes and attributes survive
   regeneration. Keep a fallback that rebuilds a part lost some other way (fell out of the world).
   A pending hide or fade must not hide a part that has regenerated since.
8. Regeneration keeps the 60% rule and the 35 s delay. If a living player's root is inside the structure's bounds, wait
   `RegenBlockedRetryDelay` and try again. Restore `RegenBatchSize` parts per frame. Attacks during a restore must not corrupt it.
9. Mouse weapons: maximum distance is `Combat.LauncherReach + Combat.LauncherServerSlack`. Keep the NaN, type, cooldown and
   melee cone checks.
10. `LevelledStructures` lists a structure once per life, when it first passes the threshold.

## VILLAGE (task 015)

Owns `src/server/VillageGenerator.luau`.

- Replace the single-slab walls and roofs of the cottages, shops, church and farm barn with `BrickWall.Build` and
  `BuildPanel`. Real door and window openings. Walls meet at corners without z-fighting. Pitched roofs touch the wall tops,
  with gable ends filled. Corner posts and beams get `Structural = true`, or are split if they're longer than 8 studs.
- Foundations and floors stay solid (`createGround`). Use `BrickTypes` that match the material.
- Buildings should be nice to look at: framed windows with glass, doors, timber framing, a chimney, and some interior
  furniture (table, bed, shelves, barrels). Vary cottage wall and roof colours by building.
- Village budget: at most 3,500 parts. Remove the test wall and its footprint.
- Keep positions, structure ids and footprints. Don't build on x > 128 between z −12 and 12, or between z 100 and 120:
  the castle road and the lake path leave the village there. Stop trees blocking those strips too.
- Pass zone `"Village"`. Call `DestructionEngine.AddRoot(villageFolder)`.

## WORLD (tasks 009, 010, 011)

Owns `src/server/TerrainGenerator.luau`, `docs/MAP.md` and the new folder `src/server/World/`:
`PartBuilder`, `Castle`, `MarketTown`, `Waterfront`, `Hills`, `Countryside`, `BoatService`, and `init.luau` exporting
`Generate()` (builds all areas in one `ExpandedWorld` folder, calls `AddRoot`, prints part counts per area) .

- **Terrain.** Move the castle plateau to centre (460, −60), flat radius 120, outer radius 160, top y = 35 exactly flat
  (no ground noise on it). Map bounds become x −300 to 640. Export `TerrainGenerator.GetHeight(x, z)` (ground height).
  Roads painted in terrain: castle road from (140, 0) to (250, −30) to (345, −60), rising at a steady walkable grade
  (20° at most) onto the plateau, 16 wide, with blended banks. Lake path from (140, 110) to the boathouse. Don't fill the river.
  Keep the river, lake, hills and village pad as they are.
- **Castle** (zone Castle): centre (495, −85), curtain wall about 100 × 90, walls 20 high and 4 thick with battlements, four
  corner towers, a gatehouse on the west side at x = 445 with an open passage at least 12 wide, a large keep of about
  40 × 32 × 44 with floors and working stairs, a great hall with throne and banners, a chapel or stables, a courtyard well.
  Use `CastleStone` bricks of 5 to 8 studs. Split it into several structures (each wall side, tower, keep, gatehouse), so each
  regenerates on its own. At most 2,400 parts.
- **Market town** (zone Market): market square about (405, −5) with a market cross and 10 or more coloured stalls with goods,
  8 or more timber-framed houses (two storeys with jetties) including the area about (400, −110), a guildhall, lanterns, carts.
  Everything on the plateau stays within 114 studs of (460, −60). Keep the road from (345, −60) to the castle gate at
  (445, −85) clear, 14 wide. At most 1,800 parts.
- **Waterfront**: dock on the river's east bank at about (−258, 60) (zone Dock) with pier, crates, crane, fishing shack; boathouse on
  the lake shore at about (372, 165) (zone Lake) with a pier; arched bridges at about (205, 130) and (310, 130). Bridge decks
  are never destructible, parapets are. Four rowboats (two per site) driven with a `VehicleSeat`: float at the water surface
  (y = −2), steer with throttle and turn, can't be flung, and return to their mooring after 60 s empty and away from it.
  At most 700 parts.
- **Hills** (zone Hills): a watchtower near the top of (250, −200), a ruined abbey, a stone circle. At most 500 parts.
- **Countryside**: about 110 trees (oak, pine, birch), rocks, hedges and flowers on open land, seeded `Random.new(1066)`, clear
  of roads, water, buildings, the plateau and the village pad. In groups of about 10 per structure. At most 700 parts.
- Walkable surfaces are never destructible. Every building stands on ground from `GetHeight`: no floating, no burying.
- Write a small Python script in your scratchpad, or work it out by hand, to check: road grade, plateau containment, no
  overlap between footprints, road clearance. Put the results in your reply. Update docs/MAP.md.

## PROGRESSION (task 017)

Owns `src/server/EconomyManager.luau`, `src/server/ShopServer.luau`, and new `src/server/ProgressionService.luau`,
`src/server/LeaderboardService.luau`, `src/shared/QuestData.luau`.

1. EconomyManager: the new `PlayerData` fields in defaults, load (validate every loaded field's type; old saves must load) and
   deep copy. `RecordDestruction(player, count, dollars)` with one sync. Autosave every `Autosave.IntervalSeconds`, spread out,
   skipping unchanged profiles. BindToClose saves in parallel and never saves a player twice at once. An older save must never
   overwrite a newer one, a Robux purchase save included (one queue per player). Unloaded profiles never save.
2. Combo: a hit is an attack that breaks 1 or more parts. Multiplier is `1 + BonusPerHit * (hits - 1)`, up to the maximum. It ends after the window.
3. Reward = base × combo × (1 + Rebirths × BonusPerRebirth) × event multiplier. The event applies only to dollars from the event's
   zone, using `DestroyedByZone` as the share. Register it with `SetRewardModifier`.
4. Contracts: `Quests.ActiveCount` active at a time from at least 15 templates in QuestData that cover every kind and zone, with goals and
   rewards that scale with Rebirths. No two active with the same template. Completing one pays out, notifies and replaces it.
5. Rebirth: costs `BaseCost * CostGrowth ^ Rebirths` dollars, sets Dollars to 0, adds 1. Weapons, skins and auras are kept, because some were bought with Robux.
6. Daily reward: per `Constants.Daily`, server time, with streaks. Guard against double claims.
7. Zones: check positions once a second. The first visit to each zone pays `Bonus` and notifies.
8. Events: every `IntervalSeconds` a random zone pays `Multiplier` for `DurationSeconds`. Tell players who join midway.
9. LeaderboardService: `Init()` builds a board at CFrame (−10, 0, −27) facing +Z (the town square) with a SurfaceGui: top 10 by total
   destroyed, from an OrderedDataStore, refreshed every 120 s, pcall with a clear fallback text. Not destructible.
10. ShopServer: use `WeaponModels.Build`, set the `AimMode` attribute, check argument types on every remote, rate limit purchases,
    equips and `CheckGamePass`. Keep the receipt logic's guarantees exactly.

## CLIENT (task 018)

Owns everything in `src/client/` except `init.client.luau`, plus `src/server/WeaponModels.luau`.

1. Split UIController into small modules in `src/client/UI/` (theme and component helpers, HUD, Store, Contracts, Rebirth and Daily,
   Toasts). Keep `UIController.Init()`. One card builder instead of three copies. Weapons sorted by price, scrolling that reaches the last
   item (`AutomaticCanvasSize`), active tab highlighted, close with Escape or B. Keep both the dollar and Robux buying flows.
2. HUD: dollars with counting animation, combo meter with a draining timer, contract tracker with progress bars, event banner with countdown,
   zone name banner on entering a zone, rebirth and daily buttons. The style: dark oak, parchment and brass, medieval but clean. Works on
   phones (touch targets 44 px or more, safe areas, scales with the viewport), and with a gamepad.
3. VFX: read the batched FX event. Dust and chips by material, a big explosion for `Mouse` weapons with light, shockwave and distance-scaled camera shake,
   a projectile tracer from the tool to the impact. Pool emitters. Shake must not drift the camera.
4. CombatController: mouse weapons reach `Combat.LauncherReach`, aiming with a camera ray that ignores the player's own character. Works on touch.
   Hold to keep swinging. Smooth swing. Don't let an unequip mid-swing error or leave the Grip wrong.
5. SoundController from SoundData, with pitch variation and distance rolloff, a limit on simultaneous sounds, and a mute button.
6. AmbienceController: Atmosphere, Bloom, ColorCorrection, SunRays, clouds, and a day and night cycle of 14 minutes worked out from
   `workspace:GetServerTimeNow()`, mostly daytime. Lanterns named with "Lantern" glow at night if that's cheap.
7. WeaponModels: a distinct, recognisable model for each of the 8 weapons, built from parts, with the skin colouring the head or accents.
