# 014: Melee aims from the player, launchers aim with the mouse

**Status:** review

**Goal:** Melee weapons strike in front of the player, in the direction the character is facing, whatever the cursor is pointing at. Launcher-type weapons keep aiming at the cursor.

**The bug:** `CombatController.luau` takes the impact point from `mouse.Hit`, so every swing lands where the cursor points. The server's reach check in `DestructionEngine.luau` only measures distance, so it accepts any point within reach, including one behind the player.

**Assumption, to confirm with the owner:** melee weapons are the sledgehammers, the Spiked Sledge, the Iron Demolisher, the Heavy Sledge-Axe, the Industrial Jackhammer and the Dual Chainsaws. The launchers, the Dynamite Launcher and the Plasma Annihilator, aim with the mouse. Change the `AimMode` values in `WeaponData.luau` if that's wrong. No code change is needed for that.

## Files allowed to change

- `src/client/CombatController.luau`
- `src/server/DestructionEngine.luau`, only `ProcessAttack`'s reach check
- `src/shared/WeaponData.luau`, the `AimMode` field only
- `src/shared/Types.luau`, the `AimMode` field on `WeaponInfo` only
- `src/shared/Constants.luau`, a new `Combat` table only
- `tasks/BOARD.md`
- `tasks/014-melee-aim-from-player.md`, status line only
- `reports/014-melee-aim-from-player.md` (new)

Don't change the brick destruction code, the walls, the village or the shop.

## Work

1. **Add the constants.** In `Constants.luau`, add a `Combat` table with:
   - `MeleeReach = 6` (studs, from the character's centre to the strike point)
   - `MeleeFacingDegrees = 60` (a melee strike counts as in front if it's within this angle of the facing direction)
   - `MeleeServerSlack = 2` (extra studs allowed on the server to cover network delay)
2. **Add the aim mode.** In `WeaponData.luau`, add `AimMode = "Melee"` to every weapon, and `AimMode = "Mouse"` to the Dynamite Launcher and the Plasma Annihilator. Add the matching field to `WeaponInfo` in `Types.luau`, typed as `"Melee" | "Mouse"`.
3. **Client aim.** In `CombatController.luau`, when the equipped tool's `AimMode` is `"Melee"`:
   - take the character's facing direction from `HumanoidRootPart.CFrame.LookVector`, flattened so its Y is 0 and then normalised
   - set the strike point to the root position plus that direction times `MeleeReach`
   - don't use `mouse.Hit`
   For `"Mouse"` weapons, keep the current behaviour exactly.
   The tool's `AimMode` must be read the same way the tool's other attributes are read. Add an `AimMode` attribute in `ShopServer.GivePlayerWeaponTool` (the tool is built there), so the client can read it.
4. **Server check.** In `ProcessAttack`, read the weapon's `AimMode`:
   - For `"Melee"`, reject the attack unless the strike point is within `MeleeReach + MeleeServerSlack` of the root, and the direction from the root to the strike point is within `MeleeFacingDegrees` of the root's flattened `LookVector`. Use the dot product and convert the angle with `math.cos`.
   - For `"Mouse"`, keep the existing distance check (`Radius + 15`).
   Keep the existing cooldown and the NaN check. Put the melee checks after the NaN check and before the cooldown stamp, so a rejected attack doesn't use the cooldown.
5. **Explain the trade-off in the report.** A melee strike can still be placed anywhere within the facing cone and reach, so an exploiter could strike slightly to the side. That's acceptable for now. Say so in the report.

## Acceptance criteria

- [ ] A melee strike lands in front of the character, whatever the cursor is pointing at.
- [ ] A melee strike behind the character is rejected by the server, and the report says where that check is.
- [ ] Launchers still aim at the cursor.
- [ ] `AimMode` is in `WeaponData.luau`, `Types.luau` and on the tool.
- [ ] No number is hard-coded in the code. Every value is in `Constants.Combat`.
- [ ] `scripts/validate.ps1` passes all gates.

## Studio test checklist (copy into the report)

Press Stop, then Play, and stand near the test wall at (−150, 0, −140).

1. Face the test wall and about 4 studs from it. Point the mouse at the sky above you, and swing the Sledge Hammer. It hits the wall in front of you.
2. Turn your back to the wall, and point the mouse at the wall. Swing. Nothing on the wall should break.
3. Equip the Dynamite Launcher. Point the mouse at the wall and fire. The explosion lands where the cursor points.
4. Output shows no errors.
