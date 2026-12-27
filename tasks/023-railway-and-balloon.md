# Task 023: Railway and hot air balloon

**Request:** a rail system that takes players round the map, driven forwards and backwards; a large central station where
players get a rail cart and place it on the track; track to every location, each with its own station. A hot air balloon
with a basket for 12 players, steered up, down, forwards, backwards and turning. Shot enough, it explodes spectacularly
and respawns after 5 seconds.

Shared files, already written: `src/shared/RailTrack.luau` (route and curve), `RailData.luau`, `BalloonData.luau`, and the
remotes `PlaceCart`, `RemoveCart`, `CartControl`, `BalloonLift`, `BalloonExploded` in `Constants`. Only WORLD changes
`RailTrack` (its control points, station positions and sides; the functions stay as they are).

## WORLD (src/server/World, Village scenery, TerrainGenerator, Zones, docs/MAP.md)

- **Track:** two steel rails 5 apart, timber sleepers and a ballast bed on the ground; timber trestle or stone arches
  where it is raised. Never destructible. Built from `RailTrack.At`, in pieces short enough that curves look smooth. Rail
  head at the curve's height.
- **Route:** the control points are a study, not final. Check every point against real terrain and every built part and move
  points as needed. Clear envelope around the track: 5 each side, 10 above the rail head. Curve radius at least 34, grade at
  most 0.24, level through stations. Cross roads and paths at ground level (flush planks between the rails; walking players
  and siege engines must get over) or at least 14 above them; boats must pass under the lake crossing. Terrain may be
  shaped under the track east of the village, but not the castle road, yard or existing building pads.
- **Stations:** a platform beside the track on `Side`, its top level with the cart floor (1 above the rail head), at least
  30 long, with steps or a ramp down to the nearest path, a canopy, bench, lamp and a large name board readable from the
  track. Each in the style of its place (dock timber, castle stone, and so on). Walkable parts are solid; the rest breaks.
- **Grand Central:** a large hall of about 80 x 50, x -145..-65, z -150..-95, track running through its north side under an
  arched glass and iron roof, clock tower, wide doors on the south side facing the town square, ticket hall with a counter,
  route board listing the stations in order, benches, paved path to the plaza. The counter has a part tagged
  `RailData.CounterTag`, about 4 wide, reachable from the front.
- **Balloon field:** a round pad of radius 14 about (-60, -55), tagged `BalloonPad`, flat, with low fence, sign, windsock,
  paths to the plaza and the station. Nothing over it: a cylinder of radius 27 from 14 up to the sky must be clear.
- The village woods, countryside and streets give way to all this (footprints and `IsOpenLand`). Other scatter stays put.
- Budget: track 1,500 parts, Grand Central 700, the other six stations 110 each, field 60.

## SERVER (new RailService.luau, BalloonService.luau, BalloonModel.luau; small hooks elsewhere)

- **Getting a cart:** a ProximityPrompt on each counter part gives a free `Tool` named "Rail Cart" (one per player, kept
  after death for the session, not a weapon). It needs a good looking miniature cart as its handle.
- **Placing:** `PlaceCart` (RemoteFunction, argument: distance along the track) returns `{ Success, Message }`. Checks:
  has the tool, alive, not seated, within `PlaceReach` of that point, no cart within 12 of it, rate limited, finite number.
  The tool leaves the backpack while the cart is out. `RemoveCart` gives it back. So does leaving the cart empty for
  `AbandonSeconds`. Leaving the game removes it.
- **Cart:** mine-cart style, 4 seats, driver's `VehicleSeat` in front with `SeatAttribute`. W/S (ThrottleFloat) drive
  forward and back; `CartControl` (number -1..1) is a latched throttle from the on-screen buttons, and W/S override it.
  With no input it coasts to a stop. Only the owner takes the driver's seat; anyone may ride.
- **Smooth movement matters most.** At this speed an anchored model moved by script stutters for clients. Use an
  unanchored assembly owned by the server (`SetNetworkOwner(nil)`) held on the curve with rigid AlignPosition and
  AlignOrientation or an equally smooth method, massless and non-colliding outside its floor, that cannot be pushed off,
  flung or tipped. Carts pass through each other.
- **Balloon:** striped envelope about 44 wide and 60 tall made of 60 to 120 parts, ropes, burner with flame, wicker basket
  about 16 x 16 with a rail players can't walk through and a gate or steps. Pilot's `VehicleSeat` with `HelmAttribute`
  plus 11 seats round the edge, and standing room. Passengers must stay aboard and not jitter while it flies. W/S forwards
  and backwards, A/D turn, `BalloonLift` (-1..1, repeated or latched; stops if the pilot leaves) up and down. Gentle
  acceleration and sway. Stays inside the map, under `MaxHeight`, and is stopped by the ground, buildings and castle
  towers without tipping or jamming. With no pilot it sinks gently and lands. Returns to its pad when abandoned.
- **Damage:** `DestructionEngine` gets a small, typed way to register an extra target that `Strike` tells about each hit
  (weapons and siege engines both go through it). Distance is measured to the envelope or basket surface against the
  source's radius. Riders can't damage their own balloon. Cap, healing and reward as in `BalloonData`. Health in
  attributes.
- **Explosion:** at zero health: fire `BalloonExploded` to all clients (position, envelope colours), break the envelope into
  burning, tumbling pieces that clean up, throw riders clear with a slow fall for about 3 seconds so nobody dies, pay the
  shooter, notify everyone, and put a new balloon on the pad exactly `RespawnSeconds` later. Falling wreckage does not damage buildings.

## CLIENT (new RailController.luau, BalloonController.luau, UI for both; SoundData entries)

- **Placing:** with the Rail Cart tool in hand, a see-through cart shows on the track at the point nearest to where the
  player aims (mouse, touch or gamepad centre), green if allowed, red if not. Click, tap or trigger places it and seats the
  owner. A hint tells players what to do, and points to the nearest track when they are too far away.
- **Cart HUD:** big Forward, Stop and Back buttons (hold W/S on keyboard also works), speed, next station in the direction
  of travel with its distance, and Pick up cart. Works on phones and gamepads. A small arrival banner at each station.
- **Balloon HUD:** Up and Down buttons plus keys E and Q, height, health bar, and a line listing the controls. Bind so they
  don't clash with jumping out, swinging or siege controls. A health bar over the balloon for others when it is damaged.
- **Weapons don't swing while driving a cart or piloting the balloon.** Camera pulled back for both, as for siege engines.
- **Explosion:** a big one: flash, layered fireballs, shockwave ring, embers, burning scraps, smoke column, sparks, camera
  shake by distance, sound. Lasts about 3 seconds and cleans up.
- **Sounds:** rolling loop by speed, brakes, station bell, burner roar when climbing, wind, balloon hits, big explosion.
  Named entries falling back to existing sounds; ids follow after they are measured.

## Rules

`--!strict`, typed, remotes validated and rate limited on the server, no leaked connections or parts, same conventions as
the existing code. All gates of `scripts/validate.ps1` pass.

## Chosen sounds (Pro Sound Effects on Roblox, measured in Studio 2026-12-26)

| Use | Id: Start / Peak / End |
|---|---|
| RailRollLoop | 9125741937 (steel rolling): loop 1.0 to 8.8, peak 161; pitch and volume by speed |
| RailWindLoop at high speed, balloon wind | 9119462937: loop 0.5 to 17.5, peak 82, quiet |
| RailBrake | 9116799448: 4.2/126/4.93, quiet |
| StationBell | 9113584861: 0.02/306/1.09, 9113584742: 0.04/269/1.49 |
| StationWhistle (leaving, Grand Central only) | 9119628064: 0.27/79/3.69 |
| CartPlaced | 9116675967: 0.02/229/0.21 with 9125669515: 0/222/0.17 |
| BurnerLoop | 9114428740: loop 0.6 to 2.4, peak 176 |
| BalloonHit | 9113716572 (thick canvas tearing): 0.10/454/0.28 with 9113263647: 0/524/0.17 quietly |
| BalloonExplode, all at once | 9126102254: 0/709/4.74, 9114361755: 0/670/3.26 slightly later, 9113716572 at the start |
| BalloonBurning, after the blast | 9114554766: 0.8/495/4.08, quieter |
