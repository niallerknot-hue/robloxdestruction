# Brief for Hermes: publish Destruction Village

**Goal:** put the current build, store page and images on the existing Roblox game, test it live while it is still
private, then stop and let the owner decide whether to make it public.

Read first: your skill `roblox-creator-assets` (`references/experience-setup-and-settings.md`), and if you need it, the
archived `roblox-release-readiness` skill. Written 2026-12-28. Where Roblox's pages differ from this brief, follow the
page and say so in your report.

> **Out of date, do not publish from this brief yet.** Task 027 replaced the weapons, the village and the prices, and
> added a hireable crew. The images in `marketing/`, the store text and the live test steps need redoing first. See
> `reports/027-medieval-rework.md`.

## 1. Facts already checked: don't work these out again

| Item | Value |
|---|---|
| Project | `C:\Users\Niall\Documents\Roblox Games\Destruction Village` |
| Game (universe) ID | `10770492084`. It already exists: update it, never create a new one |
| Start place ID | Not known. Read it from the game's Places page in Creator Hub |
| Owner account | `niallerknot` (user 47699153) |
| Public status | Roblox's public API returned no title or details for it on 2026-12-28, so it is probably private. Confirm in Creator Hub |
| Icon | Roblox's default placeholder |
| Build | `rojo build default.project.json`. The code creates the map when a server starts, so the file is small (about 350 KB) |
| Code checks | All gates passed on 2026-12-27 |
| Version control | The newest work (tasks 024 and 025) may be uncommitted. **Build from the working folder, not from a fresh clone of GitHub** |

**Tested in Studio with one player only.** Never tested: more than one player, phones, gamepads, sounds by ear, real
Robux purchases, and vehicle upgrades surviving leaving and rejoining.

## 2. Rules

**Only the owner does these. Stop and ask:**
- Signing in, passwords, 2-Step Verification, age or ID checks, CAPTCHAs.
- Creating an API key, and typing it anywhere.
- Paying anything, in Robux or money, including publishing or review fees and subscriptions.
- Accepting terms or agreements.

**Get a clear yes in chat right before each of these:**
1. Publishing the build over the current start place.
2. Saving the store page text and images.
3. Submitting the content questionnaire (show every answer first).
4. Taking the old passes off sale.
5. Restarting servers.
6. Making the game public, or changing its audience. **A yes to anything else does not cover this.**

**Don't:**
- Edit `src/`, commit, push, or change prices or product IDs. Report problems instead.
- Overwrite `build/game.rbxl`, or touch any Studio window that is already open. The owner may have it open.
- Buy anything, even as a test.
- Print, log or save an API key inside the project.

## 3. Steps

### Step 1: Build a release file

```powershell
$env:Path = "$env:USERPROFILE\.rokit\bin;" + $env:Path
rojo build default.project.json -o build/release.rbxl
stylua --check src
selene src
```

All three must succeed. Don't run `scripts/validate.ps1` while the owner has `build/game.rbxl` open, because it
overwrites that file. If it isn't open, run it too: it adds the type check.

### Step 2: Look before changing anything

In Creator Hub, open the game and write down: start place ID, current name, audience, content rating, maximum players,
playable devices, whether "Enable Studio access to API services" is on, and the latest place version number. That version
is the way back if something goes wrong.

### Step 3: Publish the build (needs yes 1)

Keep the game private. Use whichever route the owner prefers:

**A. The owner publishes from Studio (simplest, no key).** They open `build/release.rbxl`, choose File > Publish to
Roblox As, and pick the existing Destruction Village place. You then check the version number went up.

**B. Open Cloud.** The owner creates a key limited to this one game, with a short expiry, and saves it in a file outside
the project. Read it from that file.
- Roblox's current guide: `PATCH https://apis.roblox.com/assets/v1/assets/{placeId}`, header `x-api-key`, form field
  `request={"assetId": PLACE_ID, "assetType": "Place", "published": true}` and
  `fileContent=@build/release.rbxl;type=application/octet-stream`. Scope `universe:publish`. It returns an operation:
  check `GET https://apis.roblox.com/assets/v1/operations/{operationId}` until `done` is true, and confirm `isPublished`.
- Guide: https://create.roblox.com/docs/cloud/guides/usage-place-publishing
- Your notes use the older `/universes/v1/.../versions?versionType=Published` address with `universe-places:write`. Use
  it only if the current one fails, and say which one worked.
- Ask the owner to delete the key afterwards.

### Step 4: Store page (needs yes 2)

**Name:** `Destruction Village`

**Genre:** Simulation if it fits the choices offered, otherwise Action. Tell the owner the options you saw.

**Description** (under the 1,000 character limit in your notes):

```text
Smash an English village to pieces, brick by brick! Swing hammers, launch dynamite and bring down a giant castle.

🔨 Walls break into real bricks. Hit a building again and again until it collapses
💰 Earn dollars for everything you destroy, then buy bigger weapons
🏰 Storm Castle Greywall with rams, ballistas, catapults and trebuchets
🎈 Fly the hot air balloon and drop rocks, powder kegs and bombs
🚂 Ride the railway around the whole map in a cart with its own gun
🚤 Explore the lake, river dock, market town and watchtower hills
📜 Complete contracts, claim daily rewards and rebirth for bonus earnings

Wrecked buildings rebuild themselves, so there is always something left to destroy.
```

**Images**, all in `marketing/`:

| Slot | File | Size |
|---|---|---|
| Icon | `icon-512.png` (`icon-1024.png` is a larger copy) | 512 x 512 |
| Thumbnail 1, the main banner | `thumbnail-1-banner.png` | 1920 x 1080 |
| Thumbnail 2 | `thumbnail-2-castle-siege.png` | 1920 x 1080 |
| Thumbnail 3 | `thumbnail-3-hammer.png` | 1920 x 1080 |
| Thumbnail 4 | `thumbnail-4-rail-cart.png` | 1920 x 1080 |
| Thumbnail 5 | `thumbnail-5-castle-and-market.png` | 1920 x 1080 |

Roblox has no separate banner: the first thumbnail does that job. Keep this order. `spare-banner-no-title.png` is a
spare, so don't upload it. Images stay hidden from others until Roblox approves them.

### Step 5: Settings

- **Maximum players:** suggest 12 for now, because only one player has been tested. Ask the owner.
- **Devices:** suggest computer, phone and tablet. Ask about console, since gamepads are untested. Leave VR off.
- When a settings call replaces the whole record, read it first and send every field back.

### Step 6: Content questionnaire (needs yes 3)

Suggested answers, taken from the code. The owner must confirm them, because they are the owner's statement to Roblox.

| Topic | Answer |
|---|---|
| Violence | Yes, against objects only: buildings, scenery and an unoccupied or piloted balloon. Frequent, unrealistic. Weapons do not damage players, and there are no enemies |
| Blood, gore, fear, sexual content, crude humour, strong language | None |
| Alcohol and other substances | No use shown. Mention to the owner that one building is named "The Red Lion Tavern" |
| Gambling, paid random items | None |
| Digital purchases | Yes: four in-game cash packs, sold for Robux |
| Social hangout, player-made content, AI chat, media sharing | None |

Report the rating it gives. Don't change answers to reach a lower one.

### Step 7: Old passes (needs yes 4)

The game now sells only cash packs for Robux. These 15 passes are still on sale on Roblox and should come off sale. Don't
delete them: anyone who owns one still gets the item in the game.

| Type | Passes |
|---|---|
| Weapons | Spiked Sledge 2029166261, Iron Demolisher 2029628260, Heavy Sledge-Axe 2029556255, Industrial Jackhammer 2029280263, Dual Chainsaws 2028710268, Dynamite Launcher 2029922261, Plasma Annihilator 2029562268 |
| Finishes | Pure Gold 2028500272, Molten Magma 2029034268, Void Obsidian 2030108260, Cosmic Galaxy 2029340258 |
| Auras | Dollar Shower 2029172263, Electric Storm 2028830266, Inferno Blaze 2029034269, Shadow Rift 2030648258 |

Leave these four products on sale: $5,000 Cash 3718210185 (49 Robux), $25,000 Cash 3718210329 (199), $100,000 Cash
3718210379 (599), $500,000 Cash 3718210435 (1,499).

### Step 8: Restart old servers (needs yes 5)

Creator Hub > the game > Configurations > Server management > Restart Servers. An old server can lose the new save data,
so do this straight after publishing, even if nobody seems to be playing.

### Step 9: Live test while private

The owner plays this; you give them the list and record the answers.

1. The game loads, the hammer is in hand, and buildings break and pay dollars.
2. Buy a weapon and one cart, boat or balloon upgrade. Leave, **wait a minute**, rejoin: both are still there.
3. Sounds play: strikes, explosions, train, balloon.
4. On a phone: buttons fit, and swinging, driving and the shop all work.
5. With a second account in the same server: both can destroy things, and both see the same damage.
6. The shop offers only the four cash packs for Robux. A real purchase can only be checked by someone choosing to buy one.
7. Press F9 and check the server log for red errors.

If 1, 2 or 7 fails, stop. Offer to restore the version from Step 2, and report.

### Step 10: Going public (needs yes 6)

Don't do this until Step 9 is answered. Tell the owner what Creator Hub says is needed, using the live page:

- **Ages 16+ and trusted friends:** an age-checked account in good standing, plus the first content question.
- **All ages:** also 2-Step Verification, the full questionnaire, either a Roblox subscription held for two months or a
  refundable 1,000 Robux fee, and an evaluation period with real players. Roblox's own pages disagree on some details.

Suggest starting with playtesters or friends. The owner chooses, and handles any fee or ID check themselves.

## 4. Finished means

Report back with evidence for each:

- Place version number before and after, and which publishing route worked.
- Store page re-read after saving: name, description, icon and thumbnail status (pending or approved).
- Content rating given, and the answers sent.
- Each old pass: on or off sale.
- Current audience: private, playtesters, friends or public.
- Step 9 answers, one by one. Write "not tested" where nobody checked.
- Anything that needed the owner, and anything you skipped.
