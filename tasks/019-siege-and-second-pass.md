# 019 and 020: Siege engines and second pass

Opus plans, reviews and integrates. Sonnet implements. Haiku takes screenshots. Read AGENTS.md and the
"Rules for every worker" section of `tasks/016-expansion.md` first; they apply here too.

Finished contracts, don't edit: `src/shared/Constants.luau`, `src/shared/Types.luau`, `src/shared/SiegeData.luau`,
`src/server/init.server.luau`, `src/client/init.client.luau`.

## What the player gets

The store has a Siege tab. Each engine is rented for 2, 5 or 15 minutes with dollars, or 15 minutes with Robux once
the developer products exist. Renting again adds time. Time only runs while
the engine is out in the world. Unused time is kept and saved, so nobody loses paid time by leaving. A rented engine is summoned in front of the player, who sits on it, drives
it slowly with the normal movement controls and fires it. The ram hits what is ahead. The others aim with the mouse.
When time runs out the engine disappears and the player stands up safely with their normal weapon.

## Remotes

| Remote | Kind | Payload |
|---|---|---|
| RentSiege | Function | `(engineId: string, segmentId: string)` returns `{ Success, Message }`. Dollars only |
| SummonSiege | Function | `(engineId: string)` returns `{ Success, Message }`. Places the engine near the player and seats them. Replaces an engine already out |
| DismissSiege | Event, client to server | no arguments |
| FireSiege | Event, client to server | `(target: Vector3)`. Ignored for the ram |
| SiegeLaunched | Event, server to all | `(shot: Types.SiegeShot)`, not sent for the ram |
| SiegeChanged | Event, server to player | `(status: Types.SiegeStatus)` on load, rent, summon, dismiss, expiry, and about every 10 s while time runs |

Impacts use the existing PlayDestructionFX and DamageDealt remotes with the engine id as `weaponId`.
Robux: `PromptProductPurchase` with `DevProductId`; the server grants it in ProcessReceipt.

## Engine model

`SiegeModels.Build(engineId): Model` in `src/server/SiegeModels.luau`. Its attributes are `SiegeEngineId` (string) and
`OwnerUserId` (number, set by SiegeService). The pivot is at ground level in the middle, and the front faces local -Z.
Every part is anchored, `CanCollide`, `CanTouch` and `CanQuery` are false, so an engine can never trap or block anyone.
It contains a `VehicleSeat` named `SiegeSeat` (with the attribute `SiegeSeat = true`), an Attachment named `Muzzle` in a part,
and a Model named `Arm` (the ram's log, bow string, or throwing arm) whose pivot is at its hinge. The client animates `Arm`
locally. While an engine moves, the server moves the whole model, so the client must animate relative to the engine's pivot.

## SERVER (task 019)

Owns `SiegeService.luau`, `SiegeModels.luau`, `DestructionEngine.luau`, `EconomyManager.luau`, `ShopServer.luau`,
`ProgressionService.luau`, `LeaderboardService.luau`, `WeaponModels.luau` in `src/server/`.

1. `DestructionEngine`: split the damage part of `ProcessAttack` into `Strike(player, source, hitPosition)`, where source has Id,
   Damage, Radius and whether to always send FX. Behaviour of normal weapons must not change. `ProcessAttack` must refuse
   a player seated in a seat with the `SiegeSeat` attribute.
2. `EconomyManager`: load, validate, save and sync `SiegeTime`. Drop unknown engine ids, NaN, negatives; clamp to
   `MaxStoredSeconds`. Old saves have no field. The running clock must reach the save on leave, shutdown and autosave
   without a save or a full SyncInventory every second.
3. Renting: check the profile, the ids and the cap before taking money. If the added time would pass the cap, refuse. Rate limit.
4. Robux: `ShopServer.GrantRobuxPurchase` handles siege products through `SaveRobuxPurchase`, adding `RobuxMinutes`. A paid
   grant is never refused or cut by the cap. Products with id 0 must never match. A running clock must not overwrite
   the grant, or the reverse.
5. The clock runs only for the engine that is out in the world. Rented time that isn't being used is kept. Dismissing pauses the clock.
6. Summoning: find ground in front of the player, clear of standing structures and water, trying a few spots. Refuse
   politely if there is none, if the player is dead, or within `SummonCooldown`. One engine per player.
7. Driving: like `World/BoatService.luau`: anchored, moved by the server on Heartbeat. Follow the ground by raycast (terrain, paving
   and bridges count), tilt gently, stop at standing walls, water, steep slopes, other engines and the map edge. Destroyed
   bricks are hidden with CanQuery false, so engines can drive through a breach. Skip all work for engines standing still.
8. Firing: owner seated, alive, time left, cooldown, finite target within MinRange and MaxRange (small slack; beyond
   MaxRange clamp to it). Solve the ballistic arc for `LaunchSpeed` and `Constants.Siege.Gravity`, low arc for the ballista
   and high arc for the others when it exists; if out of reach, use the nearest reachable solution. Step along the arc
   with raycasts to find the first solid hit, fire SiegeLaunched, then `Strike` after the flight time if the player is still there. The
   catapult and trebuchet should lob over walls. The ram strikes just ahead of its head at once.
9. Clean up on death, leave, reset, expiry and dismiss: unseat, destroy the model, keep the normal tool. A shot in flight
   still lands. Warn at `WarnSeconds`.
10. Build four good looking, distinct engines from parts: timber frames, wheels, iron bands, rope, counterweight, the ram's
    roof. 25 to 70 parts each. The trebuchet should be about 22 studs tall, the ram about 14 long.

## CLIENT (task 019)

Owns everything in `src/client/` except `init.client.luau`.

1. `SiegeController.luau` with `Init()`, called from the end of `CombatController.Init()`. While seated in your own engine: normal swings are
   off, a ground ring shows where the shot will land and how wide it is (red when out of range), click, touch button or
   R2 fires, and holding keeps firing at the cooldown. Predict the landing with the same formula. The camera zooms out
   enough to see the engine, and is put back afterwards.
2. Projectiles (bolt, boulder, large stone) fly on every client from SiegeLaunched, with a trail, an arm animation, and an impact
   that scales with the engine. No leaked instances. Give the ram a swing and a thud.
3. Store: a Siege tab, one card per engine with time left, three dollar buttons, the Robux button only when DevProductId > 0,
   and Summon when there is time left. Five tabs must fit a phone in portrait.
4. HUD: while an engine is out, a small panel shows its name, a mm:ss countdown (red under 30 s), a reload bar and Dismiss.
   While rented time is unused and nothing is out, a Siege button opens the Siege tab.
5. Second pass: Daily and Rebirth open the same panel, so scroll to or highlight the right half. Lists that overflow need a
   visible scrollbar. HUD buttons need a little more space on phones in portrait. "Come back later" needs more padding.
   Nights are too dark to see the ground: raise the ambient light while keeping the look.

## WORLD (task 020)

Owns `src/server/World/`, `src/server/Village/`, `VillageGenerator.luau`, `TerrainGenerator.luau`, `BrickWall.luau`, `docs/MAP.md`.

1. Siege Yard: a new area on flat ground beside the castle road below the castle, about 60 by 50 studs, so engines can fire at the
   castle or at practice targets. Timber palisade with wide gates, a workshop with a forge, stacks of
   boulders and bolts, banners, a sign, and three destructible practice walls and a wooden practice tower. It must not
   block the road, and engines about 12 wide must get in and out. A level pad in the terrain if needed.
2. Roads and gates: an engine 10 studs wide must be able to drive from the village to the yard to the castle gate and market.
   Check bridges, lamps, carts and gate widths, and fix what is in the way.
3. The river meets the map rim near (−289, −292) in an abrupt cliff. Make it a natural rocky spring or waterfall.
4. At some cottages, small step pieces sit under windows or walls instead of doors. Find and fix them.
5. Further visual faults from the screenshot tour will be sent by message.

Done means: `scripts/validate.ps1` passes for your files, and you report what you checked, what you couldn't, and any
decision the orchestrator should know about, in under 300 words.
