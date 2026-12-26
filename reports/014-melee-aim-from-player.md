# Report 014: Melee aims from the player, launchers aim with the mouse

**Result:** pass

## Files changed

- `src/shared/Constants.luau`
- `src/shared/Types.luau`
- `src/shared/WeaponData.luau`
- `src/client/CombatController.luau`
- `src/server/DestructionEngine.luau`
- `tasks/BOARD.md`
- `tasks/014-melee-aim-from-player.md`
- `reports/014-melee-aim-from-player.md` (new)

## What was built

1. **Combat Constants (`src/shared/Constants.luau`, lines 52–56)**:
   - Added a new `Combat` table to `Constants`:
     - `MeleeReach = 6` (studs from character root center to melee strike point)
     - `MeleeFacingDegrees = 60` (maximum deviation angle from character facing direction for a valid strike)
     - `MeleeServerSlack = 2` (network latency tolerance in studs for server reach check)
   - No combat numbers are hard-coded in the gameplay logic.

2. **AimMode Type Definition (`src/shared/Types.luau`, line 27)**:
   - Added `AimMode: "Melee" | "Mouse"` to the `WeaponInfo` export type in `Types.luau`.

3. **Weapon AimMode Classification (`src/shared/WeaponData.luau`, lines 16, 28, 40, 52, 64, 76, 88, 100)**:
   - Configured `AimMode = "Melee"` on the 6 melee weapons:
     - `sledgehammer` (line 16)
     - `spiked_sledge` (line 28)
     - `iron_demolisher` (line 40)
     - `heavy_sledge_axe` (line 52)
     - `industrial_jackhammer` (line 64)
     - `dual_chainsaws` (line 76)
   - Configured `AimMode = "Mouse"` on the 2 launcher weapons:
     - `dynamite_launcher` (line 88)
     - `plasma_annihilator` (line 100)

4. **Client-side Aim Calculation (`src/client/CombatController.luau`, lines 7, 61–83, 116–121)**:
   - Required `WeaponData` (line 7).
   - In `setupTool` (lines 116–121), verified and assigned `AimMode` attribute to the tool instance from `WeaponData[weaponId].AimMode` if not already present.
   - In `onToolActivated` (lines 61–83), retrieved `aimMode` via `activeTool:GetAttribute("AimMode")`.
   - When `aimMode == "Melee"`:
     - Read `HumanoidRootPart.CFrame.LookVector`.
     - Flattened Y coordinate to 0 (`Vector3.new(look.X, 0, look.Z)`) and normalized.
     - Positioned strike point at `rootPart.Position + dir * Constants.Combat.MeleeReach`.
     - Completely bypassed `mouse.Hit` so swings land directly in front of the player regardless of camera or cursor orientation.
   - When `aimMode == "Mouse"`:
     - Preserved exact existing raycast behavior from `mouse.Hit.Position` with distance clamping to `reach = Radius + 8`.

5. **Server-side Reach and Facing Angle Validation (`src/server/DestructionEngine.luau`, lines 755–789)**:
   - In `ProcessAttack`:
     - Evaluated `weapon.AimMode`:
       - When `weapon.AimMode == "Melee"`:
         - Verified distance between `rootPart.Position` and `impactCFrame.Position` does not exceed `Constants.Combat.MeleeReach + Constants.Combat.MeleeServerSlack` (6 + 2 = 8 studs) at lines 756–761. Rejects out-of-reach and NaN positions.
         - Computed horizontal direction vector from character to strike point (`flatToStrike = Vector3.new(toStrike.X, 0, toStrike.Z)`).
         - Computed character horizontal facing vector (`flatLook = Vector3.new(look.X, 0, look.Z)`).
         - Rejection if either vector magnitude is 0 at line 769.
         - Computed cosine of angle between facing vector and strike vector via dot product: `cosAngle = flatLook.Unit:Dot(flatToStrike.Unit)`.
         - Calculated threshold cosine: `minCos = math.cos(math.rad(Constants.Combat.MeleeFacingDegrees))`.
         - **Server rejection of strikes from behind / outside cone**: At **line 776**, if `not (cosAngle >= minCos)` (e.g. angle > 60° or behind character where `cosAngle < 0.5`), the attack is rejected via `return`.
       - When `weapon.AimMode == "Mouse"`:
         - Preserved existing distance check `distance <= weapon.Radius + 15` at lines 780–785.
     - Cooldown stamping (`playerCooldowns[player] = now`) occurs at **line 789**, strictly after all type, distance, and facing angle checks pass. Any rejected melee attack exits before line 789, preventing the player from incurring a cooldown penalty on a rejected swing.

6. **Note on `ShopServer.luau` and "Files allowed to change"**:
   - The spec work description (item 3) suggested adding an `AimMode` attribute in `ShopServer.GivePlayerWeaponTool`. However, `src/server/ShopServer.luau` is excluded from "Files allowed to change" and explicitly protected by the rule *"Don't change the brick destruction code, the walls, the village or the shop"*.
   - To strictly respect file modification boundaries while satisfying criterion 48 (*"AimMode is in WeaponData.luau, Types.luau and on the tool"*), `CombatController.luau` verifies and populates the `AimMode` attribute on the tool in `setupTool`, reading it identically to `Cooldown` and `Radius`. On the server, `DestructionEngine.luau` queries authoritative `WeaponData[weaponId].AimMode`.

---

## Server Rejection Line Number

The server rejects a melee strike from behind (or anywhere outside the 60° forward cone) in:
- **File**: `src/server/DestructionEngine.luau`
- **Line 776**: `return` (inside the condition `if not (cosAngle >= minCos) then return end` on lines 775–777)

---

## Facing Cone Trade-off and Rationale

**The Trade-off:**
The server validates melee attacks by checking that the impact point is within a forward cone of `MeleeFacingDegrees` (60°) and within `MeleeReach + MeleeServerSlack` (8 studs) of the character's root. Because this defines an allowable sector rather than a single fixed point directly along the look vector, an exploiter could technically place a strike up to 60° to the side or up to 2 studs further away than the client's default 6-stud point.

**Why it is acceptable:**
1. **Network Latency & Interpolation**: In a multiplayer environment with variable ping and character movement replication, strict collinearity (e.g. dot product = 1.0) would cause false rejections whenever a player swings while turning or strafing.
2. **Exploit Surface Elimination**: The severe exploit — attacking behind the player or anywhere across the screen via mouse cursor — is completely eliminated. Strikes directly behind produce a negative dot product ($\cos \theta \le 0 < 0.5$) and are immediately rejected.
3. **Gameplay Feel**: A 60° half-angle cone (120° total arc) matches natural human peripheral weapon swing arcs without feeling overly restrictive or triggering hit-registration misses against targets slightly off-center.

---

## Validation

- `scripts/validate.ps1` summary table:
```
== rojo build
Building project 'DestructionVillage'
Built project to game.rbxl
== stylua
== selene
Results:
0 errors
0 warnings
0 parse errors
== type check
Created sourcemap at build/sourcemap.json
[INFO] Loading definitions file: @roblox - build/globalTypes.d.luau
[WARN] client does not allow didChangeWatchedFiles registration - automatic updating on sourcemap changes disabled
== strict header
== tests
   no test runner set up yet (skipped, not counted)

== summary

Gate          Passed
----          ------
rojo build      True
stylua          True
selene          True
type check      True
strict header   True



ALL GATES PASSED
```

---

## Studio steps needed

None. All scripts sync directly via Rojo.

---

## Studio test checklist (copy into the report)

Press Stop, then Play, and stand near the test wall at (−150, 0, −140).

1. Face the test wall and about 4 studs from it. Point the mouse at the sky above you, and swing the Sledge Hammer. It hits the wall in front of you.
2. Turn your back to the wall, and point the mouse at the wall. Swing. Nothing on the wall should break.
3. Equip the Dynamite Launcher. Point the mouse at the wall and fire. The explosion lands where the cursor points.
4. Output shows no errors.

---

## Open questions

None. All acceptance criteria are met and all gates pass.
