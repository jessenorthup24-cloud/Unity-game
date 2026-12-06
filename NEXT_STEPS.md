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

1. **Jobs polish**: more than one offer per kind, a job timer or damage bonus, a salt truck for
   the icy roads, map pins on the big map, job sounds.
2. **Polish for the new controls** (see "Driving extras" below): a winch sound and drum
   animation, map pins for gas stations, trailers that remember where you left them between
   sessions, and maybe small trailers for pickups and 4x4s (Truck_032 in the pack is one).
3. **Check on the phone.** These haven't been tested on the S24 yet:
   - The new controls: button layout and reach on the S24, steering wheel and yoke feel, backing
     a cab under a trailer, winch pulls, fuel use (a tank should last about 10 minutes).
   - Planes and big rigs (build after 29): take-off from a road, flight feel, landings, the
     edge turn-back, and the stand-in engine sounds (the packs have no aircraft sounds).
   - The vehicle switch between real pack vehicles (it was only tested on the wagon locally).
   - Speed of the 4096 shadow atlas, rain particles and the thicker fog.
   - How tilt steering and horizon tilt feel.
   - Ramp jumps: landing zones, and whether any tree sits in a landing path.
4. **Possible polish**
   - The SWAP strip shows 6 vehicles at most. The garage has the rest.
   - Ramps could get a small arrow sign on the road ahead of them.

## Jobs (shipped Dec 6)

- `Jobs` (scripts/jobs.gd), from the JOBS button (top right) or its board overlay: one offer of
  each kind, one job at a time, a 140 m light pillar and a "!" minimap pin show where to go, the
  status line sits under the toasts. Paid in coins on completion.
  - HAUL (tractor cab): hitch the named parked trailer, deliver within 25 m of a place's road.
  - DUST (plane): patch of the densest forest (from the pack's tree instances), radius 110 m;
    SPRAY on and under 45 m over the ground; done at 80% of the 22 m cells.
  - SALT (plane): 6-10 markers along road above the snow line (Frostpeak Road today); fly over
    each low with SPRAY on.
  - TOW (Wrecker or Classic Tow Truck, Emergency_008/013, `"hitch_kind": "tow"`): a broken-down
    car (a `Trailer` with `"kind": "tow"`, front lifted when hitched) with hazard lights; back up
    to its nose, HITCH, tow it to Juniper Junction.
- SPRAY button replaces the winch button in planes (`Jobs.spraying`, CPU particles).
- Pack item positions come from `PackLib.positions` (the baked lists): MultiMesh transforms read
  back as zero in headless runs.
- `tools/jobs_test.gd` runs one of each job in the real world (headless) and checks the pay.

## Driving extras (shipped Dec 6, Jesse's button art in `ui/icons`)

- HUD buttons are drawn from `ui/icons/<name>.png` and `<name>_on.png` (`Hud.art_button`); the
  sheet was cut with rembg. Steering wheel / yoke: Settings > Steering wheel (`Hud.WheelCtl`;
  either-or with tilt). The yoke shows in planes: left/right banks, pull down climbs
  (`Car.pitch_in`).
- `Car`: `four_wd` (2WD = the vehicle's own fwd/rwd), `diff_lock` (open diff: an axle pushes no
  harder than its weaker wheel, so a lifted wheel stalls it), `park_brake` (GAS lets it off),
  `nos_on`/`nos_left` (5 s bottle, x1.6 push, +25% top speed, refills in 45 s while off), static
  `fuel` saved in settings (TANK_SECONDS = 600 of normal driving; empty = engine dead).
- Cruise control lives in the HUD (it drives the throttle; BRAKE cancels).
- `Fuel` (scripts/fuel.gd): the town gas station plus 7 roadside fuel stops it builds; stop on the
  forecourt, FILL UP costs coins (100 for a full tank, partial if short). 32 jerry cans on the
  roads (+25%, back after 10 min). "Back on the road" tows you with 10% if you ran dry.
- `Winch` (scripts/winch.gd): hooks the nearest tree/rock/hillside within 35 m (front, then
  back), reels at 1.6 m/s, pulls up to 1.4x the vehicle's weight. Not on planes.
- Rigs are now tractor cabs (`semi`, `boxrig`, `logger`, `tanker`, with `"hitch"` = fifth wheel)
  and four trailers (`trailer_box`, `trailer_curtain`, `trailer_logs`, `trailer_tank`), split
  by `tools/blender/export_rigs.py` (cut line per truck, prints the kingpins). `Trailers` parks
  two of each beside straight roads; back the cab under one (within 2.2 m, under 8 km/h) and
  tap HITCH (a Generic6DOF joint at the kingpin). The cab's hull stops ahead of the fifth wheel
  and the trailer's hull starts above deck height, so they can overlap. Trailer brakes follow
  the cab's BRAKE; unhitched trailers stand on their legs and freeze once still.
- Tests: `tools/tow_test.gd` (pad: reverse under, hitch, tow, turn, brake, unhitch),
  `tools/controls_shot.gd` (whole game under xvfb, screenshots of every control). Headless world
  tests must delete `user://startup_trace.txt` first, or the game waits on the crash report.

## Planes and big rigs (shipped Dec 6)

- Big rigs (Trucks & Buses.blend): now split into cabs and trailers (above). `"hull_floor"`
  flattens the bottom of the collision hull so mud flaps don't drag.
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
