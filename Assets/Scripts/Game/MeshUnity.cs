using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads
{
    public static class MeshUnity
    {
        public static Mesh ToMesh(this MeshBuilder mb, string name, bool keepReadable = false)
        {
            var m = new Mesh { name = name };
            if (mb.verts.Count > 65000) m.indexFormat = IndexFormat.UInt32;
            m.SetVertices(mb.verts);
            m.SetNormals(mb.norms);
            m.SetColors(mb.cols);
            m.SetUVs(0, mb.uvs);
            m.SetTriangles(mb.tris, 0, true);
            if (!keepReadable) m.UploadMeshData(true);
            return m;
        }

        /// <summary>Collision mesh: positions + triangles only.</summary>
        public static Mesh ToColliderMesh(this MeshBuilder mb, string name)
        {
            var m = new Mesh { name = name };
            if (mb.verts.Count > 65000) m.indexFormat = IndexFormat.UInt32;
            m.SetVertices(mb.verts);
            m.SetTriangles(mb.tris, 0, true);
            return m;
        }

        public static Mesh ColliderMesh(List<Vector3> verts, List<int> tris, string name)
        {
            var m = new Mesh { name = name };
            if (verts.Count > 65000) m.indexFormat = IndexFormat.UInt32;
            m.SetVertices(verts);
            m.SetTriangles(tris, 0, true);
            return m;
        }

        public static GameObject MakeRenderer(string name, Mesh mesh, Material mat, Transform parent, bool castShadows = true, bool receiveShadows = true)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            go.AddComponent<MeshFilter>().sharedMesh = mesh;
            var mr = go.AddComponent<MeshRenderer>();
            mr.sharedMaterial = mat;
            mr.shadowCastingMode = castShadows ? ShadowCastingMode.On : ShadowCastingMode.Off;
            mr.receiveShadows = receiveShadows;
            mr.lightProbeUsage = LightProbeUsage.Off;
            mr.reflectionProbeUsage = ReflectionProbeUsage.Off;
            return go;
        }

        /// <summary>Batch light halos into one mesh (see Halo.shader for the vertex layout).</summary>
        public static Mesh HaloMesh(List<LightSpot> lights, string name)
        {
            var v = new List<Vector3>(); var n = new List<Vector3>(); var c = new List<Color32>(); var uv = new List<Vector2>(); var uv2 = new List<Vector2>(); var t = new List<int>();
            var corners = new[] { new Vector2(-1, -1), new Vector2(-1, 1), new Vector2(1, 1), new Vector2(1, -1) };
            foreach (var L in lights)
            {
                if (L.haloSize <= 0f) continue;
                int b = v.Count;
                float mode = L.kind == LightKind.Blink ? 2f : L.kind == LightKind.Flicker ? 3f : (L.nightOnly ? 0f : 1f);
                for (int k = 0; k < 4; k++)
                {
                    v.Add(L.pos); n.Add(new Vector3(L.phase, 0, 0)); c.Add(L.color); uv.Add(corners[k]); uv2.Add(new Vector2(L.haloSize, mode));
                }
                t.Add(b); t.Add(b + 1); t.Add(b + 2); t.Add(b); t.Add(b + 2); t.Add(b + 3);
            }
            if (v.Count == 0) return null;
            var m = new Mesh { name = name };
            if (v.Count > 65000) m.indexFormat = IndexFormat.UInt32;
            m.SetVertices(v); m.SetNormals(n); m.SetColors(c); m.SetUVs(0, uv); m.SetUVs(1, uv2);
            m.SetTriangles(t, 0, false);
            // bounds must include halo sizes
            var bnd = new Bounds(v[0], Vector3.zero);
            foreach (var p in v) bnd.Encapsulate(p);
            bnd.Expand(12f);
            m.bounds = bnd;
            m.UploadMeshData(true);
            return m;
        }
    }

    /// <summary>Shared materials, created once from the shaders in Resources/Shaders.</summary>
    public static class Mats
    {
        public static Material World, Car, CarGlass, CarLights, Water, Lake, Sky, Halo, Dust, Smoke, Spark, Beam, Cloud, Interior;

        static Shader Find(string name, string resource)
        {
            var s = Shader.Find(name);
            if (s == null) s = Resources.Load<Shader>("Shaders/" + resource);
            if (s == null) Debug.LogError("Missing shader " + name);
            return s;
        }

        public static void Init()
        {
            var lp = Find("Backroads/LowPoly", "LowPoly");
            World = new Material(lp) { name = "World" };
            World.enableInstancing = false;
            Car = new Material(lp) { name = "CarPaint" };
            Car.SetFloat("_Spec", 0.55f); Car.SetFloat("_Gloss", 70f);
            CarGlass = new Material(lp) { name = "CarGlass" };
            CarGlass.SetFloat("_Spec", 0.9f); CarGlass.SetFloat("_Gloss", 140f);
            CarLights = new Material(lp) { name = "CarLights" };
            Interior = World;
            Cloud = new Material(lp) { name = "Cloud" };
            Cloud.SetFloat("_GlowBoost", 0.12f);

            var ws = Find("Backroads/Water", "Water");
            Water = new Material(ws) { name = "Ocean" };
            Lake = new Material(ws) { name = "Lake" };
            Lake.SetFloat("_WaveAmp", 0.12f);
            Lake.SetFloat("_WaveScale", 0.12f);
            Lake.SetColor("_Shallow", new Color(0.24f, 0.58f, 0.56f));
            Lake.SetColor("_Deep", new Color(0.1f, 0.3f, 0.36f));

            Sky = new Material(Find("Backroads/Sky", "Sky")) { name = "Sky" };
            Halo = new Material(Find("Backroads/Halo", "Halo")) { name = "Halo" };

            var ps = Find("Backroads/Particle", "Particle");
            Dust = new Material(ps) { name = "Dust" };
            Smoke = new Material(ps) { name = "Smoke" };
            Smoke.SetFloat("_Soft", 0.9f);
            Spark = new Material(ps) { name = "Spark" };
            Spark.SetFloat("_SrcBlend", (float)BlendMode.One);
            Spark.SetFloat("_DstBlend", (float)BlendMode.One);
            Spark.SetFloat("_Soft", 0.5f);
            Beam = new Material(Find("Backroads/Beam", "Beam")) { name = "Beam" };
        }
    }

    public static class Settings
    {
        public static bool TiltSteer { get { return PlayerPrefs.GetInt("tilt", 0) == 1; } set { PlayerPrefs.SetInt("tilt", value ? 1 : 0); } }
        public static bool Metric { get { return PlayerPrefs.GetInt("metric", 0) == 1; } set { PlayerPrefs.SetInt("metric", value ? 1 : 0); } }
        public static bool HighQuality { get { return PlayerPrefs.GetInt("hq", 1) == 1; } set { PlayerPrefs.SetInt("hq", value ? 1 : 0); } }
        public static bool Haptics { get { return PlayerPrefs.GetInt("haptics", 1) == 1; } set { PlayerPrefs.SetInt("haptics", value ? 1 : 0); } }
        public static bool Sound { get { return PlayerPrefs.GetInt("sound", 1) == 1; } set { PlayerPrefs.SetInt("sound", value ? 1 : 0); } }
        public static int DaySpeed { get { return PlayerPrefs.GetInt("dayspeed", 1); } set { PlayerPrefs.SetInt("dayspeed", value); } }   // 0 frozen, 1 normal, 2 fast
        public static int Camera { get { return PlayerPrefs.GetInt("cam", 0); } set { PlayerPrefs.SetInt("cam", value); } }

        public static bool Discovered(string place) { return PlayerPrefs.GetInt("found_" + place, 0) == 1; }
        public static void SetDiscovered(string place) { PlayerPrefs.SetInt("found_" + place, 1); PlayerPrefs.Save(); }
    }

    /// <summary>Short vibrations through the Android vibrator (falls back to nothing elsewhere).</summary>
    public static class Haptics
    {
#if UNITY_ANDROID && !UNITY_EDITOR
        static AndroidJavaObject vibrator;
        static bool init, hasAmp;
        static int sdk;
#endif
        static float last;

        public static void Pulse(int ms, int amplitude)
        {
            if (!Settings.Haptics) return;
            if (Time.unscaledTime - last < 0.06f) return;
            last = Time.unscaledTime;
#if UNITY_ANDROID && !UNITY_EDITOR
            try
            {
                if (!init)
                {
                    init = true;
                    using (var up = new AndroidJavaClass("com.unity3d.player.UnityPlayer"))
                    using (var act = up.GetStatic<AndroidJavaObject>("currentActivity"))
                        vibrator = act.Call<AndroidJavaObject>("getSystemService", "vibrator");
                    using (var ver = new AndroidJavaClass("android.os.Build$VERSION")) sdk = ver.GetStatic<int>("SDK_INT");
                    hasAmp = sdk >= 26;
                }
                if (vibrator == null) return;
                if (hasAmp)
                {
                    using (var ve = new AndroidJavaClass("android.os.VibrationEffect"))
                    using (var eff = ve.CallStatic<AndroidJavaObject>("createOneShot", (long)ms, Mathf.Clamp(amplitude, 1, 255)))
                        vibrator.Call("vibrate", eff);
                }
                else vibrator.Call("vibrate", (long)ms);
            }
            catch (System.Exception) { }
#endif
        }

        /// <summary>Never called at runtime; referencing it makes Unity add the VIBRATE permission.</summary>
        public static void PermissionAnchor() { Handheld.Vibrate(); }
    }
}
