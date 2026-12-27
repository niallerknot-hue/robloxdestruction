# Report 019: Siege engines and second pass (tasks 019 and 020)

**Result:** pass, with the items under "Not tested" open. All five `validate.ps1` gates pass.

Playtested live in Roblox Studio on 2026-12-26 from local copies with in-memory saves, extra dollars, and hooks to
simulate a Robux receipt. The expiry check used a 9 second rental.

| Check | Result |
|---|---|
| Bad ids, NaN, wrong types, summoning without renting | Refused, no dollars taken, nothing fired |
| Renting | Right price taken; dollar rentals stop at 60 minutes per engine |
| Clock | Runs only while the engine is out; unchanged while packed away |
| Simulated receipt | Adds 15 minutes; a repeat adds nothing; an unknown product is refused; may pass the dollar cap |
| Ballista, catapult, trebuchet | Hit near the aim point, or the first wall in the way; break castle walls |
| Battering ram | Breaks walls; drove from the village to the market along the road; reverses |
| Rental ends while seated | Player stands on the ground with their normal weapon |
| Death while seated | Engine removed, time kept, normal weapon after respawn |
| Aiming ring, camera, store tab, countdown | Seen working with a mouse |

## Earnings measured, used for prices

| Engine | Dollars per minute | Rent per minute (2 minute rental) |
|---|---|---|
| Battering ram | about 1,700 (poor run: it drove past the wall) | 1,000 |
| Ballista | 7,700 at random market targets, more against the castle | 6,000 |
| Catapult | 33,600 at the castle, with combos | 14,000 |
| Trebuchet | 16,600 at the market; one castle shot paid 3,636 | 18,000 |

These are single short runs. Prices are in `src/shared/SiegeData.luau`.

## Second pass

Fixed: props near spawn could never regenerate; beams from the wrong player; low crosshair on touch and gamepad; lantern
light limit; lamp posts counting as buildings; dark nights; river running along the map edge; crude village lamps and one
blocking a door; log pile and crates overlapping; bare barnyard; portcullis; steep bank by the road; cramped phone
buttons; hidden scrollbars; Daily and Rebirth opening the same view.

## Not tested

- Phone layout and controls, and gamepad, since these changes.
- More than one player at a time, including the beam fix.
- Real Robux purchases and real DataStore saves.
- Sounds by ear.
- The regeneration fix at spawn.
- Driving through the castle gate (the route scan found 12 studs of height; the trebuchet will clip the arch).
