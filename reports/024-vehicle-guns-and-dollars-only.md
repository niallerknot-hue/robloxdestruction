# Report 024: Dollars only, vehicle guns and upgrades

**Result:** pass, with the items under "Not tested" open. All five `validate.ps1` gates pass. Playtested live in Studio on
2026-12-27 with one player and test dollars.

| Check | Result |
|---|---|
| Robux | Only the four cash packs show a Robux price; pass owners still get their items on joining |
| Buying upgrades | Right price once per level; repeats, skipped levels and bad ids refused |
| Cart gun | Hits where the mouse points; holding fires at the set rate; HUD buttons other than Fire don't shoot |
| Cart at 62 | Lap in 40.7 s, at most 0.13 studs off the track, 56 to 61 fps while firing |
| Boat at 34 | Reaches full speed on the lake, stops at the bank, gun stays fixed to the bow |
| Cheating | Spam limited to the fire rate; bad targets and firing on foot do nothing |
| Balloon | Fully upgraded cart gun: 494 a hit, down in 16.4 s |
| Weapons | Put away at the helm, given back after |

Fixed in testing: the hand weapon could stay in hand at a boat's helm.

## Not tested

More than one player, phones, gamepads, sounds by ear, upgrades surviving a real save and rejoin, pass owners who aren't
the game's creator, boats against piers at full speed.