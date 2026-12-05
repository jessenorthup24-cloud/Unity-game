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

## Getting the APK (phone only, no PC needed)
The APK is built in the cloud by **Unity Build Automation**, which signs in with your Unity account, so no license file
is needed. The free tier (200 build minutes a month) covers several builds.

1. In your phone's browser open **cloud.unity.com** (turn on "Desktop site" in the browser menu) and sign in with your Unity ID.
2. Create a project called **Backroads**, open it, and go to **DevOps → Build Automation**. Accept the free plan if asked.
3. Source control: choose **Git** (manual setup) and paste `https://github.com/jessenorthup24-cloud/Unity-game.git`.
   The repo is public, so it connects without a key or token.
4. Add a build target: platform **Android**, branch **main**, Unity version **6000.0.64f1** (or the latest 6000.0),
   project subfolder empty. Leave "Build App Bundle" off and use the default keystore.
5. In the target's **Advanced settings → Script hooks → Pre-export method** enter
   `Backroads.EditorTools.BuildScript.PreExport` (this applies IL2CPP/ARM64, landscape, the icon and signing) and save.
6. Tap **Build**. The first build takes roughly 30–45 minutes; later ones are faster.
7. When it finishes, open the build in **Build history**, download the `.apk`, open it, and allow
   "Install unknown apps" for your browser when Android asks.

For updates, start another build from the same target; new builds install over the old one.

### Optional: GitHub Actions builds
`.github/workflows/build-android.yml` can also build on every push and publish the APK under **Releases**, but it needs a
Unity license file, which can only be made with Unity Hub on a computer. Without the secrets the workflow skips itself.
If you ever have a computer handy: install Unity Hub, sign in, **Preferences → Licenses → Add → Get a free personal license**,
then add these repository secrets under **Settings → Secrets and variables → Actions**:

| Secret | Value |
| --- | --- |
| `UNITY_EMAIL` | your Unity account email |
| `UNITY_PASSWORD` | your Unity account password |
| `UNITY_LICENSE` | the full contents of `Unity_lic.ulf` (`C:\ProgramData\Unity\` on Windows, `/Library/Application Support/Unity/` on Mac) |

### Building locally instead
Open the folder in Unity Hub with Unity **6000.0.64f1** (Android Build Support module), then use the menu
**Backroads → Build Android APK**. The APK lands in `Builds/Backroads.apk`.

## Code map
- `Assets/Scripts/World` — heightfield, biomes, lakes, canyon, road network (profiles, tunnels, bridges), caves, landmarks
- `Assets/Scripts/Mesh` — flat-shaded mesh builder, terrain/props scatter, road/tunnel/landmark geometry
- `Assets/Scripts/Game` — loader, car physics, camera, sky, HUD/touch controls, audio synthesis, wildlife and weather
- `Assets/Resources/Shaders` — low-poly lit, water, sky, light halos, particles, light beams
- `Assets/Editor/BuildScript.cs` — Android settings (IL2CPP, ARM64, landscape), the cloud pre-export hook and the build entry point
- `Assets/Scenes/Main.unity` — an empty scene; the game builds itself at startup
- `Keystore/` — signing key so new builds install over old ones (store/key password `backroads-island`)
