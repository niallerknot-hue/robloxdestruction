# Map Plan

Overall map bounds: x −300 to 860, z −340 to 360 (studs). Terrain is built by `TerrainGenerator`; everything beyond the
village is built by `src/server/World/` into the `ExpandedWorld` folder.

## Terrain

| Feature | Shape and position | Notes |
|---|---|---|
| Village pad | x −220 to 140, z −150 to 190, flat at y = 0 | Edges blend into the land outside over 20 studs. |
| River | Polyline through (−264, −292), (−264, −150), (−266, 0), (−263, 120), (−263, 200), (−215, 250), (−120, 255), (0, 255), (130, 260), (200, 170), (210, 90), (290, 60), (330, 70), (320, 110), (300, 150), width 24 | Surface y = −2, floor y = −6. At least 20 studs of bank to the west map edge. |
| Lake | Centre (300, 240), radius 110 (flat basin 80) | Surface y = −2, floor y = −10. |
| North-east hills | Centre (250, −200), radius 130, height about 40 | |
| Castle plateau | Circle at (460, −60) of radius 120 joined with a box x 460 to 770, z −185 to 20, flat at exactly y = 35, sloping down over the next 40 studs | Castle and market town. Height, slope material and `IsOpenLand` use one distance function. |
| Castle road | (140, 0) → (250, −30) → (345, −60), 16 wide, cobbled | Climbs steadily from y 0 to 35 (about 13° at most). |
| Siege Yard pad | 64 x 52 level at y 11, centre (218, 21), turned 15° to run beside the castle road | South of the road, with an 8 stud ramp from the road to its gate. `TerrainGenerator.Yard`. Road verges below it are limited to gentle slopes; its two road-side corners ease towards the road. |
| River spring | Head of the river at (−264, −292) | Rock ledges (heights 1, 8 and 15) cut into a 20 stud outcrop centred on (−264, −322). `TerrainGenerator.Spring`. |
| Lake path | (140, 110) → (183, 130) → bridge → (227, 130) → (294, 112) → bridge → (334, 132) → (366, 162), 8 wide | |
| Village streets | Plaza to the castle road, lake path, church, farm, south row, hamlet and river dock, 8 wide | Painted on the flat pad (`VILLAGE_STREETS`). |
| Boundary | Hilly rim on the outer 30 studs, invisible walls at the bounds (`World`) | The river springs from the northern rim near (−264, −292). |
| Voxel offset | Voxels are written 2 studs below the intended height | So the visible surface matches `GetHeight`. |
| Level pads | Watchtower, abbey, stone circle, boathouse, dock and the four bridge ends | `TerrainGenerator.Pads`. |

## Areas beyond the village

Part counts are from an offline run of the generators, not from Roblox.

| Area (zone) | Contents | Parts | Budget |
|---|---|---|---|
| Castle (Castle) | Castle Greywall, see below | 4,596 | 4,900 |
| Market town (Market) | Square at (405, −4), market cross, 10 stalls, lanterns, carts, guildhall at (405, −43), 9 two-storey houses | 1,462 | 1,800 |
| Waterfront (Dock, Lake) | River pier, crane, cargo and fishing shack near (−240, 60); boathouse and pier at (375, 162); arched bridges (14 wide) at (205, 130) and (314, 122); waterfall at the river spring; 4 rowboats (`BoatService`) | 342 | 700 |
| Siege Yard (Village) | Palisade about 60 x 50 with a 24 wide gate on the road side, sign, workshop and forge, boulder and bolt stacks, banners, three practice walls and a practice tower on the west side. Middle kept clear for engines | about 280 | 500 |
| Hills (Hills) | Watchtower (250, −200) with ladder, ruined abbey (196, −240), stone circle (302, −244) | 274 | 500 |
| Countryside | 110 trees in 11 groves, rocks, hedgerows and wildflowers, seeded with 1066. East of x 630, round the great castle: 4 more groves, rocks and wildflowers, seeded with 2121 | about 735 (what stood on the railway is left out, the rest has not moved) | 900 |

## Railway and balloon field

The route is `src/shared/RailTrack.luau`: one closed loop of about 2,530 studs, radius at least 35, grade at most 0.24, level through every station. `World/RailLayout.luau` holds the hall, balloon field and footpaths; the terrain, village woods and countryside read it, so they give way. East of x 190 the ground is cut down under the track below the watchtower.

| Station (in forward order) | Distance | Track point (x, rail y, z) | Platform |
| --- | --- | --- | --- |
| Grand Central | 40 | (-105, 1.5, -137) | Hall x -145 to -65, z -150 to -95; counter at (-123, -108) |
| River Dock | 324 | (-203, 1.5, 92) | East side, timber |
| South Green | 620 | (7, 1.5, 206) | North side |
| Mirror Lake | 1049 | (422, 18, 118) | South side on posts, steps running west |
| Castle Greywall | 1939 | (468, 36.8, -156) | South side, battlemented |
| Kingsgate Market | 1997 | (410, 36.8, -161) | South side, brick |
| Watchtower Hills | 2141 | (268, 27, -154) | South side |
| Siege Yard | 2283 | (149, 14, -87) | South side, steps down to the castle road |

- **Track:** rails 5 apart, sleepers, ballast on the ground and a timber trestle where raised more than 3. None of it is destructible. Two level crossings: the dock street at (-202, 55), and north of the church at (-40, -148) for siege engines bound for the hills.
- **Stations:** platforms are 32 x 10, top 1 above the rail head, inner edge 3.4 from the centre line. Platforms, steps and supports cannot be broken; the canopy, bench, lamp and boards can.
- **Balloon field:** pad of radius 14 at (-60, -55), top y 0.5, tagged `BalloonPad`. Nothing within 27 of its centre rises above y 14.
- **Parts:** track 1,438 (budget 1,500), Grand Central 446 (700), other stations 25 to 50 each (110), field 44 (60).

## Castle Greywall

Four courts in a row from west to east, plus a walled garden. Every gate and the keep door stand on z = −85.

| Part | Bounds (x; z) | Contents |
|---|---|---|
| Lower Court | 447 to 543; −127 to −43 | West gatehouse, curtain walls (20 high) with octagonal towers, great hall (478, −55), chapel (475, −115), stables, well, cart and stores |
| Grand Court | 543 to 655; −165 to −5 | Fountain and statue (599, −112), barracks (574, −140), armoury (620, −140) with forge (637, −140), kitchens (571, −32), bakehouse (602, −32), four market stalls, training yard |
| King's Court | 655 to 760; −125 to −5 | Keep, 48 x 44, centred (718, −85), door on its west face at x 694; royal lodgings (715, −33); braziers and standards |
| Garden Court | 655 to 760; −165 to −125 | Cloister arcades, pool (717, −148), hedges, flower beds, trees. Grass, not paved |

| Gate or way through | Position | Clear size |
|---|---|---|
| West gatehouse | x 445 to 455 | 16 wide, 19 high (beneath the raised portcullis) |
| Middle gatehouse | x 543 | 16 wide, 19 high |
| Inner gatehouse | x 655 | 16 wide, 19 high |
| Postern, Grand to Garden Court | (655, −145) | 7 wide, about 10 high |
| Garden arch, King's to Garden Court | (676, −125) | 8 wide, 10 high |

**Great walls:** 6 thick, walk surface y = 61.2 (26 above the courts), at x = 543, 655 and 760 and z = −165 and −5.
Square towers stand at (543, −165), (543, −127), (543, −43), (543, −5), (598, −165), (655, −165), (708, −165), (598, −5),
(655, −5), (708, −5), (760, −125), (760, −65) and the two great towers (760, −165) and (760, −5). The walk passes through
every tower and over both gatehouses. The Lower Court walks are at y = 56.2 and join the great walls through five steps
into the towers at (543, −127) and (543, −43); ledges carry them round the two western octagonal towers.

**Stairs** (4 wide, one stud steps; foot → direction of climb). Each top landing runs up to the face of the next tower or
wall:

| Court | Foot | Climbs | To |
|---|---|---|---|
| Lower, north | (506, −106) | east | middle wall walk |
| Lower, south | (506, −64) | east | middle wall walk |
| Grand, north | (556, −160) | east | north wall walk |
| Grand, south | (556, −10) | east | south wall walk |
| Garden | (665, −160) | east | north wall walk |
| King's, south | (666, −10) | east | south wall walk |
| King's, east | (755, −20) | north (−Z) | east wall walk |

**Dressing:** wagon, hay, barrels, crates, weapon racks, notice board, planted trees, horse troughs and banners on the
middle and inner walls, each group its own structure, clear of the road, the turning places, doors and stairs
(`CourtDressing.luau`).

Code: `World/Castle.luau` (Lower Court), `GreatWalls.luau`, `GreatCourts.luau`, `GreatKeep.luau`, and shared pieces in
`CastleKit.luau`. Floors, walks and stairs are never destructible; each wall segment, tower, gatehouse and building is
its own structure.

## Siege engine routes

An engine up to 12 wide can drive from the village along the castle road (16 wide) into the Siege Yard (gate 24), on to
the castle gate and through the middle and inner gatehouses (all 16 wide, 19 clear) to the keep door, turning round in the Grand Court or the King's Court. It can also turn into Kingsgate Market
from the north-east corner of the square, passing east of the guildhall. Widths are computed from the generator data, not
driven in Roblox.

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
| Delivery Van | (4, −18) | 8 × 16 | Structure | Town square vehicle |
| Farm Wagon | (−18, 16) | 8 × 12 | Structure | Town square vehicle |
| Pilot Cottage (Kit) | (−195, −120) | 18 × 22 | Model / Kit | North-west pad edge, modular Blender pilot cottage |

Also on the pad: a farm yard (paddock east of the barn at x 22 to 33, z −92 to −63, troughs, hay, woodpiles), bushes behind
and beside every cottage (players and engines pass through them), and four capped lanterns on the plaza at (±10, 27) and
(±18, −24). Door paths were checked against lamps, carts and vehicles by computation.

### Structure Regeneration Rule (Destruction Engine v2)

Structures remain broken until at least 60% (`Constants.Destruction.RegenThreshold`) of their parts are destroyed (bricks and single-part elements combined). Once the threshold is reached, regeneration of the entire structure is scheduled after 35 seconds (`Constants.Destruction.StructureRestoreDelay`). If damage drops below the threshold prior to timer completion, regeneration is cancelled. There is no timed restore below the threshold.


### Blender Cottage Kit Workflow

The pilot cottage at (−195, 0, −120) tests the external modeling pipeline for building kits:
1. `tools/blender/build_cottage_kit.py` generates the cottage kit in Blender with destructible pieces (`D_`) and solid walkable surfaces (`S_`), exporting to `build/kits/cottage_tudor.fbx` with FBX Unit Scale.
2. The model is imported into Roblox Studio and saved as `src/templates/cottage_tudor.rbxm` (synced to `ReplicatedStorage.Templates` via Rojo).
3. At server startup, `VillageGenerator.luau` calls `KitLoader.Spawn("cottage_tudor", ...)` which clones the model, registers `D_` parts to `DestructionEngine` (health 60, reward 10), and keeps `S_` floor and foundation pieces solid and non-destructible.
