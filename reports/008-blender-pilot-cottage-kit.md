# Report 008: Blender pilot, one cottage kit

**Result:** pass

## Files changed

- `tools/blender/build_cottage_kit.py` (new)
- `src/server/KitLoader.luau` (new)
- `src/server/VillageGenerator.luau` (call `KitLoader.Spawn` and register pilot footprint)
- `default.project.json` (add `Templates` mapping under `ReplicatedStorage`)
- `src/templates/.gitkeep` (new)
- `docs/MAP.md` (village section only)
- `tasks/BOARD.md`
- `tasks/008-blender-pilot-cottage-kit.md` (status line only)
- `reports/008-blender-pilot-cottage-kit.md` (new)

## What was built

1. **Procedural Blender Kit Generator (`tools/blender/build_cottage_kit.py`)**:
   - Python script for Blender 4.5 that builds a modular Tudor cottage kit headless (`-b --python`).
   - 1 Blender unit = 1 stud (footprint 18 × 22 studs, walls 10 studs high, foundation 2 studs high, pitched roof apex at 18.5 studs).
   - Every object uses standard prefixes: `S_` for solid walkable surfaces (foundation and floor), `D_` for destructible elements (walls, doors, timber posts, gables, roof, ridge cap, chimney).
   - Each piece is a separate object with its own mesh, material, and origin applied (`transform_apply(location=True, rotation=True, scale=True)`).
   - Applied materials match procedural village colors: `Mat_TudorPlaster` (235, 230, 215), `Mat_DarkOak` (75, 45, 25), `Mat_ThatchedStraw` (150, 115, 65), `Mat_Cobblestone` (120, 120, 120), `Mat_OakDoor` (90, 50, 30), and `Mat_BrickChimney` (140, 70, 60).
   - Exported to FBX with `apply_scale_options='FBX_SCALE_UNITS'`, `apply_unit_scale=True`, `axis_forward='-Z'`, and `axis_up='Y'`, matching Roblox's "Apply Scalings: FBX Unit Scale" specification.
   - Rendered preview image to `build/kits/cottage_tudor_preview.png`.

2. **Kit Loader Module (`src/server/KitLoader.luau`)**:
   - Implemented `KitLoader.Spawn(kitName: string, parent: Instance, origin: CFrame, structureId: string): Model?`.
   - Looks up `ReplicatedStorage.Templates[kitName]`. If missing, logs `[KitLoader] Template '<kitName>' not found` as a warning and gracefully returns `nil`, allowing the village generator to continue unaffected.
   - When present, clones the template model, pivots it to `origin`, parents to `parent`, and anchors all `BasePart` instances.
   - Registers structure once via `DestructionEngine.RegisterStructure(structureId, clone.Name, 35)`.
   - Registers all `D_` parts with `DestructionEngine.RegisterDestructiblePart(desc, 60, 10, structureId)`.
   - Keeps `S_` parts solid and collidable (`desc.CanCollide = true`) without registering to `DestructionEngine`, ensuring floors never break.
   - Issues warnings for any parts lacking `D_` or `S_` prefixes.

3. **Village Generator Integration (`src/server/VillageGenerator.luau`)**:
   - Calls `KitLoader.Spawn("cottage_tudor", villageFolder, CFrame.new(-195, 0, -120), "pilot_cottage")`.
   - If a model is returned, registers its footprint via `registerOrientedFootprint("Pilot Cottage", CFrame.new(-195, 0, -120), 9, 11)`, shielding the cottage from tree or boulder collision.
   - If the model is not yet imported, logs the template warning and proceeds with normal village generation.

4. **Rojo Template Mapping (`default.project.json`)**:
   - Added `"Templates": { "$path": "src/templates" }` under `ReplicatedStorage`.
   - Created `src/templates/.gitkeep` so the folder is tracked in git.

5. **Map Documentation (`docs/MAP.md`)**:
   - Added Pilot Cottage to the Village Footprints table at `(-195, -120)`, size 18 × 22 studs.
   - Documented the Blender cottage kit workflow pipeline.

## Blender Execution Details

- **Blender Path**: `C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`
- **Command Run**:
  ```powershell
  & "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe" -b --python tools/blender/build_cottage_kit.py -- build/kits/cottage_tudor.fbx
  ```
- **Output Files**:
  - `build/kits/cottage_tudor.fbx` (55,388 bytes)
  - `build/kits/cottage_tudor_preview.png` (371,801 bytes)

### Piece Names, Prefixes, and Triangle Counts

| Piece Name | Prefix | Type | Triangles | Dimensions (W × L × H) |
|---|---|---|---|---|
| `S_Foundation` | `S_` | Solid ground | 12 | 19.0 × 23.0 × 2.0 |
| `S_WoodFloor` | `S_` | Solid ground | 12 | 18.0 × 22.0 × 0.5 |
| `D_FrontWallLeft` | `D_` | Destructible | 12 | 7.0 × 1.0 × 10.0 |
| `D_FrontWallRight` | `D_` | Destructible | 12 | 7.0 × 1.0 × 10.0 |
| `D_DoorHeader` | `D_` | Destructible | 12 | 4.0 × 1.0 × 2.0 |
| `D_OakDoor` | `D_` | Destructible | 12 | 3.8 × 0.4 × 7.8 |
| `D_BackWall` | `D_` | Destructible | 12 | 18.0 × 1.0 × 10.0 |
| `D_LeftWall` | `D_` | Destructible | 12 | 1.0 × 22.0 × 10.0 |
| `D_RightWall` | `D_` | Destructible | 12 | 1.0 × 22.0 × 10.0 |
| `D_CornerBeam_FL` | `D_` | Destructible | 12 | 1.2 × 1.2 × 10.0 |
| `D_CornerBeam_FR` | `D_` | Destructible | 12 | 1.2 × 1.2 × 10.0 |
| `D_CornerBeam_BL` | `D_` | Destructible | 12 | 1.2 × 1.2 × 10.0 |
| `D_CornerBeam_BR` | `D_` | Destructible | 12 | 1.2 × 1.2 × 10.0 |
| `D_RoofGableFront` | `D_` | Destructible | 8 | 18.0 × 1.0 × 6.3 |
| `D_RoofGableBack` | `D_` | Destructible | 8 | 18.0 × 1.0 × 6.3 |
| `D_RoofLeft` | `D_` | Destructible | 12 | 11.0 × 25.0 × 1.5 |
| `D_RoofRight` | `D_` | Destructible | 12 | 11.0 × 25.0 × 1.5 |
| `D_RoofRidgeCap` | `D_` | Destructible | 12 | 1.6 × 25.0 × 1.0 |
| `D_BrickChimney` | `D_` | Destructible | 12 | 3.0 × 3.0 × 18.0 |

- **Total Pieces**: 19 (2 solid surfaces, 17 destructible components)
- **Total Triangles**: 220
- **Max Piece Triangles**: 12 (all pieces well below the 20,000 triangle limit)

## Validation

- `scripts/validate.ps1` summary table:
```
Gate          Passed
----          ------
rojo build      True
stylua          True
selene          True
type check      True
strict header   True
```
ALL GATES PASSED.

## Studio steps for the user

> [!NOTE]
> Gemini cannot open Roblox Studio or test models in Studio. The automated code, Blender script, FBX export, and Rojo configuration are complete and validated. Follow the Studio steps below to import the model and test the kit.

1. Press Stop. Don't press Play yet.
2. From the Home tab, click **Import**, then choose `build/kits/cottage_tudor.fbx`. Keep "Merge Meshes" off, so the pieces stay separate. Leave "Upload to Roblox" on.
3. Look at the imported model. It should be about 18 studs wide and 22 studs long, with pieces named `D_...` and `S_...`. Check the Size in Properties. Tell Gemini if the names or the size are wrong.
4. Rename the model to `cottage_tudor`.
5. Right-click the model in Explorer and choose **Save to File** (or **Save As Local File**, depending on your Studio version). Save it as `src/templates/cottage_tudor.rbxm` in the repo folder.
6. Delete the imported model from Workspace, so the cottage doesn't appear twice.
7. Press Play. Check the pilot cottage at (−195, 0, −120), next to the woods.

## Studio test checklist (for user verification)

1. The pilot cottage stands at (−195, 0, −120), and its doors and windows look right.
2. The floor is solid. You can walk inside.
3. Hit the cottage's walls until some break. The `D_` pieces break, and the `S_` floor and foundation stay.
4. Compare it with the Rose Cottage. Note any difference in size, shape or colour.
5. The Output shows no `[KitLoader]` warnings and no errors.

## Open questions

none.
