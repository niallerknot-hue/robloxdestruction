# Report 025: Balloon weapons

The balloon's pilot drops rocks for free and can buy five stronger weapons, in order, with dollars.

**Server:** `BalloonWeaponService` (new), `BalloonService.GetPiloted`, balloon weapons never hurt the balloon.
**Client:** `BalloonWeaponController` and `BalloonWeaponEffects` (new), balloon strip, shop card. After the first flight the
camera was tilted down and lowered, as the landing ring was off the screen, and the ring now leads the balloon to make up
for lag.
**Shared:** `BalloonData.Weapons`, `VehicleData` (Balloon), `DropPath` (new).

## Checked live, one player, 2026-12-27

- `validate.ps1`: all gates pass.
- No drops while landed, bad or unowned weapon indexes ignored, spamming gives one drop a second for rocks.
- Purchases: out of order, repeated and unknown levels refused; bought from the shop by a real click while flying.
- Real input: E, W, S, D, F, R, Space, world click, held Drop button, weapon button. Shop clicks drop nothing.
- Ring to impact: 0 studs hovering, up to 1.5 at full speed, about 6 while speeding up in a turn.
- Same spot over a cottage, bricks lost nearby: rocks 13, boulder 10, keg 17, fire 17, iron 53, thunder 65. Each followed the
  last, so the later ones had less left to hit.
- 60 fps median, 54 for the slowest 1%.
- Leaving with Space, or losing the balloon in the air, removes the ring, view and keys, and the hammer comes back.

## Not tested

More than one player, phones, gamepads, sounds by ear, upgrades surviving a real save and rejoin, very high flight (the ring
may sit behind the strip until the pilot tilts the camera).
