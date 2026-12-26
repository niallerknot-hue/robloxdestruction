# Map Plan

Overall map bounds: x −300 to 640, z −340 to 360 (studs). Terrain is built by `TerrainGenerator`; everything beyond the
village is built by `src/server/World/` into the `ExpandedWorld` folder.

## Terrain

| Feature | Shape and position | Notes |
|---|---|---|
| Village pad | x −220 to 140, z −150 to 190, flat at y = 0 | Edges blend into the land outside over 20 studs. |
| River | Polyline through (−289, −292), (−285, −150), (−270, 0), (−265, 120), (−265, 200), (−215, 250), (−120, 255), (0, 255), (130, 260), (200, 170), (210, 90), (290, 60), (330, 70), (320, 110), (300, 150), width 24 | Surface y = −2, floor y = −6. |
| Lake | Centre (300, 240), radius 110 (flat basin 80) | Surface y = −2, floor y = −10. |
| North-east hills | Centre (250, −200), radius 130, height about 40 | |
| Castle plateau | Centre (460, −60), flat radius 120 at exactly y = 35, slopes out to radius 160 | Castle and market town. |
| Castle road | (140, 0) → (250, −30) → (345, −60), 16 wide, cobbled | Climbs steadily from y 0 to 35 (about 13° at most). |
| Lake path | (140, 110) → (183, 130) → bridge → (227, 130) → (294, 112) → bridge → (334, 132) → (366, 162), 8 wide | |
| Village streets | Plaza to the castle road, lake path, church, farm, south row, hamlet and river dock, 8 wide | Painted on the flat pad (`VILLAGE_STREETS`). |
| Boundary | Hilly rim on the outer 30 studs, invisible walls at the bounds (`World`) | The river springs from the northern rim near (−289, −292). |
| Voxel offset | Voxels are written 2 studs below the intended height | So the visible surface matches `GetHeight`. |
| Level pads | Watchtower, abbey, stone circle, boathouse, dock and the four bridge ends | `TerrainGenerator.Pads`. |

## Areas beyond the village

Part counts are from an offline run of the generators, not from Roblox.

| Area (zone) | Contents | Parts | Budget |
|---|---|---|---|
| Castle (Castle) | Curtain wall x 447 to 543, z −127 to −43, four octagonal towers, west gatehouse with a 16 wide passage at z −85, keep at (520, −85) with three flights of stairs, great hall at (478, −55), chapel at (475, −115), stables, well | 1,568 | 2,400 |
| Market town (Market) | Square at (405, −4), market cross, 10 stalls, lanterns, carts, guildhall at (405, −43), 9 two-storey houses | 1,462 | 1,800 |
| Waterfront (Dock, Lake) | River pier, crane, cargo and fishing shack near (−240, 60); boathouse and pier at (375, 162); arched bridges at (205, 130) and (314, 122); 4 rowboats (`BoatService`) | 342 | 700 |
| Hills (Hills) | Watchtower (250, −200) with ladder, ruined abbey (196, −240), stone circle (302, −244) | 274 | 500 |
| Countryside | 110 trees in 11 groves, rocks, hedgerows, wildflowers, seeded with 1066 | about 625 | 700 |

## Village Footprints

The village pad (x −220 to 140, z −150 to 190) contains the following building, structure, and ground footprints:

| Name | Centre (x, z) | Size (x × z) | Type | Notes |
|---|---|---|---|---|
| Town Square Plaza | (0, 0) | 60 × 60 | Ground part | Central cobblestone plaza (non-destructible createGround) |
| Blacksmith Forge | (38, −10) | 26 × 22 | Building | Commercial street east side, facing West |
| The Red Lion Tavern | (38, 26) | 26 × 22 | Building | Commercial street east side, facing West |
| Village Bakery | (−38, −10) | 26 × 22 | Building | Commercial street west side, facing East |
| Rose Cottage | (−38, 28) | 22 × 18 | Building | West street cottage, facing East |
| Weaver Cottage | (−16, 55) | 18 × 22 | Building | South cottage, facing South |
| Thatcher Cottage | (20, 55) | 18 × 22 | Building | South cottage, facing South |
| Miller's Cottage (East 1) | (100, −60) | 22 × 18 | Building | East street, facing West towards street at x ≈ 80 |
| Carpenter's Cottage (East 2) | (100, 10) | 22 × 18 | Building | East street, facing West towards street at x ≈ 80 |
| Baker's Cottage (East 3) | (100, 80) | 22 × 18 | Building | East street, facing West towards street at x ≈ 80 |
| Village Church | (30, −125) | 58 × 30 | Building | North green, 44×30 stone nave + 14×14 west tower |
| Meadow Cottage (South 1) | (−40, 125) | 18 × 22 | Building | South row, facing North towards Town Square |
| Orchard Cottage (South 2) | (0, 125) | 18 × 22 | Building | South row, facing North towards Town Square |
| Willow Cottage (South 3) | (40, 125) | 18 × 22 | Building | South row, facing North towards Town Square |
| Brook Cottage (Hamlet 1) | (−150, 110) | 22 × 18 | Building | South-west hamlet, facing East |
| Fern Cottage (Hamlet 2) | (−120, 160) | 22 × 18 | Building | South-west hamlet, facing East |
| Hamlet General Store | (−80, 150) | 26 × 22 | Building | South-west hamlet, facing West |
| Farm Barn | (0, −75) | 28 × 36 | Building | North farm, big red barn |
| Farm Windmill | (45, −75) | 16 × 16 | Structure | North farm, octagonal tower + sails |
| Delivery Van | (12, −18) | 8 × 16 | Structure | Town square vehicle |
| Farm Wagon | (−18, 16) | 8 × 12 | Structure | Town square vehicle |
| Pilot Cottage (Kit) | (−195, −120) | 18 × 22 | Model / Kit | North-west pad edge, modular Blender pilot cottage |

### Structure Regeneration Rule (Destruction Engine v2)

Structures remain broken until at least 60% (`Constants.Destruction.RegenThreshold`) of their parts are destroyed (bricks and single-part elements combined). Once the threshold is reached, regeneration of the entire structure is scheduled after 35 seconds (`Constants.Destruction.StructureRestoreDelay`). If damage drops below the threshold prior to timer completion, regeneration is cancelled. There is no timed restore below the threshold.


### Blender Cottage Kit Workflow

The pilot cottage at (−195, 0, −120) tests the external modeling pipeline for building kits:
1. `tools/blender/build_cottage_kit.py` generates the cottage kit in Blender with destructible pieces (`D_`) and solid walkable surfaces (`S_`), exporting to `build/kits/cottage_tudor.fbx` with FBX Unit Scale.
2. The model is imported into Roblox Studio and saved as `src/templates/cottage_tudor.rbxm` (synced to `ReplicatedStorage.Templates` via Rojo).
3. At server startup, `VillageGenerator.luau` calls `KitLoader.Spawn("cottage_tudor", ...)` which clones the model, registers `D_` parts to `DestructionEngine` (health 60, reward 10), and keeps `S_` floor and foundation pieces solid and non-destructible.
