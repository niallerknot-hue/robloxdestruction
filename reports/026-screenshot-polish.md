# Report 026: Polish from the store screenshots

**Result:** pass. All five `validate.ps1` gates pass. Tested live in Studio on 2026-12-28 with one player, in a test copy
with a shorter day.

| Change | Result |
|---|---|
| Shop signs were blank | Now read Blacksmith, The Red Lion, Bakery and General Store |
| Lettering stayed switched on after its sign broke | Hidden with the sign: seven faces on six signs broken and checked |
| Lamps glowed at midday | Plain glass by day (41 lanterns, 5 station lamps), glowing at night. Braziers and forges still burn all day |
| Explosions looked like a clear bubble | Now a burst of flame and smoke that grows with the blast. 60 fps median, 54 slowest 1%, with and without five blasts a second |
| Sign lettering touched the board edges | Small margin added |

Sign lettering is shared: `RailKit.Letter`, also used by the shops and the Siege Yard.

## Not tested

Lettering coming back when a building regenerates, more than one player, phones. The store images were taken before this,
so a few lamps in them glow by day.
