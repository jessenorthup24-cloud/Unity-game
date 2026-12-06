# Backroads: where things stand and what's next

Handoff notes, last updated Dec 6, 2026.

## Where things stand

Backroads is a Godot 4.5.2 Android game on the Compatibility renderer, played on a Galaxy S24 Ultra.
Every push to `main` builds an APK in CI and publishes it as a `build-N` release, and the in-game
updater installs the newest one. Add `[skip ci]` to a commit message (as for docs) to skip a build.

Shipped on Dec 6 (builds 17 to 29):
- New signing key (build-17). It is kept encrypted as `signing_key.bin`. Never delete or replace it,
  or every installed copy will need a reinstall.
- Map fixes, coins (about 840, worth 10 each), car shop, cartoon shading without outlines.
- Sharper shadows, changing weather (rain, storm, fog, wet roads), distance haze.
- Glass HUD in the Outfit font, coin counter, on-screen TC button, fixed tilt steering, tilt
  sensitivity and horizon-tilt settings.
- High graphics on by default, with a one-time migration. A crash at startup now drops to safe graphics
  for one session only, and full quality comes back after 3 minutes of play.
- Much thicker distance fog, strongest in the mountains (`scripts/sky.gd`, `shaders/common.gdshaderinc`).
- 22 jump ramps (`scripts/ramps.gd`): kickers beside straight roads, facing the traffic on that side,
  and big ones in the desert, with coins over each landing.
- Switch vehicles mid-drive: the SWAP button (above TC) opens a strip of owned vehicles, most recent
  first, without pausing. `Game.morph_vehicle` calls `Car.morph_to`, which keeps position, heading and
  speed and plays the transform: the old body spins out, the new one grows in, with a flash, shockwave
  rings, a whoosh and an FOV kick.

## Next steps

1. **New controls (requested Dec 6).** Jesse sent a button sheet (steering wheel, 2WD/4WD, diff
   lock, winch, hitch, parking brake, NOS, cruise control, fuel pump and more) and asked for:
   steering-wheel control option, 2WD/4WD switch, locked/unlocked differential, hitch for semis
   and pulling trailers, a winch every vehicle can use (like "Off The Road"), a parking brake that
   holds on hills, NOS as a toggle, cruise control, and limited fuel that needs refueling.
2. **Check on the phone.** These haven't been tested on the S24 yet:
   - Planes and big rigs (build after 29): take-off from a road, flight feel, landings, the
     edge turn-back, and the stand-in engine sounds (the packs have no aircraft sounds).
   - The vehicle switch between real pack vehicles (it was only tested on the wagon locally).
   - Speed of the 4096 shadow atlas, rain particles and the thicker fog.
   - How tilt steering and horizon tilt feel.
   - Ramp jumps: landing zones, and whether any tree sits in a landing path.
3. **Possible polish**
   - The SWAP strip shows 6 vehicles at most. The garage has the rest.
   - Ramps could get a small arrow sign on the road ahead of them.

## Planes and big rigs (shipped Dec 6)

- Big rigs `semi`, `boxrig`, `logger`, `tanker` (Trucks & Buses.blend): about 9 t, soft springs,
  diesel. `"hull_floor"` flattens the bottom of the collision hull so mud flaps don't drag.
- Planes `bushplane`, `biplane`, `warbird`, `stealth` (Aircraft.blend), exported with
  `tools/blender/export_aircraft.py` (everything merged into `Body`; give the nose heading per
  plane; it prints the `"gear"` rows for the catalog). Flight lives in `Car._plane_physics`: GAS is
  thrust, steering banks, DRIFT (labelled UP) pulls up, BRAKE (DOWN in the air) pushes down,
  hands off levels out, the nose drops in a stall, ceiling = highest ground + 220 m, autopilot
  turn-back 260 m inside the world edge. Brakes act on the main gear only. Planes never send
  `landed`, so no air coins, and no speed-run coins while airborne.
- `tools/flight_test.gd` flies every plane on a test pad (take-off, cruise, turn, stall, loop,
  inverted recovery, landing, edge, taxi). Pack aircraft that sit at showcase angles or have
  their gear up (Aircraft_010, 015, 021, 023, 031) were skipped.
- Icons: `xvfb-run godot --path . --script res://tools/thumbs.gd -- id,id` renders only those.

## Working on it

- Constraints: keep it smooth on the S24 with the Compatibility renderer. Don't use full-screen
  depth-texture passes; one drew broken lines on all the terrain on his phone in build 20.
- Licensed assets (vehicles, sounds, packs, animals) only exist inside the encrypted
  `private_assets.bin`. CI unpacks them with the `ASSETS_KEY` secret. Locally, only the code-built
  "classic" wagon is drivable.
- Local tools (run from the repo root, with Godot 4.5.2):
  - `godot --headless --path . --import` refreshes the class cache after adding a `class_name` or assets.
  - `tools/route_test.gd` load-tests the scripts.
  - `tools/shot.gd` renders world screenshots from set views (`SHOT_RAMPS=1`, `SHOT_COINS=1`,
    `SHOT_WEATHER`, `SHOT_TOON`).
  - `tools/hud_shot.gd` boots the game and saves HUD, menu, garage, map, tilt, swap-strip and
    transform frames.
- Settings live in `user://settings.cfg` (`scripts/settings.gd` DEFAULTS); coins and owned vehicles
  are in `scripts/wallet.gd`.
