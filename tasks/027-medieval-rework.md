# Task 027: Medieval rework (weapons, money, town, wrecking crew)

**Why:** players found the game lacklustre. The village was 8% buildings, money came too fast to matter, and six of
eight weapons were the same swing with bigger numbers. The owner also wants helpers to hire.

Shared files, already written; read them first: `WeaponData`, `WorkerData`, `Types` (WeaponInfo, WeaponLevel,
WeaponEffect, WeaponStatus, WorkerInfo, PlayerData, AttackSummary.FromWorker), `Constants.Remotes` (`WeaponAction`,
`WeaponEffect`, `WeaponStatus`, `CrewChanged`, `SetCrewResting`; `RequestAttack` is gone), `DestructionEngine`
(`DamageSource.FromWorker`, `DamageSource.Pull` declared but not yet used, `FindWorkTarget`). Don't change shared data or types
except where your part says so; ask the orchestrator (say so in your final message) if something is missing.

Four people work in this tree at once. Touch only your files. The type check and build cover everybody's files, so
ignore errors in files that aren't yours. Don't start Roblox Studio; the orchestrator does the live test. No commits.
Everything must work for several players at once and on phone, gamepad and mouse, and the server decides every outcome.

## E. ECONOMY AND SHOP
Files: `EconomyManager`, `ShopServer`, `ProgressionService`, `LeaderboardService`, `init.server`, `QuestData`, `ShopData`,
`SiegeData`, `VehicleData`, `BalloonData`, `Constants` (not Remotes), `client/UI/*`, `UIController`.

- **Saves start afresh:** new store names and key prefix (v2) for player data and the leaderboard. Never read, write or
  delete the old stores. New fields: `WeaponLevels`, `Crew`, `CrewResting`; `EquippedWeapon` is gone. Loading validates like
  `readVehicleUpgrades`: known ids, whole numbers, clamped, NaN rejected. Unknown weapons are dropped. Starter is
  `WeaponData.StarterId`.
- **EconomyManager API others rely on:** `BuyWeaponUpgrade(player, weaponId, level, price)` and `BuyWorker(player, workerId,
  level, price)`, both atomic with the same statuses as `BuyVehicleUpgrade` (upgrading an unowned weapon is "order");
  `SetCrewResting(player, resting)`; event `CrewUpdated` fired as (player) after any crew change.
- **ShopServer:** categories "Weapon", "WeaponUpgrade" ("war_hammer.3"), "Worker" ("ogre.1"). Every owned weapon is in the
  hotbar: `ShopServer.GiveWeapons(player)` builds all missing tools in `WeaponData.Order` and refreshes changed ones,
  without taking the held weapon out of the player's hand for longer than a moment. Tool attributes: `IsDestructionWeapon`,
  `WeaponId`, `AimMode`, `Level`. Update Level in place after an upgrade. On spawn the hammer is ready to use. Models come from
  `WeaponModels.Build(weapon, skin, level)`. Old weapon game passes are dropped; skins and auras keep theirs.
- **init.server:** create the remotes, `WeaponService.Init()` and `WorkerService.Init()` (new modules by others), use GiveWeapons.
- **ProgressionService:** a `FromWorker` summary pays base dollars times the rebirth bonus and nothing else: no combo, contracts
  or event. Combos cap at 2x.
- **Balance, first pass** (the orchestrator tunes it after measuring): zone bonuses 50 to 150 each; daily 100, 150, 200, 300, 400, 600,
  1000; quest rewards about a third of now; rebirth base stays 1,000,000. Free vehicle weapons must be weaker than the
  starter hammer (50 damage, radius 5.5, 0.65 s): cart and boat gun Power { 25, 40, 60, 90, 130, 190 }; balloon rocks 60, radius 5,
  then 130, 280, 560, 1100, 2000 with radii up to 15. Siege: ram 450, ballista 800, catapult 1400, trebuchet 3000, radii at most
  9, 9, 14, 20, prices a minute 400, 900, 1800, 3500. Skins 5k to 60k, auras 4k to 50k. Balloon MaxHealth and MaxHitDamage scaled to
  suit, so it takes about 12 starter hammer hits' worth of the new top weapons' damage, not one. Cash packs keep their product ids,
  Robux prices and dollar amounts.
- **Store:** weapon cards show price, or level with what the next level changes ("Damage 70 to 100, crack 30 to 36") and an upgrade
  button. New "Crew" tab: each worker's card with hire or upgrade, their damage now and next, and one Rest / Back to work
  button at the top. Seven tabs must fit a phone. Prices in full, as now.

## W. WEAPONS
Files: new `server/WeaponService`, `DestructionEngine`, `WeaponModels`, `CombatController`, `Strikes`, `VFXController`,
`SoundController`, `SoundData`, `WeaponMemory`, new client files such as `WeaponEffects`, `Dragon`, `SiegeEffects` where it
names old weapons.

- Move the attack handling out of `DestructionEngine.ProcessAttack` into `WeaponService`, which owns the rules: the weapon in hand
  is owned, alive, not driving, the reach, facing, line of sight and cooldown checks, NaN rejection and a rate limit. Keep the cooldown
  slack un-bankable (see `VehicleGunService`). `WeaponAction` actions: "Swing", "Slam", "Hook", "Throw", "Detonate", "Dragon".
  Implement `Pull` in the engine. Damage always goes through `DestructionEngine.Strike`; leaving or dying cancels cleanly.
- **War Hammer:** pressing swings at once. Still holding then charges for 1 s when the slam is ready (glow, rising sound, the hammer
  drawn overhead); releasing after a full charge leaps about 14 studs forward and slams. Releasing early does nothing. While the slam
  is recharging, holding keeps swinging, as now. The slam strikes where the player lands, then a glowing crack runs ahead along the ground for
  SlamLength, striking every 6 studs about 0.05 s apart. The leap is client movement; the server checks the landing is reachable
  and the charge time was really held (it hears of the charge starting; add an action for it if needed).
- **Grapple Chain:** the hook flies to the aimed point trailing a visible sagging chain, bites, the chain goes taut and creaks for
  StrainSeconds while bricks at the hook shake and dust falls, then everything in Radius tears out towards the thrower, with a second
  strike at 60% damage 6 studs higher. A miss costs only 1 s.
- **Powder Barrels:** click throws a barrel in an arc; it sticks to what it hits with a sputtering fuse. Detonate with right click, R, L1 or
  an on-screen button: they go off 0.14 s apart in the order placed. The count in hand and placed shows on screen. Barrels vanish when
  their owner leaves or dies, and go off by themselves after 60 s.
- **Dragon Horn:** a horn call, a shadow and a roar, then a large dragon built from parts, wings beating, sweeps along the line breathing fire,
  scorching ground and buildings, and flies off. Target is the ground point aimed at; the line runs on in the direction from caller to target.
  Strikes begin about 2.2 s after the call, 0.12 s apart. This is the showpiece: make it a spectacle for everyone nearby.
- Weapon models: four distinct, good-looking medieval tools; the hammer visibly improves with level (bigger head, bands, spikes, glow at 6);
  skins still colour the main metal.
- Feel: camera shake by distance, impact flash, brief slow-in on the slam, controller-safe. Pool effects; 60 fps with four players using
  these at once is the goal. Reuse existing sound recordings (pitched or layered); no new asset ids unless verified to exist.
- On-screen: a small readiness indicator for slam, chain, barrels and horn, and touch buttons that fit beside the current ones.

## N. WRECKING CREW
Files: new `server/WorkerService`, new client `CrewController` (and helpers), `client/init.client` (one require and Init line).

- Each hired worker of each player in the server finds the nearest standing brick of the village around their employer
  (`FindWorkTarget`), walks there round obstacles, and hits it every Cooldown with `Strike` and `FromWorker = true`, spread out so they
  don't stack on one brick. When the employer is far from the village they work near its square anyway. They never damage anything but
  village structures, never block or push players, and stop while `CrewResting`, strolling behind their employer instead.
- Cost must stay low with 12 players and 5 workers each: no Humanoids or physics on the server. The server holds the state and sends
  changes (walk along these points from this time, work at this point); each client draws, animates and culls them. Path finding is
  limited per second across all workers, with a straight line as the fallback and a target given up after it proves unreachable.
  Newcomers get the current state. `FindWorkTarget` scans many bricks, so call it rarely and never all in one frame.
- Look: blocky medieval characters built from parts, clearly different: straw hat and cudgel, apron and pick, leather apron and sledge, sapper
  with powder pots, a big green ogre. Walk, work and idle animations by CFrame. Name and employer above the head when near. Now and then a
  short speech bubble with a funny family-friendly line. A small "+$12" floats up from a worker for their employer only.
- Quieter hits than a player's: strikes heard only nearby. `EconomyManager.CrewUpdated` and `ProfileLoaded` say when to look again.

## T. TOWN
Files: `VillageGenerator`, `Village/*`, `TerrainGenerator` (streets, paving, pads only), `RailLayout.Paths` where one would hit
a building, `docs/MAP.md`.

- A dense walled market town inside about x -75 to 112, z -34 to 112, round the existing square (0, 0), which keeps the well and the spawn
  at (0, 0.55, 16) facing it. Buildings should cover at least 40% of the land inside the walls that is not the square.
- 30 to 35 houses, mostly terraces with narrow fronts to the street (12 to 16 wide, 16 to 20 deep), two and some three storeys, upper floors
  jettied out over the lane, steep roofs at varied heights and turned gables, exposed timber framing, chimneys, colours varied. The three village
  shops and the general store stay with their signs, on the square or main street. The church moves inside, its tower the tallest thing in town, on or near the square.
  Lanes crooked and 8 to 12 wide, a few alleys of 5 to 6, houses turned a few degrees off the grid so nothing lines up. Small touches: market
  stalls, hanging signs, washing lines, barrels, carts, lamp posts, a small yard or two. No long gaps.
- Stone town wall about 14 high with a walkable or solid top, small towers at the corners, and four gatehouses: east to the castle road at
  (140, 0), south-west or west to the river dock, south towards South Green station (7, 189), north towards Grand Central and
  the farm. The east gate and main street to the square are clear for siege engines 12 wide and 19 high (gate 16 wide).
- The barn, windmill, fields and two or three cottages stay outside. Remove the modern delivery van. Balloon field, railway, stations, siege yard, lake path and dock
  street stay where they are and stay reachable on foot. `RailLayout.Blocks` tells you what to keep clear.
- Every house, wall stretch, tower and gatehouse is its own structure in zone "Village", bricks about 4 studs, floors and foundations never
  destructible (see AGENTS.md), upper floors destructible and supported so a house comes down believably. Ground-floor doors open to a simple room.
- Part budget: the village may use at most 6,500 parts more than now (measure both). At most about 170 a house.
- Prove it by calculation in a script under `tools/`: no two footprints overlap, streets and gates have their clear widths, every door opens onto free ground,
  coverage, and part counts from running the generators offline (Luau is available through lune if installed by rokit; otherwise compute). Write a top-view
  PNG to `build/town-plan.png` and look at it.
