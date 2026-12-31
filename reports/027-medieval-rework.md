# Report 027: Medieval rework

**Result:** pass, with the gaps listed under "Not tested"

## What was built

- **Weapons:** War Hammer (free; hold to charge a leaping slam), Grapple Chain, Powder Barrels and Dragon Horn, six
  levels each. `WeaponService` decides every hit; `WeaponEffects`, `Dragon` and `WeaponHUD` draw them.
- **Town:** walled, four gates, 35 houses, four shops and a church (`Village/TownPlan`, `TownHouse`, `Walls`, `Details`).
- **Wrecking crew:** five helpers, five levels each (`WorkerService`, `CrewController`, `CrewRig`, `WorkerData`).
- **Money:** `Constants.Destruction.RewardScale` 0.3 and `WorkerRewardScale` 0.25 multiply all pay for destruction.
- **Saves:** new v2 stores, so everyone starts again. The v1 stores are not touched.

## Measured in Studio (one player, a script that jumps from wall to wall without pausing)

| Player | Player $/min | Crew $/min |
|---|---|---|
| Level 1 hammer only | 435 and 595 (two runs) | none |
| Every weapon at level 6, full crew at level 5 | 8,445 | 898 |

- Runs were 25 to 30 seconds. A person will earn less than the script. Quests and discovery bonuses are extra.
- All weapon levels cost $1,734,750 and the whole crew $809,900. Ten hours or so to buy it all is an estimate.
- Frame rate: median 60, slowest 1% of frames 37 to 45, worst single frame 20 to 23.
- Village 7,741 parts, up from 3,628. World 9,940.

## Found and fixed while testing

- The arm never moved in weapon motions: newer avatars use `AnimationConstraint` joints, and only `Motor6D` was handled.
- The hammer tipped sideways instead of forwards.
- The charge glow whited out nearby walls.
- Pay was far too high: $4,084 a minute with a level 3 hammer alone.

## Validation

- `scripts/validate.ps1`: all gates passed. `tools/town_check.py`: 0 problems (needs `luau` on PATH or in `LUAU`).
- Seen live: all four weapons, crew following and working, a weapon upgrade bought by clicking, crew hired through the
  shop's remote, a battering ram driven from outside the east gate to the square.

## Not tested

- More than one player, phones, gamepads (L1 for barrels may clash with switching tools), sounds by ear.
- Saving and rejoining with the new stores.
- The other three siege engines in the streets.
- Other players do not see the charge pose, and late joiners do not see barrels already placed.

## Studio steps needed

none

## Open questions

- `marketing/` images and the store text show the old village and weapons.
