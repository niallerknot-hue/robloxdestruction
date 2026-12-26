# Report 016: Expansion (tasks 009, 010, 011, 015, 016, 017, 018)

**Result:** pass, with the items under "Not tested" open. All five `validate.ps1` gates pass.

Playtested live in Roblox Studio on 2026-12-26, from a local unpublished copy with in-memory saves.
Tests marked * used a copy with 5,000,000 starting dollars and more frequent events.

| Check | Result |
|---|---|
| Map generation | Terrain 3.2 s, village 3,432 parts in 0.14 s, world 4,333 parts in 0.50 s, no script errors |
| Ground height | Village pad 0.00, plateau 35.00 (was 2 studs too high, which buried foundations and the plaza) |
| Sledge Hammer on a cottage | Breaks brick by brick, combo and dollars update |
| Plasma Annihilator on a cottage * | 179 parts to 3 in 5 shots, about 60 FPS |
| Regeneration * | Message at 60%+, all 179 parts back after 35 s |
| 24 plasma shots at the castle * | 323 destroyed, 59 FPS, worst frame 35 ms |
| No weapon held, NaN, wrong type, out of range, behind the player * | Rejected |
| Daily reward, rebirth * | Paid once, second call refused |
| Rowboat * | Driven 66 studs with W held for 4 s |
| Pathfinding on foot * | Castle, keep top, great hall, market, dock, boathouse, watchtower base all reachable from spawn |
| Simulated phone, portrait and landscape * | No overlaps, store scrolls to the last item |

## Not tested

- Robux purchases, and real DataStore saves, session lock and leaderboard (these need the published place).
- More than one player at a time.
- Sounds by ear. IDs were checked as public audio.
- Gamepad and real touch input.
- The final build differs from the starred tests' builds only by the town spawn point, except the starred tests done
  before the polish round (cottage, regeneration, cheating attempts, daily, rebirth, rowboat, phone).

## Notes

- The owner's account owns every game pass it created, so the store shows "Equip" on all paid items for the owner.
- When publishing, shut down all old servers: old code would drop the new save fields.
- After a server crash, a player's data can stay locked for up to about 6 minutes.
