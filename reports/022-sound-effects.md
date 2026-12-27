# Report 022: Sound effects and timing

**Result:** pass on timing and coverage, measured live in Roblox Studio on 2026-12-26 with one player. How it sounds
still needs a person to listen.

| Check | Result |
|---|---|
| Swings that did damage but made no strike sound | 0, with all six melee weapons, on castle stone and a village cottage |
| Sledgehammer strike, from swing to audible | 0.25 s (weapon lands at 0.225 s). It was 0.43 s before the audio was kept in memory |
| Launchers | Impact sound on every shot (4 of 4 each) |
| Ballista and trebuchet | Impact sound within 0.01 s of the projectile landing |
| Chainsaw loop | Starts while held; stops on release and when put away |

Found while testing: Roblox unloads a sound when no copy of it exists, so each play started about 0.3 s late.
`SoundController` now keeps one copy of every sound for the session.

## Not tested

- How it sounds and the balance between layers.
- Other players' sounds (more than one player), phones, ram and catapult sounds, creak while driving, mute during loops,
  loops on death.
- The chainsaws broke everything in reach on the first swing, so many strikes in a row were not measured for them.
- The aiming ring change on tower tops has not been seen live.
