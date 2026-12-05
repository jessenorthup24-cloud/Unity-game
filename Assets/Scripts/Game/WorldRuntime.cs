using System;
using System.Collections;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads
{
    /// <summary>What a wheel is touching, keyed by collider.</summary>
    public static class SurfaceMap
    {
        static readonly Dictionary<int, Surface> map = new Dictionary<int, Surface>();
        static readonly HashSet<int> terrain = new HashSet<int>();

        public static void Register(Collider c, Surface s) { if (c != null) map[c.GetInstanceID()] = s; }
        public static void RegisterTerrain(Collider c) { if (c != null) terrain.Add(c.GetInstanceID()); }

        public static Surface Get(Collider c, Vector3 point, Vector3 normal)
        {
            if (c == null) return Surface.Grass;
            int id = c.GetInstanceID();
            if (map.TryGetValue(id, out Surface s)) return s;
            if (terrain.Contains(id)) return World.SurfaceAt(point.x, point.z, point.y, normal.y);
            return Surface.Concrete;
        }

        public static float Grip(Surface s)
        {
            switch (s)
            {
                case Surface.Asphalt: return 1.18f;
                case Surface.Concrete: return 1.1f;
                case Surface.Gravel: return 0.86f;
                case Surface.Dirt: return 0.9f;
                case Surface.Grass: return 0.8f;
                case Surface.Sand: return 0.74f;
                case Surface.Snow: return 0.6f;
                case Surface.Ice: return 0.2f;
                case Surface.Rock: return 0.95f;
                case Surface.Wood: return 1.0f;
                default: return 0.6f;
            }
        }

        /// <summary>Extra rolling drag (m/s^2 at full speed) — sand and snow bog you down.</summary>
        public static float Drag(Surface s)
        {
            switch (s)
            {
                case Surface.Sand: return 2.2f;
                case Surface.Snow: return 1.4f;
                case Surface.Grass: return 0.9f;
                case Surface.Dirt: return 0.6f;
                case Surface.Gravel: return 0.5f;
                default: return 0.15f;
            }
        }

        public static bool Dusty(Surface s) { return s == Surface.Sand || s == Surface.Dirt || s == Surface.Gravel || s == Surface.Grass || s == Surface.Snow; }
    }

    /// <summary>Instantiates the generated world and keeps it alive: prop LODs, animated parts, lights, emitters.</summary>
    public class WorldRuntime : MonoBehaviour
    {
        class ChunkView { public Vector3 center; public MeshRenderer near, far; public int state = -1; }
        class Spinner { public Transform t; public Vector3 axis; public float speed; public PartAnim anim; public Vector3 basePos; public float phase; }
        class Chairs { public Transform[] chairs; public List<Vector3> path; public float[] cum; public float total, speed, offset; }
        class LiveLight { public Light light; public LightSpot spot; public float baseIntensity; }
        class LiveEmitter { public ParticleSystem ps; public Vector3 pos; public bool on; }

        readonly List<ChunkView> chunks = new List<ChunkView>();
        readonly List<Spinner> spinners = new List<Spinner>();
        readonly List<Chairs> chairs = new List<Chairs>();
        readonly List<LiveLight> lights = new List<LiveLight>();
        readonly List<LiveEmitter> emitters = new List<LiveEmitter>();
        readonly List<Material> beamMats = new List<Material>();
        readonly List<Transform> clouds = new List<Transform>();
        Transform root;
        float lodTimer;
        public static WorldRuntime I;

        public IEnumerator Build(WorldData d, Action<float, string> progress)
        {
            I = this;
            root = transform;
            var terrainRoot = new GameObject("Terrain").transform; terrainRoot.SetParent(root, false);
            int n = d.chunks.Length;
            for (int i = 0; i < n; i++)
            {
                var cd = d.chunks[i];
                var go = MeshUnity.MakeRenderer("Chunk " + cd.ci + "," + cd.cj, cd.ground.ToMesh("ground"), Mats.World, terrainRoot, true, true);
                go.isStatic = true;
                var mc = go.AddComponent<MeshCollider>();
                mc.sharedMesh = MeshUnity.ColliderMesh(cd.colVerts, cd.colTris, "groundCol");
                SurfaceMap.RegisterTerrain(mc);
                var view = new ChunkView { center = cd.center };
                if (cd.props.VertexCount > 0)
                {
                    var near = MeshUnity.MakeRenderer("Props", cd.props.ToMesh("props"), Mats.World, go.transform, true, true);
                    view.near = near.GetComponent<MeshRenderer>();
                }
                if (cd.propsFar.VertexCount > 0)
                {
                    var far = MeshUnity.MakeRenderer("PropsFar", cd.propsFar.ToMesh("propsFar"), Mats.World, go.transform, false, true);
                    view.far = far.GetComponent<MeshRenderer>();
                    view.far.enabled = false;
                }
                if (cd.propCol.VertexCount > 0)
                {
                    var pc = new GameObject("PropCollider");
                    pc.transform.SetParent(go.transform, false);
                    var pmc = pc.AddComponent<MeshCollider>();
                    pmc.sharedMesh = cd.propCol.ToColliderMesh("propCol");
                    SurfaceMap.Register(pmc, Surface.Wood);
                }
                chunks.Add(view);
                if (i % 6 == 5) { progress(0.5f * i / n, "Placing hills and forests"); yield return null; }
            }

            var roadRoot = new GameObject("Roads").transform; roadRoot.SetParent(root, false);
            var allLights = new List<LightSpot>();
            for (int i = 0; i < d.roadOwners.Count; i++)
            {
                var r = d.roadOwners[i].Key; var pc = d.roadOwners[i].Value;
                var go = MeshUnity.MakeRenderer(pc.name, pc.render.ToMesh(pc.name), Mats.World, roadRoot, false, true);
                if (pc.col.VertexCount > 0)
                {
                    var mc = go.AddComponent<MeshCollider>();
                    mc.sharedMesh = pc.col.ToColliderMesh(pc.name + " col");
                    SurfaceMap.Register(mc, r.Surface);
                }
                AddBoxes(go.transform, pc.boxes, Surface.Concrete);
                foreach (var L in pc.lights) { allLights.Add(L); AddRealLight(L, go.transform); }
                if (i % 8 == 7) { progress(0.5f + 0.15f * i / d.roadOwners.Count, "Painting road lines"); yield return null; }
            }

            var tubeRoot = new GameObject("Tunnels").transform; tubeRoot.SetParent(root, false);
            foreach (var kv in d.tubes)
            {
                Surface s = kv.Key.style == TubeStyle.Ice ? Surface.Ice : kv.Key.style == TubeStyle.Road ? Surface.Concrete : Surface.Rock;
                var go = BuildStructure(kv.Value, tubeRoot, s, false);
                allLights.AddRange(kv.Value.lights);
            }
            progress(0.7f, "Raising landmarks");
            yield return null;

            var placeRoot = new GameObject("Places").transform; placeRoot.SetParent(root, false);
            foreach (var st in d.structures)
            {
                Surface s = st.iceDisk.HasValue ? Surface.Ice : Surface.Concrete;
                BuildStructure(st, placeRoot, s, true);
                allLights.AddRange(st.lights);
            }
            progress(0.85f, "Filling the lakes");
            yield return null;

            // light halos: one batched mesh
            var halo = MeshUnity.HaloMesh(allLights, "Halos");
            if (halo != null) MeshUnity.MakeRenderer("Halos", halo, Mats.Halo, root, false, false);

            BuildWater();
            BuildClouds(d.clouds);
            progress(1f, "Done");
        }

        void AddBoxes(Transform parent, List<ColliderBox> boxes, Surface s)
        {
            foreach (var b in boxes)
            {
                var go = new GameObject("Box");
                go.transform.SetParent(parent, false);
                go.transform.position = b.center;
                go.transform.rotation = b.rot;
                var bc = go.AddComponent<BoxCollider>();
                bc.size = b.size;
                SurfaceMap.Register(bc, s);
            }
        }

        GameObject BuildStructure(Structure st, Transform parent, Surface surface, bool shadows)
        {
            var go = MeshUnity.MakeRenderer(st.name, st.mb.ToMesh(st.name), Mats.World, parent, shadows, true);
            if (st.col.VertexCount > 0)
            {
                var mc = go.AddComponent<MeshCollider>();
                mc.sharedMesh = st.col.ToColliderMesh(st.name + " col");
                SurfaceMap.Register(mc, surface);
            }
            AddBoxes(go.transform, st.boxes, Surface.Concrete);
            foreach (var p in st.parts) BuildPart(p, go.transform);
            foreach (var L in st.lights) AddRealLight(L, go.transform);
            foreach (var e in st.emitters) emitters.Add(new LiveEmitter { pos = e.pos, ps = Fx.MakeEmitter(e, go.transform) });
            return go;
        }

        void BuildPart(Part p, Transform parent)
        {
            if (p.anim == PartAnim.Chairlift)
            {
                var mesh = p.mb.ToMesh(p.name);
                var ch = new Chairs { path = p.path, speed = p.speed };
                ch.cum = new float[p.path.Count + 1];
                for (int i = 0; i < p.path.Count; i++) ch.cum[i + 1] = ch.cum[i] + Vector3.Distance(p.path[i], p.path[(i + 1) % p.path.Count]);
                ch.total = ch.cum[p.path.Count];
                int count = Mathf.Max(6, Mathf.RoundToInt(ch.total / 16f));
                ch.chairs = new Transform[count];
                for (int i = 0; i < count; i++)
                {
                    var go = MeshUnity.MakeRenderer("Chair", mesh, Mats.World, parent, true, true);
                    ch.chairs[i] = go.transform;
                }
                chairs.Add(ch);
                return;
            }
            var mat = p.glowMaterial ? Mats.Beam : Mats.World;
            var pg = MeshUnity.MakeRenderer(p.name, p.mb.ToMesh(p.name), mat, parent, !p.glowMaterial, !p.glowMaterial);
            pg.transform.position = p.pivot;
            pg.transform.rotation = p.rot;
            if (p.glowMaterial) beamMats.Add(pg.GetComponent<MeshRenderer>().sharedMaterial);
            spinners.Add(new Spinner { t = pg.transform, axis = p.axis, speed = p.speed, anim = p.anim, basePos = p.pivot, phase = UnityEngine.Random.value * 10f });
        }

        void AddRealLight(LightSpot L, Transform parent)
        {
            if (L.range <= 0f) return;
            var go = new GameObject("Light");
            go.transform.SetParent(parent, false);
            go.transform.position = L.pos;
            var l = go.AddComponent<Light>();
            l.type = LightType.Point;
            l.range = L.range;
            l.color = L.color;
            l.intensity = L.intensity;
            l.shadows = LightShadows.None;
            l.renderMode = LightRenderMode.ForceVertex;
            lights.Add(new LiveLight { light = l, spot = L, baseIntensity = L.intensity });
        }

        void BuildWater()
        {
            // ocean: a ring of tiles around the island, finer near the coast
            var ocean = new GameObject("Ocean").transform; ocean.SetParent(root, false);
            int tiles = 6; float tileSize = 520f;
            for (int ty = 0; ty < tiles; ty++)
                for (int tx = 0; tx < tiles; tx++)
                {
                    Vector3 o = new Vector3((tx - tiles * 0.5f) * tileSize, 0f, (ty - tiles * 0.5f) * tileSize);
                    var m = GridMesh(o, tileSize, 40);
                    MeshUnity.MakeRenderer("Ocean", m, Mats.Water, ocean, false, false);
                }
            foreach (var L in World.Lakes)
            {
                if (L.frozen) continue;
                var m = DiskMesh(new Vector3(L.center.x, L.level, L.center.y), L.radius + 24f, 28);
                MeshUnity.MakeRenderer(L.name, m, Mats.Lake, root, false, false);
            }
        }

        static Mesh GridMesh(Vector3 origin, float size, int n)
        {
            var v = new List<Vector3>(); var t = new List<int>();
            float s = size / n;
            for (int j = 0; j <= n; j++) for (int i = 0; i <= n; i++) v.Add(origin + new Vector3(i * s, 0, j * s));
            for (int j = 0; j < n; j++)
                for (int i = 0; i < n; i++)
                {
                    int a = j * (n + 1) + i, b = a + 1, c = a + n + 1, d2 = c + 1;
                    t.Add(a); t.Add(c); t.Add(d2); t.Add(a); t.Add(d2); t.Add(b);
                }
            var m = new Mesh();
            m.SetVertices(v); m.SetTriangles(t, 0, true);
            var bb = m.bounds; bb.Expand(new Vector3(0, 4f, 0)); m.bounds = bb;
            m.UploadMeshData(true);
            return m;
        }

        static Mesh DiskMesh(Vector3 c, float r, int rings)
        {
            var v = new List<Vector3>(); var t = new List<int>();
            int seg = 48;
            v.Add(c);
            for (int k = 1; k <= rings; k++)
                for (int s = 0; s < seg; s++)
                {
                    float a = s / (float)seg * Mathf.PI * 2f, rr = r * k / rings;
                    v.Add(c + new Vector3(Mathf.Cos(a) * rr, 0, Mathf.Sin(a) * rr));
                }
            for (int s = 0; s < seg; s++) { t.Add(0); t.Add(1 + (s + 1) % seg); t.Add(1 + s); }
            for (int k = 1; k < rings; k++)
                for (int s = 0; s < seg; s++)
                {
                    int a = 1 + (k - 1) * seg + s, b = 1 + (k - 1) * seg + (s + 1) % seg, cc = 1 + k * seg + s, d2 = 1 + k * seg + (s + 1) % seg;
                    t.Add(a); t.Add(d2); t.Add(cc); t.Add(a); t.Add(b); t.Add(d2);
                }
            var m = new Mesh();
            m.SetVertices(v); m.SetTriangles(t, 0, true);
            var bb = m.bounds; bb.Expand(new Vector3(0, 2f, 0)); m.bounds = bb;
            m.UploadMeshData(true);
            return m;
        }

        void BuildClouds(List<MeshBuilder> list)
        {
            var cr = new GameObject("Clouds").transform; cr.SetParent(root, false);
            var rng = new Rng(77);
            foreach (var mb in list)
            {
                var go = MeshUnity.MakeRenderer("Cloud", mb.ToMesh("cloud"), Mats.Cloud, cr, false, false);
                go.transform.position = new Vector3(rng.Range(-1100f, 1100f), rng.Range(170f, 260f), rng.Range(-1100f, 1100f));
                go.transform.rotation = Quaternion.Euler(0, rng.Range(-20f, 20f), 0);
                clouds.Add(go.transform);
            }
        }

        // -------------------------------------------------------------------------------------- runtime
        void Update()
        {
            var cam = Camera.main;
            if (cam == null) return;
            Vector3 cp = cam.transform.position;
            lodTimer -= Time.deltaTime;
            if (lodTimer <= 0f)
            {
                lodTimer = 0.25f;
                bool hq = Settings.HighQuality;
                float nearD = hq ? 260f : 190f, farD = hq ? 820f : 600f;
                foreach (var c in chunks)
                {
                    float d = Vector2.Distance(new Vector2(c.center.x, c.center.z), new Vector2(cp.x, cp.z)) - 70f;
                    int st = d < nearD ? 0 : d < farD ? 1 : 2;
                    if (st == c.state) continue;
                    c.state = st;
                    if (c.near != null) c.near.enabled = st == 0;
                    if (c.far != null) c.far.enabled = st == 1;
                }
                float night = Game.I != null && Game.I.sky != null ? Game.I.sky.Night : 0f;
                foreach (var L in lights)
                {
                    bool inRange = (L.spot.pos - cp).sqrMagnitude < 220f * 220f;
                    float k = L.spot.nightOnly ? night : 1f;
                    bool on = inRange && k > 0.05f;
                    if (L.light.enabled != on) L.light.enabled = on;
                    if (on && L.spot.kind != LightKind.Flicker) L.light.intensity = L.baseIntensity * k;
                }
                foreach (var e in emitters)
                {
                    if (e.ps == null) continue;
                    bool on = (e.pos - cp).sqrMagnitude < 320f * 320f;
                    if (on == e.on) continue;
                    e.on = on;
                    if (on) e.ps.Play(); else e.ps.Stop();
                }
            }
            float t = Time.time, dt = Time.deltaTime;
            foreach (var s in spinners)
            {
                if (s.anim == PartAnim.Spin) s.t.Rotate(s.axis, s.speed * dt, Space.Self);
                else if (s.anim == PartAnim.Bob)
                {
                    s.t.position = s.basePos + new Vector3(0, Mathf.Sin(t * 1.3f + s.phase) * 0.08f, 0);
                    s.t.Rotate(Vector3.forward, Mathf.Sin(t * 0.9f + s.phase) * 2f * dt, Space.Self);
                }
            }
            foreach (var ch in chairs)
            {
                ch.offset = Mathf.Repeat(ch.offset + ch.speed * dt, ch.total);
                for (int i = 0; i < ch.chairs.Length; i++)
                {
                    float s = Mathf.Repeat(ch.offset + i * ch.total / ch.chairs.Length, ch.total);
                    int seg = 0;
                    while (seg < ch.path.Count - 1 && ch.cum[seg + 1] < s) seg++;
                    Vector3 a = ch.path[seg], b = ch.path[(seg + 1) % ch.path.Count];
                    float u = (s - ch.cum[seg]) / Mathf.Max(0.01f, ch.cum[seg + 1] - ch.cum[seg]);
                    Vector3 p = Vector3.Lerp(a, b, u);
                    Vector3 f = b - a; f.y = 0;
                    ch.chairs[i].position = p;
                    if (f.sqrMagnitude > 0.01f) ch.chairs[i].rotation = Quaternion.LookRotation(f.normalized) * Quaternion.Euler(Mathf.Sin(t * 1.4f + i) * 3f, 0, 0);
                }
            }
            foreach (var L in lights)
            {
                if (L.spot.kind != LightKind.Flicker || !L.light.enabled) continue;
                float k = L.spot.nightOnly && Game.I != null ? Game.I.sky.Night : 1f;
                L.light.intensity = L.baseIntensity * k * (0.8f + 0.2f * Mathf.Sin(t * 13f + L.spot.phase * 7f) * Mathf.Sin(t * 7.3f + L.spot.phase));
            }
            if (Game.I != null && Game.I.sky != null)
            {
                float night = Game.I.sky.Night;
                foreach (var m in beamMats) m.SetFloat("_Intensity", 0.05f + 0.35f * night);
            }
            // drift clouds with the wind, wrapping around the island
            Vector3 wind = new Vector3(3.2f, 0, 1.4f) * dt;
            foreach (var c in clouds)
            {
                var p = c.position + wind;
                if (p.x > 1200f) p.x -= 2400f;
                if (p.z > 1200f) p.z -= 2400f;
                c.position = p;
            }
        }
    }
}
