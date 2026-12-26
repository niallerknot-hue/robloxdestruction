# 008: Blender pilot, one cottage kit

**Status:** review

**Goal:** Build one Tudor cottage in Blender, export it to Roblox, and place it on the village pad with code. This tests the whole kit workflow: a Blender script makes the model, you import it into Studio and save it as a model file, and the game clones it at runtime. The pilot cottage is placed next to the village, so you can compare it with the procedural cottages.

**Why a pilot:** Blender can model more detail than the Luau generator can, but a model reaches Roblox only through several manual steps. This task checks those steps before we commit to them for the castle and the market town.

**Roles:**
- **Gemini** writes the Blender script, the kit loader and the Rojo mapping. It runs Blender in the background and checks the output.
- **You** import the exported model into Studio, check it, and save it as a model file in the repo. Gemini can't do these steps.

## What Gemini can and can't check

Blender runs in the background with `blender -b --python script.py`. Blender 4.5 is installed at `C:\Program Files\Blender Foundation\Blender 4.5\blender.exe`. It isn't on PATH, so use the full path.

Gemini can run the Blender script and check the export. It can't open Roblox Studio or test the game. Gemini's report must say so, and it must list the Studio steps for you.

## Files allowed to change

- `tools/blender/build_cottage_kit.py` (new)
- `src/server/KitLoader.luau` (new)
- `src/server/VillageGenerator.luau`, only to call `KitLoader` and register the pilot's footprint
- `default.project.json`, only to add the `Templates` folder under `ReplicatedStorage`
- `src/templates/.gitkeep` (new, so the folder exists before you add any models)
- `docs/MAP.md`, the village section only
- `tasks/BOARD.md`
- `tasks/008-blender-pilot-cottage-kit.md`, status line only
- `reports/008-blender-pilot-cottage-kit.md` (new)

Don't add any `.blend` file to git. Don't change anything else.

## Work

1. **Write the Blender script.** `tools/blender/build_cottage_kit.py` builds one Tudor cottage in Blender, with these rules:
   - Use 1 Blender unit = 1 stud. The cottage footprint is about 18 by 22 studs, and the walls about 10 studs tall, matching the procedural `buildTudorCottage`.
   - Every object is named with a prefix. `D_` means destructible: plaster walls, timber framing, roof, chimney, door. `S_` means a solid walkable surface: the foundation and the floor.
   - Every object is a separate piece, so it can break on its own. Keep each piece under 20,000 triangles, and print each piece's triangle count.
   - Apply all transforms before export.
   - Give each piece a simple material colour that matches the procedural cottage (plaster, dark oak, thatch, cobblestone).
   - Export the result to FBX. Use the Blender FBX export setting that Roblox's documentation calls "Apply Scalings: FBX Unit Scale", so the model keeps its size in Studio. Check the current export option names with `bpy.ops.export_scene.fbx` in the Blender 4.5 manual before you use them.
   - Write the output to `build/kits/cottage_tudor.fbx`. `build/` is git-ignored.
   - Take the script's output path from the command line, after `--`.
   - Try to render a preview PNG to `build/kits/cottage_tudor_preview.png`. If background rendering fails on this machine, skip the preview and say so in the report.
2. **Run the script.** Run it with the full Blender path and `-b --python`. Report the piece names, the triangle counts and the output file size.
3. **Write `KitLoader.luau`.** Add `KitLoader.Spawn(kitName: string, parent: Instance, origin: CFrame, structureId: string): Model?`. It:
   - finds `ReplicatedStorage.Templates[kitName]`, and if it's missing, warns `[KitLoader] Template '<kitName>' not found` and returns `nil`. The village must still generate.
   - clones the template, sets the model's pivot with `PivotTo(origin)`, and parents it to `parent`.
   - anchors every part.
   - registers each part whose name starts with `D_` with `DestructionEngine.RegisterDestructiblePart`, using health 60 and dollar reward 10. It registers the structure once, with `DestructionEngine.RegisterStructure(structureId, name, 35)`.
   - leaves the `S_` parts unregistered and collidable.
   - warns about any part whose name has neither prefix.
4. **Call it from the village.** In `VillageGenerator.Generate`, after the existing buildings, call `KitLoader.Spawn("cottage_tudor", villageFolder, CFrame.new(-195, 0, -120), "pilot_cottage")`. If it returns a model, register the footprint with the existing `registerOrientedFootprint` helper, so trees avoid it. The footprint is about 18 by 22 studs.
5. **Map the Templates folder.** In `default.project.json`, add a `Templates` entry under `ReplicatedStorage` with `"$path": "src/templates"`. Create `src/templates/.gitkeep`.
6. **Document it.** In `docs/MAP.md`, add the pilot location and a short note on the kit workflow.

## Acceptance criteria

- [ ] `tools/blender/build_cottage_kit.py` runs headless and writes `build/kits/cottage_tudor.fbx`. The report gives the command and the output.
- [ ] Each piece is under 20,000 triangles, and the report lists the piece names with their prefixes.
- [ ] `KitLoader.luau` warns and carries on if the template is missing. The village still generates with no kit.
- [ ] `default.project.json` maps `src/templates` to `ReplicatedStorage.Templates`. `rojo build` still passes.
- [ ] `scripts/validate.ps1` passes all gates.
- [ ] The report lists exactly what you (the user) must do in Studio, copied from the steps below, and says that Gemini didn't test the kit in Studio.

## Your Studio steps (for the report, copied as written)

1. Press Stop. Don't press Play yet.
2. From the Home tab, click **Import**, then choose `build/kits/cottage_tudor.fbx`. Keep "Merge Meshes" off, so the pieces stay separate. Leave "Upload to Roblox" on.
3. Look at the imported model. It should be about 18 studs wide and 22 studs long, with pieces named `D_...` and `S_...`. Check the Size in Properties. Tell Gemini if the names or the size are wrong.
4. Rename the model to `cottage_tudor`.
5. Right-click the model in Explorer and choose **Save to File** (or **Save As Local File**, depending on your Studio version). Save it as `src/templates/cottage_tudor.rbxm` in the repo folder.
6. Delete the imported model from Workspace, so the cottage doesn't appear twice.
7. Press Play. Check the pilot cottage at (−195, 0, −120), next to the woods.

## Studio test checklist (copy into the report)

1. The pilot cottage stands at (−195, 0, −120), and its doors and windows look right.
2. The floor is solid. You can walk inside.
3. Hit the cottage's walls until some break. The `D_` pieces break, and the `S_` floor and foundation stay.
4. Compare it with the Rose Cottage. Note any difference in size, shape or colour.
5. The Output shows no `[KitLoader]` warnings and no errors.

## Notes

- Don't commit or push. The orchestrator reviews and commits.
- Follow AGENTS.md: `--!strict` on line 1 of Luau files, `task.*` functions only, tabs for indentation.
- If you're blocked, finish the parts you can and explain the blocker in the report.
