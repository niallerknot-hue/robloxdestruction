# Report 023: Railway and hot air balloon

Status: review. All gates of `scripts/validate.ps1` pass.

## Built

- One loop of 2,531 studs with eight stations: Grand Central, River Dock, South Green, Mirror Lake, Castle Greywall,
  Kingsgate Market, Watchtower Hills, Siege Yard.
- Free rail carts from the counter in Grand Central; placed on the track with a preview; four seats; forward, stop, back.
- Hot air balloon for 12 on a field beside the plaza; 40,000 health, at most 10,000 per hit, new one 5 s after it explodes.
- Siege engines roll over any track that lies on the ground (`LowStep` attribute).

## Tested live in Studio, one player

- Spawn to counter on foot 12 s; cart collected with E, placed with a click, driven with the on-screen button.
- Full lap 60 s; never more than 0.13 studs off the track; all eight arrival names shown; stop, reverse, pick up; weapon
  given back.
- Balloon: up, down, forward, backward, turn, height limit, landing by itself, standing riders steady.
- Four plasma hits destroy it; respawn 5.00 s; no damage from its own riders; no firing from the helm.
- Passenger blown up at y 183 lands with full health.
- Trebuchet crosses both level crossings and plain track.
- 60 fps at every station.

## Not tested

- More than one player: passengers in carts, a full basket, how others see the movement, two carts passing.
- Phones and gamepads. Sounds by ear.
- The counter's E prompt by eye (Studio's screenshots leave it out; Roblox reports it as shown).
- Carts or balloon abandoned until they return; leaving the game or dying while aboard.
- Hitting castle towers with the balloon.
