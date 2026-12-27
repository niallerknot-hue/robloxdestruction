# Task 021: Great castle with courtyards and walls

**Request:** "expand the world, I want a castle with courtyards and castle walls."

Castle Greywall today is one cramped 96 x 84 ward. Extend the map east and turn it into a large castle: three courtyards
in a row plus a walled garden, behind tall walls that players can walk along.

## Terrain (`TerrainGenerator`)

- `MAP_MAX_X` 640 -> 860.
- The plateau stays as it is on the west (circle at (460, -60)), joined with a flat box x 460..770, z -185..20 at y = 35.
  Use one distance function (the smaller of the two) for height, slope material and `IsOpenLand`, so they always agree.
  Same 40 stud slope. Nothing west of x 440 may change height: road, market, hills, lake.
- Update `PAVED`. The ring outside the walls stays grass.

## Layout (all gates centred on z = -85, so the keep is visible in a line through every gate)

| Part | Bounds (x; z) | Contents |
|---|---|---|
| Lower Court | 447..543; -127..-43 | Existing walls, gatehouse, hall, chapel, stables, well. The keep moves out; the freed space is open yard with a little dressing |
| Grand Court | 543..655; -165..-5 | Large open cobbled parade ground with a central fountain or statue beside the axis, barracks, armoury with forge, kitchens and bakehouse, market-style awnings, training yard |
| King's Court | 655..760; -125..-5 | Keep, rebuilt larger, facing west at about (718, -85); royal lodgings; steps, banners, braziers |
| Garden Court | 655..760; -165..-125 | Cloister-style arcade, hedges, trees, flower beds, small pool. Reached from the King's Court and by a postern from the Grand Court |

- Outer curtain wall around the Grand, King's and Garden Courts: 26 high, 6 thick, battlements, buttresses, arrow slits.
  Towers at every corner and roughly every 55 studs. The two big eastern corner towers are the tallest after the keep.
- Middle gatehouse at x 543 and inner gatehouse at x 655: 16 wide, at least 18 clear height, each with its own look.
- **Wall walks:** at least 4 wide, reached by stone stairs from each court, continuous between towers (pass through or
  around them). No jumping needed anywhere on the circuit of the new walls. Add stairs up to the Lower Court walls as well.
- Every building has a door and an interior a player can enter.
- A 12 wide siege engine can drive from the castle road through all gates to the keep door, and can turn round in the
  Grand and King's Courts.

## Rules

- Same conventions as now: `PartBuilder`, `CastleStone`, walkable floors and stairs solid and non-destructible, everything
  else breakable. Wall segments, towers, gatehouses and buildings are separate structures so each regenerates by itself.
- Existing structure ids stay the same where the structure still exists. New ids start with `castle_`.
- New parts at most 4,000, whole world under 9,000. Prefer fewer, larger pieces out of reach and small bricks where
  players hit. Lights: no more than 24 new ones, shadows off.
- `Castle.luau` is already over 700 lines: put the new parts in their own modules and share helpers, don't copy them.
- `Constants.Zones` Castle bounds cover the whole castle. Check anything else that assumed the old size.
- No overlapping coplanar faces (flicker), floating parts, or blocked doors, stairs and gates.
- Update `docs/MAP.md`. All gates of `scripts/validate.ps1` pass.
