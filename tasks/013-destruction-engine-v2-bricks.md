# 013: Destruction engine v2, brick walls

**Status:** review

**Goal:** Make walls break the way a real wall does. A wall is a grid of small bricks. A hit chips bricks away, a wall takes several hits to open, and bricks that lose their support fall. Broken bricks shatter into fragments.

**Why this approach:** Roblox doesn't offer a documented way to split a mesh at runtime. EditableMesh can't split geometry, and its replication to clients is unconfirmed. So each wall is built from bricks in code, which gives the same result with supported APIs. The castle and the market town will use the same wall builder.

**What is wrong today** (from the review in the destruction check):
- A wall is one part with 70–200 health, so most walls break in one or two hits.
- Every part in the blast takes the full damage, with no falloff.
- A blast can return at most 120 parts (`OverlapParams.MaxParts = 120`), and the extra parts are dropped without any warning.
- `breakPart` can produce a NaN impulse when the part's centre equals the hit point, and the upward fallback never runs.
- Structure respawn fires only once 75% of a structure's parts are destroyed, so a partly destroyed wall stays broken.

## Files allowed to change

- `src/server/DestructionEngine.luau`
- `src/server/BrickWall.luau` (new)
- `src/shared/Constants.luau`, the new `Destruction` settings only
- `src/server/VillageGenerator.luau`, only to add the test wall
- `docs/MAP.md`, the test wall location only
- `tasks/BOARD.md`
- `tasks/013-destruction-engine-v2-bricks.md`, status line only
- `reports/013-destruction-engine-v2-bricks.md` (new)

Don't change the village walls yet. Task 014 converts them. Don't change the roofs, doors, chimneys, the kit loader or the terrain.

## Work

1. **Brick settings.** Add a `Destruction` table to `Constants.luau` with these values, all named so they can be tuned in one place:
   - `BrickSize = 4` (studs)
   - `BrickHealth = 150`
   - `FalloffMin = 0.25` (fraction of damage at the edge of the blast)
   - `FragmentsPerBrick = 4`, `MaxFragments = 800`
   - `FragmentLifetime = 6` (seconds)
   - `FallingBrickLifetime = 8` (seconds)
   - `MaxBricksPerAttack = 600`
   - `StructureRestoreDelay = 35` (seconds of quiet after the last hit on a structure)
2. **Build walls from bricks.** Create `BrickWall.luau` with `BrickWall.Build(parent, origin, length, height, thickness, color, material, structureId)`. It fills a wall rectangle with bricks of `BrickSize`. Partial bricks fill the ends and the top. Each brick is an anchored part, named `Brick`, with its grid column and row stored as attributes. The function returns the list of bricks.
3. **Brick adjacency and support.** When a structure is registered, find each brick's neighbours. Two bricks are neighbours if they share a face, using a spatial grid, not a loop over every pair. A brick is supported if its bottom sits on the ground, or it touches an `S_` part of the same structure.
4. **Falloff damage.** In `ProcessAttack`, find bricks in the blast with `GetPartBoundsInRadius`. For each brick, damage = `weapon.Damage × f`, where `f` falls from 1 at the centre to `FalloffMin` at the edge of the blast radius. Use the distance from the impact point to the brick's centre. Keep the existing rate limit and distance checks.
5. **Break and fragment.** When a brick's health reaches 0, destroy it and spawn `FragmentsPerBrick` small fragments (half a brick, same colour and material) inside its footprint. Each fragment is unanchored, uses the Debris collision group, and is pushed outward from the impact point. Schedule each fragment with `Debris:AddItem(…, FragmentLifetime)`. If there are more than `MaxFragments`, remove the oldest first.
6. **Structural integrity.** After a brick breaks, check that structure: walk the remaining bricks from the supported ones through the neighbour links. Any brick that isn't reached becomes a falling brick. A falling brick is unanchored, uses the Debris collision group, is no longer destructible, and is removed after `FallingBrickLifetime`. Don't spawn fragments for falling bricks.
7. **Quiet-time restore.** Each structure with broken bricks is restored `StructureRestoreDelay` seconds after its last hit. Restoring means: remove the fragments and falling bricks for that structure, and put every brick back at its original CFrame, anchored, collidable, destructible, with full health.
8. **Keep the existing parts working.** Roofs, doors and chimneys still use the existing single-part path, including the 75% respawn rule. Their damage uses the same falloff.
9. **Fix the known bugs.**
   - Check that the direction vector is not zero before normalising, and use the upward fallback when it is. This fixes the NaN impulse.
   - Raise the blast query limit to `MaxBricksPerAttack`, and warn with `[DestructionEngine] attack hit the brick limit` if it is reached.
10. **Test wall.** In `VillageGenerator.Generate`, build one test wall with `BrickWall.Build` at (−150, 0, −140), length 24, height 12, thickness 1, plaster colour, registered as structure `test_wall`. Add its location to `docs/MAP.md`.

## Acceptance criteria

- [ ] `Constants.luau` has the `Destruction` table, and every value in step 1 is used from there, not hard-coded.
- [ ] `BrickWall.Build` fills the wall rectangle with no gaps and no overlaps. The report gives the brick count for the test wall.
- [ ] Damage falls off with distance from the impact, from 1 at the centre to `FalloffMin` at the edge.
- [ ] A structure's falling bricks are found by a graph walk from its supported bricks.
- [ ] The NaN impulse bug is fixed, and the report explains how.
- [ ] The blast query raises the limit to 600 and warns when the limit is reached.
- [ ] Roofs, doors and chimneys still work.
- [ ] `scripts/validate.ps1` passes all gates.
- [ ] The report gives the expected number of hits to open a hole in the test wall with the sledgehammer, the Spiked Sledge and the Dynamite Launcher. Show the working.

## Studio test checklist (copy into the report)

Press Stop, then Play. The test wall is at (−150, 0, −140), so stand about 10 studs in front of it.

1. One sledgehammer swing at the centre chips a few bricks and throws fragments. The wall still stands.
2. Hit the same spot about five more times. A hole opens. Bricks above the hole that lose support fall to the ground.
3. Fallen bricks land on the ground and stop. They don't block you.
4. Hit the wall's edge. Fewer bricks break than at the centre.
5. Wait 35 seconds after the last hit. The wall is restored.
6. Use the Dynamite Launcher on the wall. A large section goes at once.
7. The Output shows no errors and no `[DestructionEngine] attack hit the brick limit` warnings.
8. Watch the frame rate in Stats (Performance) while fragments fly. Note any stutter.

## Notes

- Don't commit or push. The orchestrator reviews and commits.
- Follow AGENTS.md: `--!strict` on line 1, `task.*` functions only, tabs for indentation.
- Use `Debris:AddItem` for timed cleanup. Don't add a new cleanup loop.
- If you're blocked, finish the parts you can and explain the blocker in the report.

## Round 2 (fixes from the review)

Round 1 is in the working tree. An independent review confirmed the falloff, the attack limit, the NaN guard on the impulse, the restore contents and the test wall position. It also found the defects below. Fix them in this round, and don't change anything else.

Decision: the quiet-time restore waits 35 seconds after the last hit on a structure, not after the last break. Step 7 above says "last brick break". Read it as "last hit" from now on. Update the wording in the spec, and say so in the report.

Files allowed in round 2: the files in round 1, plus `docs/MAP.md` for the test wall line only.

- **R1. Fragments spawn in the wrong place.** `breakBrick` moves the brick to `OriginalCFrame + (0, -500, 0)` before it calls `spawnFragments`, and `spawnFragments` reads the brick's current CFrame. Fragments therefore spawn about 500 studs below the wall. Spawn the fragments from the brick's original position, before the move, or pass `record.OriginalCFrame` in. Studio test: fragments appear inside the broken brick's footprint and fly outward.
- **R2. Fragment bookkeeping leaks.** Remove a fragment from `struct.Fragments` when the FIFO evicts it, and when it is destroyed. Use `Destroying` on the fragment for the second case. Don't keep references to destroyed fragments.
- **R3. The restore timer runs during a fight.** `scheduleQuietTimeRestore` starts one delayed thread per break, so a restore can run while the player is still hitting the wall. Use one timer per structure. Every landed hit on a structure brick pushes the restore back to 35 seconds after that hit, including partial hits. Partial hits don't currently call it.
- **R4. The support test accepts edge and corner contact.** The check for an `S_` part passes when every axis gap is under 0.2, so a brick touching only an edge counts as supported. Use the same face-share rule as `shareFace`: one axis gap under 0.2, and real overlap above 0.2 on the other two axes. Also, the search for `S_` parts scans every descendant of the model. Limit it to the parts registered to this structure, and work out the result once per structure rather than once per brick.
- **R5. Rotated walls lose their links.** The spatial hash pads each brick by `Size / 2 + 0.1` on world axes, so a yawed wall can drop face neighbours. Pad each brick by its bounding radius, `sqrt(Size.X² + Size.Y² + Size.Z²) / 2`, and keep `shareFace` as the final test. Test on a wall rotated 45 degrees. Its bricks must still form one connected group.
- **R6. Ground support is measured from absolute Y.** The test `bottomY <= 0.5` only works for a wall at y = 0. Record the base height passed to `BrickWall.Build` with each structure, and test ground support against that base height. This is needed before any wall is built on the hills or the castle plateau.
- **R7. Integrity work runs once per break.** Mark the structure dirty on each break. After the `ProcessAttack` loop, run the integrity walk once per dirty structure and schedule the restore once. Work out support flags once when the adjacency is built, not per break.
- **R8. The fragment count is hard-coded.** `spawnFragments` has a special case for `FragmentsPerBrick == 4` and a fixed 2×2 offset table. Any other count gives duplicate positions. Generate the offsets for any count `N` from a grid (`cols = ceil(sqrt(N))`, `rows = ceil(N / cols)`), and place each fragment at the centre of its grid cell. Check it with `N = 4` and `N = 6`.
- **R9. Correct the report.** The test wall has **18 bricks** (6 columns by 3 rows at `BrickSize` 4), not 288. Remove the claim of "zero hardcoding" unless R8 is done. Say which numbers are still tuning values in code.
- **R10. Skip the adjacency rebuild on restore** when no geometry changed. This is optional, and only if it's simple.

Round 2 acceptance criteria:

- [ ] R1 to R9 are done, or each one that isn't is explained in the report.
- [ ] The fragments are spawned from the brick's original position, and the report shows the line that does this.
- [ ] The restore timer is one per structure, and any landed hit resets it.
- [ ] The support test uses face sharing, and the `S_` search is limited to this structure.
- [ ] A 45-degree rotated test wall is still one connected group.
- [ ] `scripts/validate.ps1` passes all gates.

Round 2 Studio checklist (add to the report, after the round 1 checklist):

1. After one sledgehammer hit, fragments appear inside the broken brick's footprint and fly outward. None fall below the wall.
2. Hit the wall once every 20 seconds, for two minutes. The wall is never restored while you're hitting it.
3. Wait 35 seconds after the last hit. The wall is restored.
4. Output shows no errors while the fragments are flying.
5. Fragments are removed after about 6 seconds, and the count stays under 800 during a long fight.

## Round 3 (new regeneration rule, and damage you can see)

Round 2 is accepted for the fragments, the falloff, the integrity walk and the spawn position. Testing showed two problems. The wall looks intact after hits, because a damaged brick looks the same until it disappears. A broken wall also doesn't come back after 35 seconds. The owner has decided the wall should stay broken until most of it is gone.

Decision, from the owner: a structure stays broken. It regenerates only when at least **60%** of its parts are destroyed. The 60% value is a tuning value. The owner accepts anything from 50% to 70%.

Files allowed in round 3: the round 1 and round 2 files, plus `docs/MAP.md` for the new rule only.

- **R1. Remove the timed restore.** Remove the quiet-time restore, the `scheduleQuietTimeRestore` timer and `RestoreThread`. A structure is never restored because of time alone.
- **R2. Regeneration threshold.** Add `Destruction.RegenThreshold = 0.6` to `Constants.luau`. For each structure, count its registered parts and the ones currently destroyed (bricks and single parts together). When destroyed ÷ total reaches `RegenThreshold`, schedule a regeneration of the whole structure after `StructureRestoreDelay` seconds (35). If the structure drops below the threshold again before the delay ends, cancel the regeneration. Use one timer per structure.
- **R3. Single parts follow the same rule.** Roofs, doors and chimneys use the same threshold and the same regeneration. The old 75% rule is removed.
- **R4. Damage you can see.** After every hit on a brick, shade its colour toward black in proportion to the damage taken. At full health it keeps its original colour. At 25% health or less, it is 50% darker. Apply the same shading to single parts. Use `Color3:Lerp` and keep the original colour on the record, so restore puts it back.
- **R5. Say what's happening.** When a structure crosses the threshold, print `[DestructionEngine] <name> reached <percent>% destroyed, regenerating in <seconds> s`. When a regeneration runs, print `[DestructionEngine] <name> regenerated`. Use these prints to tune the threshold, and remove them later.
- **R6. Documentation.** Update the rule in `docs/MAP.md` and in the round 3 section of the report. Don't describe the old quiet-time rule as current.

Round 3 acceptance criteria:

- [ ] There is no timed restore below the threshold. Searching the code for `scheduleQuietTimeRestore` finds nothing.
- [ ] `Destruction.RegenThreshold` is in `Constants.luau`, and the code reads it from there.
- [ ] A structure regenerates only when the destroyed fraction reaches the threshold, and the regeneration is cancelled if the fraction drops below it.
- [ ] Each hit shades the brick, and the report gives the shade rule with its line numbers.
- [ ] The two `print` lines from R5 are present.
- [ ] `scripts/validate.ps1` passes all gates.

Round 3 Studio checklist (add to the report):

1. Hit one brick of the test wall. Its colour darkens, and fragments fly from it.
2. Keep hitting the wall for two minutes, but keep under 60% destroyed. The wall stays broken, and no regeneration starts.
3. Break 11 or more of the 18 test bricks. The Output shows the regeneration message. The wall rebuilds 35 seconds later.
4. Leave a part of the wall broken and wait five minutes. It stays broken.
5. Output shows no errors.
