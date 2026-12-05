using System;
using System.Collections;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;
using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads
{
    /// <summary>Generated data handed from the worker thread to the main thread.</summary>
    public class WorldData
    {
        public ChunkData[] chunks;
        public List<RoadPiece> roads = new List<RoadPiece>();
        public List<KeyValuePair<Road, RoadPiece>> roadOwners = new List<KeyValuePair<Road, RoadPiece>>();
        public List<KeyValuePair<Tube, Structure>> tubes = new List<KeyValuePair<Tube, Structure>>();
        public List<Structure> structures;
        public List<MeshBuilder> clouds;
        public Color32[] map;
        public int mapSize = 512;
    }

    public static class Bootstrap
    {
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Init()
        {
            if (UnityEngine.Object.FindAnyObjectByType<Game>() != null) return;
            var go = new GameObject("Backroads");
            go.AddComponent<Game>();
        }
    }

    /// <summary>Owns the whole session: loading, spawning, discoveries, respawns.</summary>
    public class Game : MonoBehaviour
    {
        public static Game I;
        public CarController car;
        public CameraRig rig;
        public SkyController sky;
        public Hud hud;
        public WorldRuntime world;
        public GameAudio audioSys;
        public AmbientLife ambient;
        public Camera cam;
        public Texture2D mapTex;
        public bool ready;

        LoadingScreen loading;
        volatile float progress;
        volatile string stage = "Preparing";
        string error;
        float stuckTimer, underwaterTimer;
        readonly HashSet<string> found = new HashSet<string>();

        void Awake()
        {
            I = this;
            DontDestroyOnLoad(gameObject);
            Application.targetFrameRate = 60;
            QualitySettings.vSyncCount = 0;
            Screen.sleepTimeout = SleepTimeout.NeverSleep;
            Screen.autorotateToPortrait = false;
            Screen.autorotateToPortraitUpsideDown = false;
            Screen.autorotateToLandscapeLeft = true;
            Screen.autorotateToLandscapeRight = true;
            Screen.orientation = ScreenOrientation.AutoRotation;
            Input.multiTouchEnabled = true;
            ApplyQuality();
            Time.fixedDeltaTime = 1f / 60f;
            Physics.defaultSolverIterations = 8;
            if (Application.platform == RuntimePlatform.WindowsServer && Time.frameCount < 0) Haptics.PermissionAnchor();
        }

        public static void ApplyQuality()
        {
            bool hq = Settings.HighQuality;
            QualitySettings.shadows = ShadowQuality.All;
            QualitySettings.shadowResolution = hq ? ShadowResolution.High : ShadowResolution.Medium;
            QualitySettings.shadowDistance = hq ? 90f : 55f;
            QualitySettings.shadowCascades = 1;
            QualitySettings.shadowProjection = ShadowProjection.StableFit;
            QualitySettings.pixelLightCount = 2;
            QualitySettings.antiAliasing = hq ? 4 : 2;
            QualitySettings.anisotropicFiltering = AnisotropicFiltering.Disable;
            QualitySettings.lodBias = 1f;
            QualitySettings.softParticles = false;
            QualitySettings.realtimeReflectionProbes = false;
            // render at ~1080p on high-res phones (S24 Ultra QHD+ is 1440p)
            int h = Display.main.systemHeight > 0 ? Display.main.systemHeight : Screen.height;
            int w = Display.main.systemWidth > 0 ? Display.main.systemWidth : Screen.width;
            int target = hq ? 1080 : 900;
            int shortSide = Mathf.Min(w, h);
            if (shortSide > target)
            {
                float s = target / (float)shortSide;
                Screen.SetResolution(Mathf.RoundToInt(w * s), Mathf.RoundToInt(h * s), FullScreenMode.FullScreenWindow);
            }
        }

        void Start()
        {
            Mats.Init();
            SetupCamera();
            loading = LoadingScreen.Create();
            StartCoroutine(Load());
        }

        void SetupCamera()
        {
            var camGo = new GameObject("Main Camera");
            camGo.tag = "MainCamera";
            cam = camGo.AddComponent<Camera>();
            cam.nearClipPlane = 0.3f;
            cam.farClipPlane = 1300f;
            cam.fieldOfView = 60f;
            cam.clearFlags = CameraClearFlags.Skybox;
            cam.allowHDR = false;
            cam.allowMSAA = true;
            cam.depthTextureMode = DepthTextureMode.None;
            camGo.AddComponent<AudioListener>();
            RenderSettings.skybox = Mats.Sky;
            RenderSettings.fog = false;
            RenderSettings.ambientMode = AmbientMode.Trilight;
            camGo.transform.position = new Vector3(0, 120, -500);
            camGo.transform.LookAt(new Vector3(0, 40, 0));
            var sunGo = new GameObject("Sun");
            var sun = sunGo.AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.shadows = LightShadows.Soft;
            sun.shadowStrength = 0.72f;
            sun.shadowBias = 0.06f;
            sun.shadowNormalBias = 0.5f;
            sun.renderMode = LightRenderMode.ForcePixel;
            RenderSettings.sun = sun;
            sky = sunGo.AddComponent<SkyController>();
            sky.sun = sun;
            sky.Apply();
        }

        IEnumerator Load()
        {
            var data = new WorldData();
            int chunkCount = World.ChunkCount * World.ChunkCount;
            int chunksDone = 0;
            var task = Task.Run(() =>
            {
                try
                {
                    stage = "Raising the island";
                    World.Generate((p, s) => { progress = p * 0.5f; stage = s; });
                    progress = 0.12f; stage = "Planting forests";
                    data.chunks = new ChunkData[chunkCount];
                    Parallel.For(0, chunkCount, idx =>
                    {
                        data.chunks[idx] = TerrainMesher.BuildChunk(idx % World.ChunkCount, idx / World.ChunkCount);
                        int d = Interlocked.Increment(ref chunksDone);
                        progress = 0.12f + 0.45f * d / chunkCount;
                    });
                    stage = "Paving roads";
                    foreach (var r in Roads.All)
                        foreach (var pc in RoadMesher.Build(r)) { data.roads.Add(pc); data.roadOwners.Add(new KeyValuePair<Road, RoadPiece>(r, pc)); }
                    progress = 0.62f; stage = "Digging caves";
                    foreach (var t in Tubes.All) data.tubes.Add(new KeyValuePair<Tube, Structure>(t, TubeMesher.Build(t)));
                    progress = 0.68f; stage = "Building landmarks";
                    data.structures = Locations.BuildAll();
                    data.clouds = Locations.Clouds(42);
                    progress = 0.72f; stage = "Drawing the map";
                    data.map = MapGen.Paint(data.mapSize);
                    progress = 0.75f;
                }
                catch (Exception e) { error = e.ToString(); }
            });
            while (!task.IsCompleted)
            {
                loading.Set(progress, stage);
                yield return null;
            }
            if (error != null)
            {
                Debug.LogError(error);
                loading.Set(0f, "Something went wrong building the world:\n" + error.Substring(0, Mathf.Min(300, error.Length)));
                yield break;
            }

            loading.Set(0.76f, "Placing everything");
            yield return null;
            var wgo = new GameObject("World");
            world = wgo.AddComponent<WorldRuntime>();
            IEnumerator build = world.Build(data, (p, s) => loading.Set(0.76f + p * 0.2f, s));
            while (build.MoveNext()) yield return build.Current;

            mapTex = new Texture2D(data.mapSize, data.mapSize, TextureFormat.RGBA32, false);
            mapTex.wrapMode = TextureWrapMode.Clamp;
            mapTex.filterMode = FilterMode.Bilinear;
            mapTex.SetPixels32(data.map);
            mapTex.Apply(false, true);

            loading.Set(0.97f, "Warming up the engine");
            yield return null;

            foreach (var p in Places.All) if (Settings.Discovered(p.name)) found.Add(p.name);

            // the car
            car = CarBuilder.Build();
            var spawnRoad = Roads.All.Find(r => r.name == "Valley Road") ?? Roads.Main;
            PlaceCarOnRoad(spawnRoad, Mathf.Min(14, spawnRoad.p.Count - 2));
            audioSys = new GameObject("Audio").AddComponent<GameAudio>();
            audioSys.car = car;
            rig = cam.gameObject.AddComponent<CameraRig>();
            rig.car = car;
            rig.Snap();
            ambient = new GameObject("Ambient").AddComponent<AmbientLife>();
            ambient.car = car;
            hud = Hud.Create(this);
            sky.car = car;
            ready = true;
            loading.Finish();
            hud.ShowToast("Welcome to the island. " + found.Count + "/" + Places.All.Count + " places found.", 4f);
        }

        // ------------------------------------------------------------------------------------------
        public void PlaceCarOnRoad(Road r, int idx)
        {
            idx = Mathf.Clamp(idx, 0, r.p.Count - 2);
            // avoid spawning inside a tunnel or on a bridge if possible
            for (int k = 0; k < r.p.Count && r.span[idx] != Span.Ground; k++) idx = (idx + 1) % r.p.Count;
            Vector3 p = r.p[idx] + Vector3.up * 1.2f;
            Vector3 f = new Vector3(r.dir[idx].x, 0, r.dir[idx].y);
            car.Teleport(p, Quaternion.LookRotation(f, Vector3.up));
            if (rig != null) rig.Snap();
        }

        public void RespawnOnRoad()
        {
            if (Roads.Nearest(car.transform.position, out Road r, out int idx)) PlaceCarOnRoad(r, idx);
            hud?.ShowToast("Back on the road", 1.5f);
        }

        public void TravelTo(Place p)
        {
            if (Roads.Nearest(new Vector3(p.pos.x, 0, p.pos.y), out Road r, out int idx)) PlaceCarOnRoad(r, idx);
            hud?.ShowToast(p.name, 2f);
        }

        public int FoundCount { get { return found.Count; } }
        public bool IsFound(Place p) { return found.Contains(p.name); }

        void Update()
        {
            if (!ready) return;
            CheckDiscoveries();
            CheckStuck();
        }

        float discoverTimer;
        void CheckDiscoveries()
        {
            discoverTimer -= Time.deltaTime;
            if (discoverTimer > 0f) return;
            discoverTimer = 0.4f;
            Vector3 cp = car.transform.position;
            Tube inTube = Tubes.At(cp);
            foreach (var p in Places.All)
            {
                if (found.Contains(p.name)) continue;
                bool hit;
                if (p.kind == PlaceKind.Tunnel) hit = inTube != null && inTube.name == "Frostpeak Tunnel";
                else if (p.kind == PlaceKind.CrystalCave) hit = inTube != null && inTube.style == TubeStyle.Crystal;
                else if (p.kind == PlaceKind.IceCave) hit = inTube != null && inTube.style == TubeStyle.Ice;
                else if (p.kind == PlaceKind.Mine) hit = (inTube != null && inTube.style == TubeStyle.Mine) || Vector2.Distance(new Vector2(cp.x, cp.z), p.pos) < 22f;
                else hit = Vector2.Distance(new Vector2(cp.x, cp.z), p.pos) < p.radius * 0.8f && Mathf.Abs(cp.y - World.GroundHeight(p.pos.x, p.pos.y)) < 60f;
                if (!hit) continue;
                found.Add(p.name);
                Settings.SetDiscovered(p.name);
                hud.ShowDiscovery(p, found.Count, Places.All.Count);
                audioSys.Chime();
                Haptics.Pulse(60, 180);
            }
        }

        void CheckStuck()
        {
            Vector3 up = car.transform.up;
            bool flipped = up.y < 0.3f;
            bool slow = car.SpeedKmh < 3f;
            stuckTimer = (flipped && slow) ? stuckTimer + Time.deltaTime : 0f;
            hud.SetResetHint(stuckTimer > 1.2f || car.transform.position.y < -10f);
            if (car.transform.position.y < -35f || !World.InWorld(car.transform.position.x, car.transform.position.z, -60f)) RespawnOnRoad();
            float wl = World.WaterLevelAt(car.transform.position.x, car.transform.position.z);
            var lake = World.LakeAt(car.transform.position.x, car.transform.position.z, 4f);
            bool iceLake = lake != null && lake.frozen;
            bool under = !iceLake && car.transform.position.y < wl - 1.4f;
            underwaterTimer = under ? underwaterTimer + Time.deltaTime : 0f;
            if (underwaterTimer > 2.5f) { underwaterTimer = 0f; RespawnOnRoad(); }
        }
    }

    /// <summary>Simple loading overlay (built before the HUD exists).</summary>
    public class LoadingScreen : MonoBehaviour
    {
        UnityEngine.UI.Image bar;
        UnityEngine.UI.Text label, title;
        CanvasGroup group;

        public static LoadingScreen Create()
        {
            var go = new GameObject("Loading");
            var ls = go.AddComponent<LoadingScreen>();
            var canvas = UIKit.MakeCanvas(go, 100);
            ls.group = go.AddComponent<CanvasGroup>();
            var bg = UIKit.Img(go.transform, "Bg", UIKit.Rect(), new Color(0.09f, 0.12f, 0.17f, 1f));
            UIKit.Stretch(bg.rectTransform);
            // a little horizon illustration
            var sun = UIKit.Img(go.transform, "Sun", UIKit.Circle(), new Color(1f, 0.72f, 0.38f));
            UIKit.Place(sun.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, 120), new Vector2(220, 220));
            var hill = UIKit.Img(go.transform, "Hill", UIKit.Rect(), new Color(0.16f, 0.2f, 0.26f));
            UIKit.Place(hill.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, -20), new Vector2(2400, 160));
            ls.title = UIKit.Label(go.transform, "BACKROADS", 96, TextAnchor.MiddleCenter, new Color(1f, 0.96f, 0.9f));
            UIKit.Place(ls.title.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, 180), new Vector2(1400, 140));
            ls.title.fontStyle = FontStyle.Bold;
            var sub = UIKit.Label(go.transform, "a low-poly road trip", 34, TextAnchor.MiddleCenter, new Color(1f, 0.85f, 0.7f));
            UIKit.Place(sub.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, 100), new Vector2(1200, 60));
            var track = UIKit.Img(go.transform, "Track", UIKit.Rounded(), new Color(1, 1, 1, 0.12f));
            UIKit.Place(track.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, -180), new Vector2(900, 18));
            ls.bar = UIKit.Img(track.transform, "Bar", UIKit.Rounded(), new Color(1f, 0.72f, 0.38f));
            ls.bar.rectTransform.anchorMin = new Vector2(0, 0); ls.bar.rectTransform.anchorMax = new Vector2(0, 1);
            ls.bar.rectTransform.pivot = new Vector2(0, 0.5f);
            ls.bar.rectTransform.anchoredPosition = Vector2.zero;
            ls.bar.rectTransform.sizeDelta = new Vector2(0, 0);
            ls.label = UIKit.Label(go.transform, "", 30, TextAnchor.MiddleCenter, new Color(1, 1, 1, 0.75f));
            UIKit.Place(ls.label.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, -240), new Vector2(1600, 200));
            return ls;
        }

        public void Set(float p, string text)
        {
            if (bar != null) bar.rectTransform.sizeDelta = new Vector2(900f * Mathf.Clamp01(p), 0);
            if (label != null) label.text = text;
        }

        public void Finish() { StartCoroutine(Fade()); }

        IEnumerator Fade()
        {
            float t = 0f;
            while (t < 1f) { t += Time.unscaledDeltaTime * 1.5f; group.alpha = 1f - t; yield return null; }
            Destroy(gameObject);
        }
    }
}
