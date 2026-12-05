# Backroads — a low-poly road trip

A mobile-first (landscape, built for the Galaxy S24 Ultra) open-world driving game made in **Unity 6 (6000.0.64f1)**.
Everything — the island, roads, caves, buildings, the car, the sky, the sound — is generated in code at startup, so the
repo has no art assets besides the app icon.

## The island (≈1.7 km across)
- **Painted Desert** — saguaros, mesas with layered red strata, blowing sand and rolling tumbleweeds
- **Red Rock Canyon** — the highway runs the floor of a terraced gorge under **Sun Arch**
- **Crystal Cave** — drive straight through Table Mesa past glowing crystals
- **Lucky Strike Mine**, **Crash Site** in the **Singing Dunes**, **Rattlesnake Diner** with a neon sign
- **Juniper Junction** village, **Sunny Acres** farm (windmill, silo, cows), **Gull Point** lighthouse with a sweeping beam
- **Mirror Lake** with a cabin and dock, **Pinecone Camp** campfire, **Fire Lookout**, deer and birds in the **Whispering Woods**
- **Frostpeak Range** — snowy switchbacks, **Powder Lodge** with a working chairlift, **Frozen Lake** (it's slippery),
  **Summit Observatory**, **Blue Ice Cave** and the 300 m **Frostpeak Tunnel**
- **Windy Ridge** wind farm and the blinking **Ridge Radio Tower**
- Full day/night cycle: sunsets, stars, moonlight, street lamps, glowing windows, headlights that light the road

21 places to discover. Found places become fast-travel points on the map.

## Controls
- Left thumb: ◀ ▶ steering (or switch to **tilt steering** in the menu)
- Right thumb: **GAS**, **BRAKE** (hold when stopped to reverse), **DRIFT** (handbrake)
- Top right: camera (chase / far / hood / cinematic), headlights (auto / on / off), time skip, menu
- Drag anywhere else on screen to look around. Map button under the minimap.
- Keyboard in the editor: WASD / arrows, Space = drift, C camera, L lights, M map, T time, R reset, Esc menu

## Getting the APK
Every push to `main` runs **.github/workflows/build-android.yml**, which builds the APK with GameCI and publishes it under
**Releases** (`https://github.com/jessenorthup24-cloud/Unity-game/releases/latest`). Open that page on your phone,
tap `Backroads.apk`, and install.

### One-time setup: Unity license secrets
Unity needs a (free) Personal license to build. Add three repository secrets under
**Settings → Secrets and variables → Actions → New repository secret**:

| Secret | Value |
| --- | --- |
| `UNITY_EMAIL` | your Unity account email |
| `UNITY_PASSWORD` | your Unity account password |
| `UNITY_LICENSE` | the full contents of your `Unity_lic.ulf` file |

To get `Unity_lic.ulf`: install Unity Hub, sign in, go to **Preferences → Licenses → Add → Get a free personal license**.
The file is then at `C:\ProgramData\Unity\Unity_lic.ulf` (Windows) or `/Library/Application Support/Unity/Unity_lic.ulf` (Mac).
Open it in a text editor and paste everything into the secret. Then go to **Actions → Build Android APK → Run workflow**
(or push any commit). The first build takes ~30–45 minutes.

### Building locally instead
Open the folder in Unity Hub with Unity **6000.0.64f1** (Android Build Support module), then use the menu
**Backroads → Build Android APK**. The APK lands in `Builds/Backroads.apk`.

## Code map
- `Assets/Scripts/World` — heightfield, biomes, lakes, canyon, road network (profiles, tunnels, bridges), caves, landmarks
- `Assets/Scripts/Mesh` — flat-shaded mesh builder, terrain/props scatter, road/tunnel/landmark geometry
- `Assets/Scripts/Game` — loader, car physics, camera, sky, HUD/touch controls, audio synthesis, wildlife and weather
- `Assets/Resources/Shaders` — low-poly lit, water, sky, light halos, particles, light beams
- `Assets/Editor/BuildScript.cs` — Android settings (IL2CPP, ARM64, landscape) and the build entry point
- `Keystore/` — signing key so new builds install over old ones (store/key password `backroads-island`)
