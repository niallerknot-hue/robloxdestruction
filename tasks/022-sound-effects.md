# Task 022: Sound effects and timing

**Request:** "work on the sound effects now, the actual sound effects and timing, eg striking a building sometimes has no
sound effect of the strike itself"

## Causes found

1. `DestructionEngine` adds FX events only for broken parts and sends nothing for a melee hit that only does damage. A
   castle brick takes 14 sledgehammer hits, so most strikes are silent and have no dust either.
2. `SoundController` allows 16 voices and drops new ones when full. StoneHit lasts 2.9 s, so weapons with 0.25 to 0.35 s
   cooldowns fill it and later strikes are dropped.
3. `MIN_REPEAT_SECONDS` is per sound name for everybody, so another player's hit can silence yours.
4. The hit sound plays when the server's reply arrives, not when the weapon visually lands.
5. Measured in Studio (seconds): WoodHit starts at 0.213; StoneHit peaks at 0.427; Explosion starts 0.064, peaks 0.619;
   Cash starts 0.085; Swing starts 0.043 and is only 0.2 long. MetalHit and GlassBreak start at once.
6. Nothing is preloaded, so the first use of each sound is late.

## Required behaviour

**Every strike that touches something destructible makes a strike sound at the moment the weapon lands. No exceptions.**

- **Strike (your own melee):** play it locally at the contact point of the swing animation, without waiting for the
  server. At contact, find what is hit with the same sphere the server uses (position, radius, registered destructible
  parts that are not broken) and choose the sound by the nearest part's material. Terrain, paths or other solid ground in
  the way: a dull thud. Nothing: only the whoosh. Put the contact time in one shared function used by the animation, the
  sound, the shake and the dust, so they can't drift apart.
- **Strike (other players, siege):** from the server's event. The engine also sends an event when a hit does damage but
  breaks nothing: extend `DestructionFxEvent` in a small, typed way (for example one event with `Count = 0` at the nearest
  damaged part). Show a small chip puff for it. Never play your own strike twice.
- **Break layer:** on top of the strike when parts break: splinter, crumble, shatter or clang by material, louder and
  fuller with `Count`. For your own attack never earlier than the contact moment.
- **Collapse layer:** a low rumble when many parts go at once or a structure falls, at most one per place every 1.5 s.
- **Weapon character:** hammers, axe, jackhammer, chainsaws, dynamite launcher and plasma each have their own swing or
  fire sound. Chainsaws and jackhammer run as a loop while attacking, with a short fade at the end, and stop on unequip,
  death, sitting in an engine or leaving. Loops follow the player.
- **Siege:** release sound, whistle or whoosh, impact timed to the projectile's landing, wood creak while driving (quiet),
  ram thud at contact.
- **Money** chime quieter, and rate limited so it never masks strikes.

## Sound system

- `SoundData`: each entry has a list of variants `{ Id, Start }` where `Start` skips leading silence (set `TimePosition`
  so that it works reliably after loading), volume, pitch range, maximum length with a short fade out, priority, and
  maximum simultaneous copies.
- Voice limits by priority: your own strikes always play. When full, stop the least important, oldest voice; never drop a
  strike. Cap total voices at about 24.
- Repeat limit per sound **and** source, not global. Never repeat the same variant twice in a row.
- Preload everything at start without delaying the game. If a sound fails to load, use another variant or a fallback.
- Distance roll-off sensible for the bigger map. Mute still silences everything, loops included.
- Add a debug counter, off by default (`SoundController.GetStats()`): requested, played, dropped, by name. The live test
  uses it.

## Rules

`--!strict`, typed, validated remotes, no new per-frame work beyond what a running loop needs, no leaked sounds or
connections. All gates of `scripts/validate.ps1` pass.

## Chosen sounds

All from the Pro Sound Effects library on Roblox (creator 7462895450) except where marked. Loaded and measured in Studio
on 2026-12-26 with about 0.02 s resolution. `Start` trims the lead-in so the attack lands within about 0.03 s. `Peak` is
the measured loudness: use it to level variants against each other (`Volume` can go above 1 for quiet files). `End` is
where it has faded: fade out there.

| Name | Id: Start / Peak / End |
|---|---|
| StoneHit | 9113225476: 0.05/701/0.70, 9113225486: 0.07/862/0.70, 9113225186: 0.09/629/0.51, 9118617342: 0.09/826/0.58 |
| DirtHit | 9118616114: 0.06/166/0.12, 9118616398: 0.03/203/0.10, 9118616650: 0.06/135/0.12, 9118616704: 0.15/297/0.22 |
| WoodHit | 9126267420: 0/164/0.19, 9120885468: 0/263/0.26, 9113225986: 0.07/469/0.72, 9113225734: 0.09/349/0.36, 9120888980: 0/293/0.12 |
| AxeChop (wood, for the axe) | 9120808574: 0/205/0.12, 9120809592: 0/128/0.08 |
| MetalHit | 9119072660: 0/699/0.30, 9119072674: 0/427/0.34, 9125672726: 0/240/0.23, 9116673678: 0.01/844/0.68 |
| GlassBreak | 124695435769496 (already used, not PSE): 0.02/606/1.09, 9114592102: 0.71/173/1.24, 9114592103: 0.60/194/1.28 |
| WoodBreak | 9120801707: 0.17/295/0.47, 9120826936: 0.06/528/0.94, 9120801590: 0.02/447/0.77 |
| StoneBreak | 9118693444: 0.40/667/2.03, 9118588165: 0.09/240/0.94, 9118587494: 0.20/216/0.83, 9118608146: 0/100/0.26 |
| Collapse | 9120479801: 0.02/539/3.29, 9118657617: 0.23/155/2.92, 9118657619: 0.32/134/3.12; add 9120828393: 0.17/424/2.09 for timber buildings |
| WhooshHeavy | 9120728815: 0.08/304/0.23, 9120728883: 0.10/313/0.23, 9120729007: 0.08/245/0.23, 9120742716: 0.04/378/0.34 |
| WhooshLight | 9120972321: 0.07/124/0.15, 9120972323: 0.07/55/0.13 |
| DynamiteFire | 9116973607: 0/265/0.79, 9116973611: 0/269/0.62 |
| PlasmaFire | 9116236630: 0.38/262/0.85, 9116235979: 0.40/208/0.88 |
| BallistaFire | 9114001369: 0.03/164/0.13 with 9114001863: 0.03/173/0.21, layered under CatapultFire at low volume |
| CatapultFire (also trebuchet, lower pitch) | 17283613561 (Roblox account): 0/311/1.15 |
| BallistaImpact | 9113998001: 0.03/213/0.10 plus WoodHit or StoneHit |
| BoulderImpact | 9118584349: 0/273/0.79, 9118585250: 0/261/2.56, 9118584627: 0/181/1.36 |
| ChainsawLoop | 9113764695: loop region 0.30 to 1.70, peak 29 (quiet, needs high volume) |
| JackhammerLoop | 9125365589: loop region 0.55 to 1.55, peak 90 |
| CreakLoop | 9126282474: loop region 0.50 to 4.80, peak 214, play quietly |
| Cash | 9113849651: 0.02/254/0.60, quiet |

Loop regions: `Sound.PlaybackRegionsEnabled` with `LoopRegion` and `PlaybackRegion`. Explosion, Click, Fanfare, Ambience,
Water and Music keep their current files; Explosion starts at 0.05.
