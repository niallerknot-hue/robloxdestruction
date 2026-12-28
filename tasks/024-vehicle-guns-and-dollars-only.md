# Task 024: Dollars only, vehicle guns and upgrades

**Request:** Robux buys only in-game dollars. Siege engines cost dollars and are priced high. Rail carts and rowboats get a
gun mount that fires low damage projectiles, and players can buy upgrades for both vehicles at a higher dollar cost.

Shared files, already written: `VehicleData.luau` (new), and changes to `SiegeData`, `WeaponData`, `ShopData`, `Types`
(`VehicleUpgrades`, `GunShot`) and `Constants` (`FireVehicleGun`, `VehicleGunFired`). Workers don't change them; ask.

## Rules both sides follow

- The driver fires: the owner in a cart's driver seat, or whoever is at a boat's helm. Passengers don't.
- `FireVehicleGun` (RemoteEvent, client to server): the world point aimed at (Vector3).
- `VehicleGunFired` (RemoteEvent, server to all): `Types.GunShot`.
- `BuyItem("VehicleUpgrade", VehicleData.ItemId(vehicle, upgrade, nextLevel))` returns `{ Success, Message }`.
- Levels reach the client in `PlayerData.VehicleUpgrades` through `SyncInventory`.
- Hand weapons can't be used at a boat's helm, the same as in a cart.

## SERVER (src/server)

- **Robux:** remove the siege product grant, and the in-game pass purchase flow (`PromptGamePassPurchaseFinished`,
  `ConfirmGamePass`, the `CheckGamePass` handler) and anything left unused. Keep `SyncGamePasses`/`GrantGamePass` on load,
  so owners of an old pass keep their item. Cash packs are untouched.
- **Saves:** `VehicleUpgrades` in defaults, load (reject unknown ids, non-integers, NaN; clamp 0..MaxLevel), sync and save.
  Old saves load as level 0. A rebirth treats it as it treats owned weapons.
- **Purchase:** only the next level, charged atomically, never two for one double press.
- **Models:** a small swivel gun: iron barrel, brass bands, timber or iron post. On the cart's front, clear of the lamp and
  driver; on the boat's bow. `SwivelName` part with `MuzzleName` attachment, turned by clients, so it hangs on a Weld
  or Motor6D whose Part1 is the swivel. No collision; can't change how the cart or boat moves.
- **Firing** (new `VehicleGunService.luau`): checks the seat, finite target, cooldown from the player's fire rate with small
  network slack that can't be banked into extra shots. Direction from the real muzzle to the target, pitch limited. Ray to
  `Range`, ignoring the shooter's vehicle and everyone aboard; it stops at anything solid, and at the balloon.
  Broadcast at once, then `DestructionEngine.Strike` after `FlightTime` if it hit and the player is still there.
- **Speed:** cart and boat use the driver's `Speed` value; reverse and acceleration scale sensibly. Must stay on the rails
  at 62, and boats must still stop at banks, piers and each other.

## CLIENT (src/client)

- **Store:** no Robux buttons except on Cash packs. New "Vehicles" tab: six cards with level, what the next level gives
  ("60 to 100 damage") and its price, or "Max level". Siege cards lose the Robux row. Tabs must still fit a phone.
- **Gun:** hold left mouse, R2 or an on-screen Fire button to keep firing at the player's rate. Reuse the siege aiming
  approach. A small crosshair; the barrel follows the aim smoothly on your own vehicle and snaps to the shot on others'.
  Clicking HUD buttons doesn't fire. No clash with drive controls.
- **Effects:** muzzle flash, light tracer ball, small impact, from `VehicleGunFired`. Cheap, since 20 shots a second must
  not drop frames. Fire and impact sounds from recordings already in `SoundData`, quieter than siege engines.
- **Boat HUD:** `VehicleState` kind "Boat", with the compact strip (speed, fire, leave), hidden hotbar and weapon return,
  as in the cart.
- Every speed limit or HUD that assumes `RailData.MaxSpeed` copes with upgraded speed.
