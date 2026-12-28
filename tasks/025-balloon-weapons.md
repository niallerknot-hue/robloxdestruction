# Task 025: Balloon weapons

**Request:** the balloon drops weapons, starting with rocks, then paid upgrades to weapons that do more and more damage.

Shared files, already written: `BalloonData.Weapons`, `VehicleData` (vehicle "Balloon", upgrade "Weapon", optional
`Upgrade.Names`), `DropPath.luau` (new), `Types.BalloonDrop`, `Constants` (two remotes). Workers don't change them; ask.
Task 024 is finished but uncommitted in this same tree. Don't undo any of it.

## Rules both sides follow

- Only the pilot at the helm drops. Rocks are free. Level n of the upgrade unlocks `Weapons[n + 1]`, bought in order.
- `DropBalloonWeapon` (RemoteEvent, client to server): weapon index.
- `BalloonWeaponDropped` (RemoteEvent, server to all): `Types.BalloonDrop`.
- The release point is under the middle of the basket, `DropOffset` above the ground point. The object keeps the balloon's
  velocity and falls along `DropPath`. It stops at anything solid, ignoring the balloon, characters and debris.
- No drop with less than `MinDropHeight` of clear air below the release point.

## SERVER (src/server)

- Dropping, in a new `BalloonWeaponService.luau` or in `BalloonService`, whichever is cleaner. Validate: integer index in
  range (reject NaN, fractions, other types), owned, player alive at the helm, height. Cooldown is that of the weapon last
  dropped, so switching never skips a reload; same jitter slack rule as `VehicleGunService`, which can't be banked.
- Use the server's own speed and rise for the velocity. Broadcast at once, `DestructionEngine.Strike` after `FlightTime`
  if it struck something and the player is still in the game, even if the balloon has gone. `Id` is the weapon's Id.
- Balloon weapons never damage the balloon.
- `ShopServer`: when the upgrade has `Names`, the message names what was unlocked.
- Create both remotes the same way as the others. Check saves accept the new vehicle (`readVehicleUpgrades`).

## CLIENT (src/client)

- **HUD:** the balloon strip gets a red Drop button (held to keep dropping) and a button showing the chosen weapon that
  cycles through owned ones. Up, Down, Drop and weapon stay 44 high and fit a phone; the hint may move to its own thin row.
  The Drop button shows the reload and greys out when too low.
- **Controls:** left mouse on the world, F, or R2 drops; R or L1 changes weapon. Clicking HUD buttons or an open shop never
  drops. Nothing may clash with flying (WASD, E, Q, Space, Y, X, A). Taking the helm selects the best owned weapon, and so
  does buying a new one. Empty the pilot's hands as `VehicleGunController.enter` does. Release everything on leaving.
- **Landing marker:** a ring on the ground, the size of the blast, where a drop would land now, for the pilot only. It uses
  `DropPath` and the balloon's velocity, moves smoothly, lies on the struck surface and hides when too low.
- **Effects:** a new `BalloonWeaponEffects.luau`. Each weapon looks different falling: a handful of rocks, one boulder, a
  banded keg, a burning barrel, an iron bomb with fuse, a large banded bomb. Tumbling, whistle or whoosh, then an
  impact scaled to the blast: stone thud and dust for the first two, explosions growing for the rest. Reuse `SoundData`
  recordings, `VFXController` and the patterns in `SiegeEffects`. Our own drop is shown when the server broadcasts it.
  No double impact sound or effect from `PlayDestructionFX`.
- **Store:** the Vehicles tab shows one balloon card: the weapon owned, the next one, damage from and to, price, or
  "Max level". Title and text use `Names`.
