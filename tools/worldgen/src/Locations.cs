using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>Builds every landmark from primitives: buildings, props, lights, animated parts and colliders.</summary>
    public static class Locations
    {
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
        static readonly Color32 Glass = C(70, 92, 112), WarmWin = C(96, 110, 126), Door = C(110, 72, 48), White = C(236, 234, 226);
        static readonly Color32 Wood = C(132, 94, 62), WoodDark = C(96, 68, 46), Metal = C(150, 154, 160), Dark = C(48, 50, 56), Red = C(186, 54, 44);
        static readonly Color32 Snow = C(240, 246, 252), Stone = C(150, 146, 140);

        /// <summary>Footprints of everything the places put down (x, radius, z), by 8 m cell: ground
        /// clutter in a place's clearing keeps off them.</summary>
        static readonly Dictionary<long, List<Vector3>> occupied = new Dictionary<long, List<Vector3>>();
        static long OccKey(int x, int z) { return ((long)x << 32) ^ (uint)z; }

        static void Occupy(Vector3 c, float r)
        {
            int x0 = Mathf.FloorToInt((c.x - r) / 8f), x1 = Mathf.FloorToInt((c.x + r) / 8f);
            int z0 = Mathf.FloorToInt((c.z - r) / 8f), z1 = Mathf.FloorToInt((c.z + r) / 8f);
            for (int z = z0; z <= z1; z++)
                for (int x = x0; x <= x1; x++)
                {
                    long k = OccKey(x, z);
                    if (!occupied.TryGetValue(k, out var l)) occupied[k] = l = new List<Vector3>();
                    l.Add(new Vector3(c.x, r, c.z));
                }
        }

        public static bool Occupied(float x, float z)
        {
            if (!occupied.TryGetValue(OccKey(Mathf.FloorToInt(x / 8f), Mathf.FloorToInt(z / 8f)), out var l)) return false;
            foreach (var o in l)
                if ((o.x - x) * (o.x - x) + (o.z - z) * (o.z - z) < o.y * o.y) return true;
            return false;
        }

        static void IndexFootprints(List<Structure> list)
        {
            occupied.Clear();
            foreach (var st in list)
            {
                foreach (var it in st.pack)
                {
                    var sz = Pack.Size(it.id) * it.scale;
                    Occupy(it.pos, Mathf.Max(sz.x, sz.z) * 0.55f + 1.2f);
                }
                foreach (var b in st.boxes)
                    Occupy(b.center, Mathf.Max(b.size.x, b.size.z) * 0.6f + 1.2f);
                // procedural meshes without colliders (pads, driveways, crop rows): near their vertices
                var vs = st.mb.verts;
                for (int i = 0; i < vs.Count; i += 3)
                    Occupy(vs[i], 1.2f);
            }
        }

        public static List<Structure> BuildAll()
        {
            if (built != null) return built;
            built = BuildAllInner();
            IndexFootprints(built);
            return built;
        }

        static List<Structure> built;

        static List<Structure> BuildAllInner()
        {
            var list = new List<Structure>();
            list.Add(Trailheads());
            foreach (var p in Places.All)
            {
                Structure s = null;
                switch (p.kind)
                {
                    case PlaceKind.Village: s = Village(p); break;
                    case PlaceKind.Diner: s = Diner(p); break;
                    case PlaceKind.Farm: s = Farm(p); break;
                    case PlaceKind.Lighthouse: s = Lighthouse(p); break;
                    case PlaceKind.Cabin: s = Cabin(p); break;
                    case PlaceKind.Campsite: s = Campsite(p); break;
                    case PlaceKind.Lookout: s = Lookout(p); break;
                    case PlaceKind.SkiLodge: s = Lodge(p); break;
                    case PlaceKind.Observatory: s = Observatory(p); break;
                    case PlaceKind.RadioTower: s = RadioTower(p); break;
                    case PlaceKind.WindFarm: s = WindFarm(p); break;
                    case PlaceKind.PlaneWreck: s = Wreck(p); break;
                    case PlaceKind.Mine: s = MineCamp(p); break;
                    case PlaceKind.Arch: s = Arch(p); break;
                    case PlaceKind.FrozenLake: s = FrozenLake(p); break;
                }
                if (s != null) list.Add(s);
            }
            return list;
        }

        // ------------------------------------------------------------------------- street furniture
        static readonly Color32 Concrete = C(148, 146, 140);

        /// <summary>A flat concrete strip that hugs the ground from start along dir until it meets a road
        /// (or gives up after 45 m, or when it would run through another lot). Returns whether it was built.</summary>
        static bool Driveway(Structure st, Vector3 start, Vector3 dir, List<Vector3> used, Vector3 own)
        {
            dir.y = 0; dir = dir.normalized;
            Vector3 right = new Vector3(dir.z, 0, -dir.x);
            const float half = 1.5f, step = 1.5f;
            var pts = new List<Vector3>();
            for (float t = 0f; t < 45f; t += step)
            {
                Vector3 q = start + dir * t;
                foreach (var u in used)
                {
                    if (Mathf.Abs(u.x - own.x) < 0.01f && Mathf.Abs(u.z - own.z) < 0.01f) continue;
                    if (Vector2.Distance(new Vector2(u.x, u.z), new Vector2(q.x, q.z)) < u.y - 1f) return false;
                }
                pts.Add(q);
                if (Roads.Nearest(q, out Road r, out int idx, 60f) && Vector2.Distance(new Vector2(q.x, q.z), new Vector2(r.p[idx].x, r.p[idx].z)) < r.halfWidth + 0.2f) break;
                if (t + step >= 45f) return false;
            }
            if (pts.Count < 2) return false;
            for (int i = 0; i + 1 < pts.Count; i++)
            {
                Vector3 a = pts[i], b = pts[i + 1];
                Vector3 a0 = a - right * half, a1 = a + right * half, b0 = b - right * half, b1 = b + right * half;
                a0.y = SurfaceY(a0); a1.y = SurfaceY(a1); b0.y = SurfaceY(b0); b1.y = SurfaceY(b1);
                st.mb.QuadW(a0, b0, b1, a1, Concrete);
            }
            return true;
        }

        static float SurfaceY(Vector3 p) { return G(p.x, p.z) + 0.07f; }

        /// <summary>Parks a vehicle on the grass verge beside the nearest road to near, lined up with the
        /// traffic, where nothing else stands.</summary>
        static void ParkOnVerge(Structure st, string id, Vector3 near, float halfLen, List<Vector3> used, Rng rng)
        {
            if (!Roads.Nearest(near, out Road r, out int i0, 80f)) return;
            for (int k = 0; k < 40; k++)
            {
                int i = Mathf.Clamp(i0 + (k % 2 == 0 ? k : -k) * 2, 2, r.p.Count - 3);
                if (r.span[i] != Span.Ground) continue;
                Vector2 d2 = r.dir[i];
                Vector3 f = new Vector3(d2.x, 0, d2.y).normalized, right = new Vector3(f.z, 0, -f.x);
                Vector3 pos = r.p[i] + right * (r.halfWidth + 2.3f);
                bool free = true;
                foreach (var u in used) if (Vector2.Distance(new Vector2(u.x, u.z), new Vector2(pos.x, pos.z)) < u.y + halfLen) { free = false; break; }
                if (!free) continue;
                // keep it level and out of the ditch
                float g = G(pos.x, pos.z);
                if (Mathf.Abs(G(pos.x + f.x * halfLen, pos.z + f.z * halfLen) - G(pos.x - f.x * halfLen, pos.z - f.z * halfLen)) > 1.0f) continue;
                if (Mathf.Abs(g - r.p[i].y) > 1.0f) continue;
                pos.y = g;
                used.Add(new Vector3(pos.x, halfLen + 1f, pos.z));
                st.Item(id, pos, Mathf.Atan2(f.x, f.z) * Mathf.Rad2Deg, 1f, 1);
                return;
            }
        }

        // ------------------------------------------------------------------------- trailheads
        /// <summary>Trails that just stop in open country get an end: a log barrier across the track and
        /// a signpost, so the end of the road looks deliberate.</summary>
        static Structure Trailheads()
        {
            var st = new Structure("Trailheads");
            var rng = new Rng(77);
            foreach (var r in Roads.All)
            {
                // a direction sign where a side road leaves the highway
                if (r.startJoin != null && r.kind != RoadKind.Highway && r.kind != RoadKind.Rail && r.p.Count > 12)
                {
                    int i = 6;
                    Vector2 dj = r.dir[i];
                    Vector3 fj = new Vector3(dj.x, 0, dj.y).normalized, rj = new Vector3(fj.z, 0, -fj.x);
                    Vector3 sp2 = r.p[i] + rj * (r.halfWidth + 1.3f);
                    if (Roads.RoadDistAt(sp2.x, sp2.z) > r.halfWidth + 0.8f && !Places.InClearZone(sp2.x, sp2.z, -10f))
                    {
                        sp2.y = G(sp2.x, sp2.z);
                        st.Item("signpost", sp2, Mathf.Atan2(fj.x, fj.z) * Mathf.Rad2Deg + 180f, 1f, 0);
                    }
                }
                if (r.name != "Turbine Track" && r.name != "Dune Trail") continue;
                int n = r.p.Count;
                if (n < 4) continue;
                Vector3 e = r.p[n - 1];
                Vector2 d2 = r.dir[n - 1];
                Vector3 f = new Vector3(d2.x, 0, d2.y).normalized, side = new Vector3(f.z, 0, -f.x);
                float yaw = Mathf.Atan2(f.x, f.z) * Mathf.Rad2Deg;
                for (int k = -1; k <= 1; k += 2)
                {
                    Vector3 lp = e + f * 1.5f + side * (k * 1.25f); lp.y = G(lp.x, lp.z);
                    st.Item("log_a", lp, yaw + 90f + rng.Value() * 8f, 1.05f, 0);
                }
                Vector3 sp = e + side * (r.halfWidth + 1.2f); sp.y = G(sp.x, sp.z);
                st.Item("signpost", sp, yaw + 180f, 1f, 0);
                // two stout posts the logs lean against
                for (int k = -1; k <= 1; k += 2)
                {
                    Vector3 pp = e + f * 2.1f + side * (k * (r.halfWidth + 0.4f)); pp.y = G(pp.x, pp.z);
                    st.mb.Box(pp + new Vector3(0, 0.45f, 0), new Vector3(0.22f, 1.1f, 0.22f), WoodDark);
                    st.boxes.Add(new ColliderBox(pp + new Vector3(0, 0.45f, 0), new Vector3(0.24f, 1.1f, 0.24f), Quaternion.identity));
                }
            }
            return st;
        }

        // ------------------------------------------------------------------------- helpers
        static float G(float x, float z) { return World.GroundHeight(x, z); }
        static Vector3 At(Place p, float dx, float dz) { return new Vector3(p.pos.x + dx, p.padY, p.pos.y + dz); }
        static Vector3 OnGround(float x, float z, float dy = 0f) { return new Vector3(x, G(x, z) + dy, z); }

        static float FaceRoadYaw(Vector3 pos)
        {
            if (Roads.Nearest(pos, out Road r, out int idx, 80f))
            {
                Vector3 d = r.p[idx] - pos;
                return Mathf.Atan2(d.x, d.z) * Mathf.Rad2Deg;   // yaw that makes local +z point at the road
            }
            return 0f;
        }

        /// <summary>House with gable roof. Local +z is the front (door side).</summary>
        static void House(Structure st, Vector3 pos, float yaw, float w, float d, float h, Color32 wall, Color32 roof, Rng rng, bool chimney = true, bool porch = false, bool snowRoof = false)
        {
            var mb = st.mb;
            mb.SetXform(pos, yaw);
            // foundation + walls
            mb.Box(new Vector3(0, 0.25f, 0), new Vector3(w + 0.3f, 0.5f, d + 0.3f), Stone, Stone, Stone);
            mb.Box(new Vector3(0, h * 0.5f + 0.4f, 0), new Vector3(w, h, d), wall, wall, wall);
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, h * 0.5f + 0.2f, 0)), new Vector3(w + 0.3f, h + 0.4f, d + 0.3f), mb.Rot));
            float rh = w * 0.42f;
            mb.Gable(new Vector3(0, h + 0.4f, 0), w, d, rh, 0.45f, snowRoof ? Snow : roof, wall);
            if (snowRoof) mb.Gable(new Vector3(0, h + 0.38f, 0), w, d, rh, 0.5f, MathUtil.Jitter(roof, 0.1f, 0.2f), wall);
            // door + windows (front at +z: panel facing +z uses yaw 180)
            var front = Quaternion.Euler(0, 180, 0);
            mb.Panel(new Vector3(0, 1.45f, d * 0.5f + 0.03f), 1.1f, 2.1f, Door, front);
            mb.glow = 1f;
            float wy = 0.4f + h * 0.55f;
            mb.Panel(new Vector3(-w * 0.3f, wy, d * 0.5f + 0.03f), 1.2f, 1.1f, WarmWin, front);
            mb.Panel(new Vector3(w * 0.3f, wy, d * 0.5f + 0.03f), 1.2f, 1.1f, WarmWin, front);
            mb.Panel(new Vector3(w * 0.5f + 0.03f, wy, 0), 1.1f, 1.1f, WarmWin, Quaternion.Euler(0, -90, 0));
            mb.Panel(new Vector3(-w * 0.5f - 0.03f, wy, 0), 1.1f, 1.1f, WarmWin, Quaternion.Euler(0, 90, 0));
            mb.Panel(new Vector3(0, wy, -d * 0.5f - 0.03f), 1.4f, 1.1f, WarmWin, Quaternion.identity);
            mb.glow = 0f;
            // shutters
            Color32 sh = MathUtil.Jitter(roof, 0.2f, 0.3f);
            mb.Panel(new Vector3(-w * 0.3f - 0.8f, wy, d * 0.5f + 0.04f), 0.35f, 1.15f, sh, front);
            mb.Panel(new Vector3(w * 0.3f + 0.8f, wy, d * 0.5f + 0.04f), 0.35f, 1.15f, sh, front);
            if (chimney)
            {
                mb.Box(new Vector3(w * 0.25f, h + 0.4f + rh * 0.7f, -d * 0.2f), new Vector3(0.8f, rh * 1.2f, 0.8f), C(150, 90, 70), C(150, 90, 70), C(150, 90, 70));
                st.emitters.Add(new Emitter { kind = EmitterKind.Smoke, pos = mb.X(new Vector3(w * 0.25f, h + 0.5f + rh * 1.3f, -d * 0.2f)), scale = 0.7f });
            }
            if (porch)
            {
                mb.Box(new Vector3(0, 0.35f, d * 0.5f + 1.2f), new Vector3(w * 0.8f, 0.3f, 2.2f), Wood, Wood, Wood);
                mb.Box(new Vector3(-w * 0.38f, 1.6f, d * 0.5f + 2.1f), new Vector3(0.2f, 2.4f, 0.2f), White, White, White);
                mb.Box(new Vector3(w * 0.38f, 1.6f, d * 0.5f + 2.1f), new Vector3(0.2f, 2.4f, 0.2f), White, White, White);
                mb.Box(new Vector3(0, 2.9f, d * 0.5f + 1.2f), new Vector3(w * 0.85f, 0.15f, 2.4f), roof, roof, roof);
            }
            // porch light
            mb.glow = 1f;
            mb.Box(new Vector3(0.9f, 2.7f, d * 0.5f + 0.1f), new Vector3(0.2f, 0.25f, 0.15f), C(255, 220, 160), C(255, 220, 160), C(255, 220, 160));
            mb.glow = 0f;
            st.lights.Add(new LightSpot { pos = mb.X(new Vector3(0.9f, 2.6f, d * 0.5f + 0.35f)), haloSize = 1.0f });
            mb.ResetXform();
        }

        static void Fence(MeshBuilder mb, Vector3 a, Vector3 b, Color32 col, bool snap = true)
        {
            float len = Vector3.Distance(new Vector3(a.x, 0, a.z), new Vector3(b.x, 0, b.z));
            int posts = Mathf.Max(1, Mathf.CeilToInt(len / 2.6f));
            Vector3 prev = Vector3.zero;
            for (int k = 0; k <= posts; k++)
            {
                Vector3 p = Vector3.Lerp(a, b, k / (float)posts);
                if (snap) p.y = G(p.x, p.z);
                mb.Box(p + new Vector3(0, 0.6f, 0), new Vector3(0.14f, 1.2f, 0.14f), col);
                if (k > 0)
                {
                    mb.Beam(prev + new Vector3(0, 0.5f, 0), p + new Vector3(0, 0.5f, 0), 0.08f, col);
                    mb.Beam(prev + new Vector3(0, 0.95f, 0), p + new Vector3(0, 0.95f, 0), 0.08f, col);
                }
                prev = p;
            }
        }

        static void Car(Structure st, Vector3 pos, float yaw, Color32 body, bool truck = false)
        {
            var mb = st.mb;
            mb.SetXform(pos, yaw);
            float L = truck ? 5.2f : 4.2f;
            mb.Box(new Vector3(0, 0.75f, 0), new Vector3(1.8f, 0.7f, L), body, body, body);
            if (truck)
            {
                mb.Box(new Vector3(0, 1.45f, 0.6f), new Vector3(1.7f, 0.8f, 1.8f), body, body, body);
                mb.Panel(new Vector3(0, 1.55f, 1.52f), 1.5f, 0.55f, Glass, Quaternion.Euler(0, 180, 0));
                mb.Box(new Vector3(0, 1.2f, -1.6f), new Vector3(1.7f, 0.3f, 1.9f), MathUtil.Jitter(body, 0.2f, 0.2f), body, body);
            }
            else
            {
                mb.Box(new Vector3(0, 1.4f, -0.2f), new Vector3(1.6f, 0.65f, 2.2f), body, body, body);
                mb.Panel(new Vector3(0, 1.42f, 0.92f), 1.4f, 0.5f, Glass, Quaternion.Euler(0, 180, 0));
            }
            for (int k = 0; k < 4; k++)
            {
                float x = k % 2 == 0 ? -0.9f : 0.9f, z = k < 2 ? L * 0.32f : -L * 0.32f;
                mb.SetXform(pos, yaw);
                Vector3 wc = mb.X(new Vector3(x, 0.38f, z));
                Vector3 axle = mb.Rot * Vector3.right * 0.25f;
                mb.ResetXform();
                mb.Tube(wc - axle, wc + axle, 0.38f, 0.38f, 8, Dark, true);
                mb.SetXform(pos, yaw);
            }
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 0.9f, 0)), new Vector3(1.9f, 1.4f, L), mb.Rot));
            mb.ResetXform();
        }

        // ------------------------------------------------------------------------- village
        static Structure Village(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(101);
            var used = new List<Vector3>();
            bool Free(Vector3 c, float r)
            {
                if (Roads.RoadDistAt(c.x, c.z) < r + 3f) return false;
                foreach (var u in used) if (Vector2.Distance(new Vector2(u.x, u.z), new Vector2(c.x, c.z)) < r + u.y) return false;
                return true;
            }
            void Take(Vector3 c, float r) { used.Add(new Vector3(c.x, r, c.z)); }
            Color32[] walls = { C(232, 214, 176), C(176, 206, 222), C(226, 182, 160), C(206, 222, 178), C(240, 236, 226), C(214, 196, 226) };
            Color32[] roofs = { C(150, 70, 56), C(70, 82, 104), C(96, 72, 60), C(120, 60, 60), C(70, 96, 80) };

            // general store with a false front, facing the road
            var store = At(p, 32f, -8f);
            if (Free(store, 9f))
            {
                Take(store, 9f);
                float yaw = FaceRoadYaw(store);
                st.Item("cafe", store, yaw, 1f, 2);
                st.lights.Add(new LightSpot { pos = store + Quaternion.Euler(0, yaw, 0) * new Vector3(0, 3f, 6.2f), haloSize = 2f, range = 10f });
                st.Item("p_jeep", OnGround(store.x + 9f, store.z + 2f), yaw + 90f);
                // snack carts and a shady table out front
                var sq = Quaternion.Euler(0, yaw, 0);
                string[] carts = { "cart_popcorn", "cart_red", "umbrella_a" };
                for (int k = 0; k < carts.Length; k++)
                {
                    Vector3 cp = store + sq * new Vector3(-7f + k * 3.4f, 0, 8.5f); cp.y = G(cp.x, cp.z);
                    if (Roads.RoadDistAt(cp.x, cp.z) < 3f) continue;
                    st.Item(carts[k], cp, yaw + (k == 2 ? 0f : 180f), 1f, 0);
                    if (k == 2)
                        for (int c2 = -1; c2 <= 1; c2 += 2)
                        {
                            Vector3 ch = cp + sq * new Vector3(c2 * 1.1f, 0, 0); ch.y = G(ch.x, ch.z);
                            st.Item("camp_chair", ch, yaw + 90f * c2, 1f, 0);
                        }
                }
            }
            // chapel with steeple
            var chapel = At(p, 58f, -46f);
            if (Free(chapel, 9f))
            {
                Take(chapel, 9f);
                float yaw = FaceRoadYaw(chapel);
                st.Item("chapel", chapel, yaw, 1.15f, 2);
            }
            // water tower
            var wt = At(p, -38f, -78f);
            if (Free(wt, 5f))
            {
                Take(wt, 5f);
                st.Item("water_tower", wt, 30f, 1.9f, 1);
            }
            // houses
            int houses = 0;
            for (int tries = 0; tries < 60 && houses < 9; tries++)
            {
                float a = rng.Value() * Mathf.PI * 2f, d = 22f + rng.Value() * 58f;
                var pos = At(p, Mathf.Cos(a) * d, Mathf.Sin(a) * d);
                pos.y = G(pos.x, pos.z);
                // (house_c is boarded up and house_e has a hole in its roof: not for a lived-in village)
                string hid = Pack.Pick(rng, "house_a", "house_b", "house_f", "house_h", "house_i", "townhouse_a");
                var hs = Pack.Size(hid);
                float w = hs.x, dd = hs.z;
                float r = Mathf.Max(w, dd) * 0.62f + 2.5f;
                if (!Free(pos, r)) continue;
                if (Mathf.Abs(G(pos.x + 4, pos.z) - G(pos.x - 4, pos.z)) > 1.5f || Mathf.Abs(G(pos.x, pos.z + 4) - G(pos.x, pos.z - 4)) > 1.5f) continue;
                Take(pos, r);
                float yaw = FaceRoadYaw(pos);
                st.Item(hid, pos - new Vector3(0, 0.15f, 0), yaw, 1f, 2);
                var q = Quaternion.Euler(0, yaw, 0);
                st.lights.Add(new LightSpot { pos = pos + q * new Vector3(0.9f, 2.6f, dd * 0.5f + 0.4f), haloSize = 1.0f });
                // picket fence in front + mailbox
                for (int k = -2; k <= 2; k++)
                {
                    if (k == 0) continue;
                    Vector3 fp = pos + q * new Vector3(k * 2.1f - Mathf.Sign(k) * 0.4f, 0, dd * 0.5f + 4f);
                    if (Roads.RoadDistAt(fp.x, fp.z) < 2f) continue;
                    fp.y = G(fp.x, fp.z);
                    st.Item(Mathf.Abs(k) == 1 && k < 0 ? "picket_gate" : "picket_fence", fp, yaw, 1f, 0);
                }
                Vector3 mbx = pos + q * new Vector3(w * 0.5f + 0.5f, 0, dd * 0.5f + 4.5f); mbx.y = G(mbx.x, mbx.z);
                st.mb.Box(mbx + new Vector3(0, 0.6f, 0), new Vector3(0.12f, 1.2f, 0.12f), Wood);
                st.mb.Box(mbx + new Vector3(0, 1.3f, 0), new Vector3(0.3f, 0.3f, 0.5f), rng.Pick(new[] { Red, C(70, 90, 140), Metal }));
                // yard tree and flowers
                Vector3 yt = pos + q * new Vector3(-w * 0.5f - 3f, 0, -dd * 0.2f); yt.y = G(yt.x, yt.z);
                if (Free(yt, 2f)) { st.Item(Pack.Pick(rng, "oak_a", "oak_b", "apple", "oak_e"), yt, rng.Value() * 360f, 1f, 0); st.boxes.Add(new ColliderBox(yt + new Vector3(0, 2f, 0), new Vector3(0.6f, 4f, 0.6f), Quaternion.identity)); }
                Vector3 fl = pos + q * new Vector3(w * 0.3f, 0, dd * 0.5f + 1.6f); fl.y = G(fl.x, fl.z);
                st.Item(rng.Chance(0.5f) ? "rose_bush" : "flowers_red", fl, rng.Value() * 360f, 1f, 0);
                // a concrete driveway from beside the house out to the street, the family car (or bike) on it
                bool drive = Driveway(st, pos + q * new Vector3(w * 0.5f + 2.6f, 0, -dd * 0.3f), q * Vector3.forward, used, pos);
                if (drive && rng.Chance(0.6f))
                {
                    Vector3 pk = pos + q * new Vector3(w * 0.5f + 2.6f, 0, dd * 0.15f); pk.y = G(pk.x, pk.z);
                    if (Roads.RoadDistAt(pk.x, pk.z) > 3.5f) st.Item(rng.Chance(0.75f) ? "p_jeep" : "p_motorbike", pk, yaw + (rng.Chance(0.5f) ? 0f : 180f), 1f, 1);
                }
                if (rng.Chance(0.4f))
                {
                    Vector3 yc = pos + q * new Vector3(-w * 0.5f - 1.4f, 0, -dd * 0.4f); yc.y = G(yc.x, yc.z);
                    st.Item(rng.Chance(0.5f) ? "wheelbarrow" : "barrel", yc, rng.Value() * 360f, 1f, 0);
                }
                houses++;
            }
            // little park: gazebo + benches + trees
            var park = At(p, -32f, -30f);
            if (Free(park, 8f))
            {
                Take(park, 8f);
                var mb = st.mb;
                mb.Cylinder(park + new Vector3(0, 0.1f, 0), 4f, 4f, 0.45f, 8, C(200, 196, 188));
                for (int k = 0; k < 8; k++)
                {
                    float a = k / 8f * Mathf.PI * 2f + 0.39f;
                    mb.Box(park + new Vector3(Mathf.Cos(a) * 3.6f, 1.8f, Mathf.Sin(a) * 3.6f), new Vector3(0.22f, 2.8f, 0.22f), White);
                }
                mb.Cylinder(park + new Vector3(0, 3.2f, 0), 4.6f, 0f, 2.4f, 8, C(150, 70, 56), false, true, 0.39f);
                st.boxes.Add(new ColliderBox(park + new Vector3(0, 1.5f, 0), new Vector3(6f, 3f, 6f), Quaternion.identity));
                for (int k = 0; k < 3; k++)
                {
                    float a = k * 2.1f;
                    Vector3 t = park + new Vector3(Mathf.Cos(a) * 9f, 0, Mathf.Sin(a) * 9f); t.y = G(t.x, t.z);
                    st.Item(k == 1 ? "fall_a" : "oak_d", t, rng.Value() * 360f, 1f, 0);
                    st.boxes.Add(new ColliderBox(t + new Vector3(0, 2f, 0), new Vector3(0.8f, 4f, 0.8f), Quaternion.identity));
                    Vector3 bn = park + new Vector3(Mathf.Cos(a + 1f) * 6.5f, 0, Mathf.Sin(a + 1f) * 6.5f); bn.y = G(bn.x, bn.z);
                    st.Item("log_bench", bn, -(a + 1f) * Mathf.Rad2Deg, 1f, 0);
                }
                st.lights.Add(new LightSpot { pos = park + new Vector3(0, 3f, 0), haloSize = 1.4f, range = 9f });
            }
            // parked cars and hydrants along the street
            ParkOnVerge(st, "p_tow", new Vector3(p.pos.x + 22f, 0, p.pos.y + 14f), 3.2f, used, rng);
            ParkOnVerge(st, "p_schoolbus", new Vector3(p.pos.x - 20f, 0, p.pos.y - 8f), 6.5f, used, rng);
            // a few bigger town buildings where there is room along the roads
            string[] civic = { "gas_station", "police", "restaurant", "townhouse_a", "house_g" };
            int ci = 0;
            for (int tries = 0; tries < 80 && ci < civic.Length; tries++)
            {
                float a = rng.Value() * Mathf.PI * 2f, d = 26f + rng.Value() * 50f;
                var pos = At(p, Mathf.Cos(a) * d, Mathf.Sin(a) * d);
                pos.y = G(pos.x, pos.z);
                var sz = Pack.Size(civic[ci]);
                float r = Mathf.Max(sz.x, sz.z) * 0.6f + 2f;
                if (!Free(pos, r)) continue;
                if (Roads.RoadDistAt(pos.x, pos.z) > r + 14f) continue;   // keep them on the street
                if (Mathf.Abs(G(pos.x + 5, pos.z) - G(pos.x - 5, pos.z)) > 1.2f || Mathf.Abs(G(pos.x, pos.z + 5) - G(pos.x, pos.z - 5)) > 1.2f) continue;
                Take(pos, r);
                float yaw = FaceRoadYaw(pos);
                st.Item(civic[ci], pos - new Vector3(0, 0.1f, 0), yaw, 1f, 2);
                st.lights.Add(new LightSpot { pos = pos + Quaternion.Euler(0, yaw, 0) * new Vector3(0, 3.2f, sz.z * 0.5f + 1f), haloSize = 1.8f, range = 10f });
                if (civic[ci] == "gas_station") st.Item("p_flatbed", pos + Quaternion.Euler(0, yaw, 0) * new Vector3(-sz.x * 0.5f - 4f, 0, 0), yaw);
                ci++;
            }
            return st;
        }

        // ------------------------------------------------------------------------- diner
        static Structure Diner(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(202);
            var mb = st.mb;
            Vector3 c = At(p, 0, 6f);
            float yaw = FaceRoadYaw(c);
            mb.SetXform(c, yaw);
            // diner car body: chrome + mint
            mb.Box(new Vector3(0, 0.3f, 0), new Vector3(17f, 0.6f, 9.5f), Stone, Stone, Stone);
            mb.Box(new Vector3(0, 2.4f, 0), new Vector3(16f, 3.6f, 8.6f), C(150, 214, 196), C(150, 214, 196), C(150, 214, 196));
            mb.Box(new Vector3(0, 1.0f, 4.33f), new Vector3(16f, 0.9f, 0.12f), C(200, 204, 210), C(200, 204, 210), C(200, 204, 210));
            mb.Box(new Vector3(0, 4.4f, 0), new Vector3(16.6f, 0.5f, 9.2f), C(220, 70, 70), C(220, 70, 70), C(220, 70, 70));
            var f = Quaternion.Euler(0, 180, 0);
            mb.glow = 1f;
            for (int k = -3; k <= 3; k++) if (k != 0) mb.Panel(new Vector3(k * 2.1f, 2.6f, 4.34f), 1.7f, 1.4f, WarmWin, f);
            mb.Panel(new Vector3(0, 5.6f, 3.8f), 7f, 1.6f, C(255, 90, 120), f);           // "DINER" sign board (neon pink at night)
            mb.glow = 0f;
            mb.Box(new Vector3(0, 5.6f, 3.6f), new Vector3(7.4f, 2f, 0.3f), C(250, 236, 200), C(250, 236, 200), C(250, 236, 200));
            mb.Panel(new Vector3(0, 1.6f, 4.36f), 1.4f, 2.4f, C(200, 204, 210), f);
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 2.4f, 0)), new Vector3(17f, 4.8f, 9.5f), mb.Rot));
            st.lights.Add(new LightSpot { pos = mb.X(new Vector3(0, 5.6f, 4.4f)), color = C(255, 80, 130), haloSize = 5f, range = 12f, intensity = 1.4f, kind = LightKind.Flicker });
            // gas canopy with two pumps
            mb.Box(new Vector3(-16f, 5.4f, 9f), new Vector3(11f, 0.8f, 8f), C(240, 240, 236), C(220, 60, 60), C(250, 250, 240));
            for (int k = 0; k < 4; k++) { float x = -16f + (k % 2 == 0 ? -4.5f : 4.5f), z = 9f + (k < 2 ? -3f : 3f); mb.Box(new Vector3(x, 2.5f, z), new Vector3(0.4f, 5f, 0.4f), White, White, White); st.boxes.Add(new ColliderBox(mb.X(new Vector3(x, 2.5f, z)), new Vector3(0.5f, 5f, 0.5f), mb.Rot)); }
            for (int k = -1; k <= 1; k += 2)
            {
                mb.Box(new Vector3(-16f + k * 2f, 0.15f, 9f), new Vector3(1.6f, 0.3f, 4f), Stone, Stone, Stone);
                mb.Box(new Vector3(-16f + k * 2f, 1.0f, 9f), new Vector3(0.8f, 1.6f, 0.6f), C(220, 60, 60), C(220, 60, 60), C(220, 60, 60));
                mb.glow = 1f; mb.Panel(new Vector3(-16f + k * 2f, 1.3f, 9.31f), 0.5f, 0.4f, C(255, 250, 220), f); mb.glow = 0f;
                st.boxes.Add(new ColliderBox(mb.X(new Vector3(-16f + k * 2f, 0.8f, 9f)), new Vector3(1f, 1.6f, 0.8f), mb.Rot));
            }
            mb.glow = 1f; mb.Box(new Vector3(-16f, 4.95f, 9f), new Vector3(9f, 0.08f, 6f), C(255, 250, 230), C(255, 250, 230), C(255, 250, 230)); mb.glow = 0f;
            st.lights.Add(new LightSpot { pos = mb.X(new Vector3(-16f, 4.6f, 9f)), color = C(255, 248, 230), haloSize = 4f, range = 14f, intensity = 1.3f });
            // tall roadside sign
            Vector3 sp = new Vector3(12f, 0, 12f);
            mb.Box(sp + new Vector3(0, 6f, 0), new Vector3(0.5f, 12f, 0.5f), Metal, Metal, Metal);
            mb.Box(sp + new Vector3(0, 12.6f, 0), new Vector3(5.5f, 3f, 0.6f), C(250, 200, 70), C(250, 200, 70), C(250, 200, 70));
            mb.glow = 1f;
            mb.Panel(sp + new Vector3(0, 12.6f, 0.32f), 4.6f, 2.2f, C(255, 120, 60), f);
            mb.Panel(sp + new Vector3(0, 12.6f, -0.32f), 4.6f, 2.2f, C(255, 120, 60), Quaternion.identity);
            // arrow of bulbs
            for (int k = 0; k < 6; k++) mb.Box(sp + new Vector3(-2.4f + k * 0.8f, 10.6f - Mathf.Abs(k - 2.5f) * 0.25f, 0.4f), new Vector3(0.22f, 0.22f, 0.1f), C(255, 236, 150), C(255, 236, 150), C(255, 236, 150));
            mb.glow = 0f;
            st.boxes.Add(new ColliderBox(mb.X(sp + new Vector3(0, 6f, 0)), new Vector3(0.6f, 12f, 0.6f), mb.Rot));
            st.lights.Add(new LightSpot { pos = mb.X(sp + new Vector3(0, 12.6f, 0.8f)), color = C(255, 150, 70), haloSize = 6f, kind = LightKind.Flicker, phase = 3f });
            // water tower behind
            Vector3 wt = new Vector3(4f, 0, -16f);
            for (int k = 0; k < 4; k++) { float a = k * 1.5708f + 0.785f; mb.Beam(wt + new Vector3(Mathf.Cos(a) * 2.6f, 0, Mathf.Sin(a) * 2.6f), wt + new Vector3(Mathf.Cos(a) * 1.8f, 9f, Mathf.Sin(a) * 1.8f), 0.25f, Wood); }
            mb.Cylinder(wt + new Vector3(0, 9f, 0), 2.8f, 2.8f, 3.6f, 10, C(150, 112, 80));
            mb.Cylinder(wt + new Vector3(0, 12.6f, 0), 3f, 0.2f, 1.6f, 10, C(110, 84, 64));
            mb.ResetXform();
            Car(st, OnGround(c.x + Mathf.Sin(yaw * Mathf.Deg2Rad + 1.2f) * 12f, c.z + Mathf.Cos(yaw * Mathf.Deg2Rad + 1.2f) * 12f), yaw + 90f, C(200, 120, 60), true);
            // cacti & barrels
            for (int k = 0; k < 6; k++)
            {
                float a = rng.Value() * Mathf.PI * 2f, d = 20f + rng.Value() * 10f;
                Vector3 q = OnGround(p.pos.x + Mathf.Cos(a) * d, p.pos.y + Mathf.Sin(a) * d);
                if (Roads.RoadDistAt(q.x, q.z) < 4f) continue;
                st.Item(Pack.Pick(rng, "cactus_a", "cactus_b", "cactus_c"), q, rng.Value() * 360f, 1.3f + rng.Value() * 0.4f, 0);
                st.boxes.Add(new ColliderBox(q + new Vector3(0, 2f, 0), new Vector3(0.9f, 4f, 0.9f), Quaternion.identity));
            }
            var dq = Quaternion.Euler(0, yaw, 0);
            st.Item("wagon_wheel", c + dq * new Vector3(9.4f, 0.02f, 5.4f), yaw + 8f, 1f, 0);
            for (int k = 0; k < 2; k++) st.Item("barrel", c + dq * new Vector3(-9.6f, 0, -3f + k * 1.1f), k * 50f, 1f, 1);
            st.Item("windpump", c + dq * new Vector3(14f, 0, -14f), yaw, 1.1f, 1);
            st.Item("hitching_post", c + dq * new Vector3(7f, 0, 7.5f), yaw, 1f, 0);
            for (int k = 0; k < 3; k++) { Vector3 tw = OnGround(p.pos.x + rng.Range(-30f, 30f), p.pos.y + rng.Range(-30f, 30f)); if (Roads.RoadDistAt(tw.x, tw.z) > 3f) st.Item("tumbleweed", tw, rng.Value() * 360f, 1f, 0); }
            return st;
        }

        // ------------------------------------------------------------------------- farm
        static Structure Farm(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(303);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            float yaw = FaceRoadYaw(c);
            var q = Quaternion.Euler(0, yaw, 0);
            // barn, silo and farmhouse
            Vector3 barn = c + q * new Vector3(-14f, 0, -6f); barn.y = G(barn.x, barn.z);
            st.Item("barn", barn - new Vector3(0, 0.1f, 0), yaw, 1.35f, 2);
            st.lights.Add(new LightSpot { pos = barn + q * new Vector3(0, 6f, 10.4f * 1.35f * 0.5f + 0.6f), haloSize = 1.5f, range = 10f });
            Vector3 silo = c + q * new Vector3(-4f, 0, -10f); silo.y = G(silo.x, silo.z);
            st.Item("silo", silo, yaw, 1.3f, 1);
            Vector3 home = c + q * new Vector3(16f, 0, 4f); home.y = G(home.x, home.z);
            st.Item("farmhouse_a", home - new Vector3(0, 0.1f, 0), yaw, 1f, 2);
            st.lights.Add(new LightSpot { pos = home + q * new Vector3(0, 2.6f, 4.4f), haloSize = 1.1f });
            st.Item("wood_pile", home + q * new Vector3(6.5f, 0, -1f), yaw, 1f, 1);
            st.Item("scarecrow", c + q * new Vector3(-17f, 0, 30f), yaw + 20f, 1.2f, 0);
            // crop rows beyond the pasture: corn, wheat and sunflowers on tilled soil
            for (int row = 0; row < 6; row++)
                for (int k = 0; k < 9; k++)
                {
                    Vector3 cp = c + q * new Vector3(10f + k * 2.2f, 0, 20f + row * 3.2f); cp.y = G(cp.x, cp.z);
                    if (Roads.RoadDistAt(cp.x, cp.z) < 3f) continue;
                    string crop = row < 2 ? "corn" : row < 4 ? "wheat" : "sunflower";
                    st.Item(crop, cp, yaw + rng.Value() * 40f, 0.9f + rng.Value() * 0.25f, 0);
                    if (k % 2 == 0) st.Item("soil_patch", cp - new Vector3(0, 0.12f, 0), yaw, 0.6f, 0);
                }
            // windmill with spinning fan
            Vector3 wm = c + q * new Vector3(4f, 0, -20f); wm.y = G(wm.x, wm.z);
            for (int k = 0; k < 4; k++)
            {
                float a = k * 1.5708f + 0.785f;
                mb.Beam(wm + new Vector3(Mathf.Cos(a) * 2f, 0, Mathf.Sin(a) * 2f), wm + new Vector3(Mathf.Cos(a) * 0.35f, 13f, Mathf.Sin(a) * 0.35f), 0.15f, Metal);
            }
            for (int k = 1; k < 4; k++) mb.Cylinder(wm + new Vector3(0, k * 3.2f, 0), 2f - k * 0.42f, 2f - k * 0.42f, 0.12f, 4, Metal, false, false, 0.785f);
            mb.Box(wm + new Vector3(0, 13.2f, 0), new Vector3(0.6f, 0.6f, 1.6f), Metal);
            st.boxes.Add(new ColliderBox(wm + new Vector3(0, 3f, 0), new Vector3(3f, 6f, 3f), Quaternion.identity));
            var fan = new Part { name = "Windmill", pivot = wm + new Vector3(0, 13.2f, -0.9f), axis = Vector3.forward, speed = 70f };
            for (int b = 0; b < 12; b++)
            {
                float a = b / 12f * Mathf.PI * 2f;
                Vector3 d = new Vector3(Mathf.Cos(a), Mathf.Sin(a), 0);
                Vector3 side = new Vector3(-d.y, d.x, 0) * 0.32f;
                fan.mb.Quad(d * 0.4f - side * 0.5f, d * 2.6f - side, d * 2.6f + side, d * 0.4f + side * 0.5f, C(220, 220, 214));
                fan.mb.Quad(d * 0.4f + side * 0.5f, d * 2.6f + side, d * 2.6f - side, d * 0.4f - side * 0.5f, C(190, 190, 184));
            }
            fan.mb.Cylinder(new Vector3(0, 0, -0.2f), 0.3f, 0.3f, 0.4f, 6, Dark);
            st.parts.Add(fan);
            // tail vane
            mb.Box(wm + new Vector3(0, 13.2f, 1.8f), new Vector3(0.08f, 1.2f, 2f), C(200, 60, 50));
            // fences, hay bales, tractor, cows
            // pasture fence (rails), hay rolls, tractor
            void Rail(Vector3 a0, Vector3 a1)
            {
                Vector3 d = a1 - a0; d.y = 0;
                int n = Mathf.Max(1, Mathf.RoundToInt(d.magnitude / 2.1f));
                float fy = Mathf.Atan2(d.x, d.z) * Mathf.Rad2Deg;
                for (int k = 0; k < n; k++)
                {
                    Vector3 fp = Vector3.Lerp(a0, a1, (k + 0.5f) / n); fp.y = G(fp.x, fp.z);
                    if (Roads.RoadDistAt(fp.x, fp.z) < 2f) continue;
                    st.Item("fence_rail", fp, fy + 90f, 1f, 0);
                }
                st.boxes.Add(new ColliderBox((a0 + a1) * 0.5f + new Vector3(0, G((a0.x + a1.x) * 0.5f, (a0.z + a1.z) * 0.5f) + 0.6f, 0), new Vector3(0.25f, 1.2f, d.magnitude), Quaternion.Euler(0, fy, 0)));
            }
            Rail(c + q * new Vector3(-30f, 0, 14f), c + q * new Vector3(-30f, 0, 40f));
            Rail(c + q * new Vector3(-30f, 0, 40f), c + q * new Vector3(-4f, 0, 40f));
            Rail(c + q * new Vector3(-4f, 0, 40f), c + q * new Vector3(-4f, 0, 22f));
            for (int k = 0; k < 7; k++)
            {
                Vector3 hb = c + q * new Vector3(-36f + k * 3.2f, 0, -18f + (k % 2) * 2f); hb.y = G(hb.x, hb.z);
                st.Item(k % 3 == 2 ? "hay_stack" : "hay_roll", hb, yaw + k * 23f, 1.1f, 1);
            }
            Tractor(st, c + q * new Vector3(2f, 0, 12f), yaw + 40f);
            st.Item("p_flatbed", OnGround(c.x + (q * new Vector3(8f, 0, -8f)).x, c.z + (q * new Vector3(8f, 0, -8f)).z), yaw - 70f);
            return st;
        }

        static void Tractor(Structure st, Vector3 pos, float yaw)
        {
            var mb = st.mb;
            pos.y = G(pos.x, pos.z);
            mb.SetXform(pos, yaw);
            Color32 g = C(60, 150, 70), y = C(240, 200, 60);
            mb.Box(new Vector3(0, 1.3f, 0.6f), new Vector3(1.3f, 1.1f, 2.4f), g, g, g);
            mb.Box(new Vector3(0, 2.1f, -0.8f), new Vector3(1.6f, 1.6f, 1.4f), g, g, g);
            mb.Box(new Vector3(0, 3.0f, -0.8f), new Vector3(1.9f, 0.12f, 1.7f), y, y, y);
            mb.Panel(new Vector3(0, 2.3f, -0.08f), 1.3f, 1f, Glass, Quaternion.Euler(0, 180, 0));
            mb.Cylinder(new Vector3(0.4f, 1.8f, 1.4f), 0.08f, 0.08f, 1.4f, 5, Dark);
            mb.ResetXform();
            mb.SetXform(pos, yaw);
            Vector3 r = mb.Rot * Vector3.right;
            Vector3 rl = mb.X(new Vector3(-0.95f, 0.85f, -0.8f)), rr = mb.X(new Vector3(0.95f, 0.85f, -0.8f)), fl = mb.X(new Vector3(-0.8f, 0.5f, 1.4f)), fr = mb.X(new Vector3(0.8f, 0.5f, 1.4f));
            mb.ResetXform();
            mb.Tube(rl - r * 0.3f, rl + r * 0.3f, 0.85f, 0.85f, 10, Dark, true);
            mb.Tube(rr - r * 0.3f, rr + r * 0.3f, 0.85f, 0.85f, 10, Dark, true);
            mb.Tube(fl - r * 0.2f, fl + r * 0.2f, 0.5f, 0.5f, 8, Dark, true);
            mb.Tube(fr - r * 0.2f, fr + r * 0.2f, 0.5f, 0.5f, 8, Dark, true);
            st.boxes.Add(new ColliderBox(pos + new Vector3(0, 1.4f, 0), new Vector3(2.2f, 2.8f, 3.6f), Quaternion.Euler(0, yaw, 0)));
        }

        static void Cow(Structure st, Vector3 pos, float yaw, Rng rng)
        {
            var mb = st.mb;
            mb.SetXform(pos, yaw);
            bool brown = rng.Chance(0.35f);
            Color32 body = brown ? C(140, 90, 60) : C(240, 240, 236), spot = brown ? C(240, 236, 226) : C(40, 40, 44);
            mb.Box(new Vector3(0, 1.1f, 0), new Vector3(0.9f, 0.8f, 1.8f), body, body, body);
            mb.Box(new Vector3(0.25f, 1.2f, 0.2f), new Vector3(0.92f, 0.5f, 0.6f), spot, spot, spot);
            mb.Box(new Vector3(0, 1.35f, 1.1f), new Vector3(0.5f, 0.5f, 0.6f), body, body, body);
            mb.Box(new Vector3(0, 1.2f, 1.45f), new Vector3(0.42f, 0.3f, 0.2f), C(230, 170, 160), C(230, 170, 160), C(230, 170, 160));
            mb.Box(new Vector3(-0.32f, 1.6f, 1.0f), new Vector3(0.25f, 0.1f, 0.1f), body, body, body);
            mb.Box(new Vector3(0.32f, 1.6f, 1.0f), new Vector3(0.25f, 0.1f, 0.1f), body, body, body);
            for (int k = 0; k < 4; k++) mb.Box(new Vector3(k % 2 == 0 ? -0.3f : 0.3f, 0.35f, k < 2 ? 0.65f : -0.65f), new Vector3(0.18f, 0.7f, 0.18f), body, body, body);
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 1f, 0.2f)), new Vector3(1f, 1.4f, 2.4f), mb.Rot));
            mb.ResetXform();
        }

        // ------------------------------------------------------------------------- lighthouse
        static Structure Lighthouse(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(404);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            float H = 22f;
            int bands = 6;
            for (int k = 0; k < bands; k++)
            {
                float y0 = k * H / bands, y1 = (k + 1) * H / bands;
                float r0 = Mathf.Lerp(3.2f, 2.3f, y0 / H), r1 = Mathf.Lerp(3.2f, 2.3f, y1 / H);
                mb.Cylinder(c + new Vector3(0, y0, 0), r0, r1, y1 - y0, 14, k % 2 == 0 ? White : C(200, 50, 46), false);
            }
            mb.Cylinder(c + new Vector3(0, H, 0), 3.2f, 3.2f, 0.35f, 14, Dark);
            for (int k = 0; k < 14; k++)
            {
                float a = k / 14f * Mathf.PI * 2f;
                mb.Box(c + new Vector3(Mathf.Cos(a) * 3.05f, H + 0.85f, Mathf.Sin(a) * 3.05f), new Vector3(0.08f, 1f, 0.08f), Dark);
            }
            mb.Cylinder(c + new Vector3(0, H + 1.3f, 0), 3.15f, 3.15f, 0.08f, 14, Dark, false);
            mb.glow = 1f;
            mb.Cylinder(c + new Vector3(0, H + 0.35f, 0), 1.7f, 1.7f, 2.6f, 8, C(255, 240, 190), false);
            mb.glow = 0f;
            mb.Cylinder(c + new Vector3(0, H + 2.95f, 0), 2f, 0.3f, 1.6f, 8, C(200, 50, 46));
            mb.Box(c + new Vector3(0, H + 4.8f, 0), new Vector3(0.12f, 0.8f, 0.12f), Dark);
            st.boxes.Add(new ColliderBox(c + new Vector3(0, H * 0.5f, 0), new Vector3(5.6f, H, 5.6f), Quaternion.identity));
            mb.glow = 1f; mb.Panel(c + new Vector3(0, 1.4f, -3.22f), 1.2f, 2.2f, C(120, 80, 60), Quaternion.identity); mb.glow = 0f;
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, H + 1.6f, 0), color = C(255, 236, 180), haloSize = 7f, range = 0f });
            var beam = new Part { name = "Beam", pivot = c + new Vector3(0, H + 1.6f, 0), axis = Vector3.up, speed = 40f, glowMaterial = true };
            for (int s = -1; s <= 1; s += 2)
            {
                float L = 70f, w0 = 0.5f, w1 = 7f;
                Vector3 dir = new Vector3(s, 0, 0);
                Vector3 up = Vector3.up;
                Vector3 fwd = new Vector3(0, 0, 1);
                beam.mb.Quad(dir * 0.5f - fwd * w0, dir * L - fwd * w1, dir * L + fwd * w1, dir * 0.5f + fwd * w0, C(255, 240, 200));
                beam.mb.Quad(dir * 0.5f + fwd * w0, dir * L + fwd * w1, dir * L - fwd * w1, dir * 0.5f - fwd * w0, C(255, 240, 200));
                beam.mb.Quad(dir * 0.5f - up * w0, dir * L - up * w1, dir * L + up * w1, dir * 0.5f + up * w0, C(255, 240, 200));
                beam.mb.Quad(dir * 0.5f + up * w0, dir * L + up * w1, dir * L - up * w1, dir * 0.5f - up * w0, C(255, 240, 200));
            }
            st.parts.Add(beam);
            // keeper's cottage
            float yaw = FaceRoadYaw(c + new Vector3(0, 0, 0));
            House(st, c + Quaternion.Euler(0, yaw, 0) * new Vector3(9f, 0, 2f), yaw, 7f, 6f, 3.2f, White, C(200, 50, 46), rng, true, false);
            // rocks around the headland
            for (int k = 0; k < 10; k++)
            {
                float a = rng.Value() * Mathf.PI * 2f, d = 14f + rng.Value() * 12f;
                Vector3 q = OnGround(c.x + Mathf.Cos(a) * d, c.z + Mathf.Sin(a) * d);
                if (Roads.RoadDistAt(q.x, q.z) < 3f) continue;
                Props.Rock(mb, null, st.col, q, new Vector3(1.6f, 1.1f, 1.4f) * (0.7f + rng.Value()), rng, C(140, 136, 130), false);
            }
            // a wreck washed up on the nearest stretch of beach, and a lifebuoy by the door
            for (int k = 0; k < 64; k++)
            {
                float a = k * 0.618f * Mathf.PI * 2f, d = 30f + (k % 8) * 6f;
                Vector3 w = OnGround(c.x + Mathf.Cos(a) * d, c.z + Mathf.Sin(a) * d);
                if (w.y < 0.3f || w.y > 1.6f || Roads.RoadDistAt(w.x, w.z) < 12f) continue;
                st.Item("shipwreck_b", w - new Vector3(0, 0.6f, 0), a * Mathf.Rad2Deg + 70f, 1f, 2);
                st.Item("anchor", OnGround(w.x + 6f, w.z + 3f), 40f, 1.6f, 0);
                break;
            }
            st.Item("lifebuoy", c + new Vector3(0, 1.5f, -3.4f), 0f, 1.2f, 0);
            return st;
        }

        // ------------------------------------------------------------------------- cabin & dock
        static Structure Cabin(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(505);
            var mb = st.mb;
            var lake = World.Lakes[0];
            Vector3 c = At(p, 0, 0);
            Vector2 toLake = (lake.center - p.pos).normalized;
            float yaw = Mathf.Atan2(toLake.x, toLake.y) * Mathf.Rad2Deg;
            mb.SetXform(c, yaw);
            float w = 9f, d = 7f;
            mb.ResetXform();
            st.Item("log_cabin", c - new Vector3(0, 0.1f, 0), yaw, 1f, 2);
            var cq = Quaternion.Euler(0, yaw, 0);
            st.emitters.Add(new Emitter { kind = EmitterKind.Smoke, pos = c + cq * new Vector3(2.4f, 7.6f, -1.5f) });
            st.lights.Add(new LightSpot { pos = c + cq * new Vector3(0, 2.8f, 6.6f), haloSize = 1.3f, range = 9f });
            st.Item("wood_pile", c + cq * new Vector3(7.8f, 0, -2f), yaw + 90f, 1f, 1);
            st.Item("camp_chair", OnGround((c + cq * new Vector3(-2.5f, 0, 9.5f)).x, (c + cq * new Vector3(-2.5f, 0, 9.5f)).z), yaw + 160f, 1f, 0);
            st.Item("camp_chair", OnGround((c + cq * new Vector3(-1f, 0, 10f)).x, (c + cq * new Vector3(-1f, 0, 10f)).z), yaw + 200f, 1f, 0);
            st.Item("firepit", OnGround((c + cq * new Vector3(-1.8f, 0, 12f)).x, (c + cq * new Vector3(-1.8f, 0, 12f)).z), 0f, 1.2f, 0);
            // dock out over the water
            Vector2 dir = toLake;
            Vector2 start = p.pos + dir * 10f;
            for (int k = 0; k < 40 && lake.Distance(start.x, start.y) > lake.radius - 2f; k++) start += dir * 1f;
            Vector3 dockStart = new Vector3(start.x, lake.level + 0.55f, start.y);
            Vector3 df = new Vector3(dir.x, 0, dir.y), dr = new Vector3(dir.y, 0, -dir.x);
            float len = 16f;
            for (int k = 0; k < len / 0.6f; k++)
            {
                Vector3 pc = dockStart + df * (k * 0.6f);
                mb.BoxRot(pc, new Vector3(2.4f, 0.12f, 0.52f), Quaternion.LookRotation(df), MathUtil.Jitter(Wood, 0.08f, (k * 0.37f) % 1f), true);
            }
            for (int k = 0; k <= 4; k++)
                for (int s = -1; s <= 1; s += 2)
                {
                    Vector3 pc = dockStart + df * (k * len / 4f) + dr * (s * 1.1f);
                    mb.Box(pc + new Vector3(0, -1.2f, 0), new Vector3(0.22f, 2.6f, 0.22f), WoodDark);
                }
            st.boxes.Add(new ColliderBox(dockStart + df * (len * 0.5f - 0.3f) + new Vector3(0, -0.1f, 0), new Vector3(2.4f, 0.3f, len + 0.6f), Quaternion.LookRotation(df)));
            // rowboat bobbing beside the dock
            var boat = new Part { name = "Boat", pivot = dockStart + df * (len * 0.7f) + dr * 2.8f + new Vector3(0, -0.45f, 0), anim = PartAnim.Bob, speed = 1f, rot = Quaternion.LookRotation(df) };
            boat.mb.Box(new Vector3(0, 0.25f, 0), new Vector3(1.3f, 0.5f, 3.6f), C(220, 220, 214), C(60, 110, 160), C(60, 110, 160));
            boat.mb.Box(new Vector3(0, 0.5f, 0), new Vector3(1.0f, 0.1f, 3.0f), C(150, 110, 70), C(150, 110, 70), C(150, 110, 70));
            boat.mb.Tube(new Vector3(-0.6f, 0.55f, 0.2f), new Vector3(-1.6f, 0.4f, -0.9f), 0.05f, 0.05f, 4, Wood, true);
            st.parts.Add(boat);
            // canoe pulled up on the shore and a seaplane moored off the end of the dock
            Vector3 cn = dockStart - df * 3f + dr * 4f; cn.y = G(cn.x, cn.z);
            st.Item("canoe", cn, Mathf.Atan2(df.x, df.z) * Mathf.Rad2Deg + 20f, 1f, 0);
            Vector3 sp = dockStart + df * (len + 9f) - dr * 3f; sp.y = lake.level - 0.35f;
            st.Item("seaplane", sp, Mathf.Atan2(-dr.x, -dr.z) * Mathf.Rad2Deg, 1f, 1);
            return st;
        }

        // ------------------------------------------------------------------------- campsite
        static Structure Campsite(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(606);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            // fire ring
            for (int k = 0; k < 10; k++) { float a = k / 10f * Mathf.PI * 2f; mb.Blob(c + new Vector3(Mathf.Cos(a) * 1.1f, 0.15f, Mathf.Sin(a) * 1.1f), new Vector3(0.3f, 0.22f, 0.3f), Stone, rng, 0.3f); }
            for (int k = 0; k < 4; k++) { float a = k * 0.9f; mb.Tube(c + new Vector3(Mathf.Cos(a) * 0.6f, 0.1f, Mathf.Sin(a) * 0.6f), c + new Vector3(-Mathf.Cos(a) * 0.3f, 0.6f, -Mathf.Sin(a) * 0.3f), 0.1f, 0.08f, 5, WoodDark, true); }
            mb.glow = 2.2f; mb.Blob(c + new Vector3(0, 0.25f, 0), new Vector3(0.45f, 0.3f, 0.45f), C(255, 140, 40), rng, 0.3f); mb.glow = 0f;
            st.Item("campfire", c, 0f, 1.1f, 0);
            st.emitters.Add(new Emitter { kind = EmitterKind.Fire, pos = c + new Vector3(0, 0.3f, 0) });
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, 1f, 0), color = C(255, 150, 60), haloSize = 3f, range = 16f, intensity = 2f, kind = LightKind.Flicker, nightOnly = false });
            // log benches
            for (int k = 0; k < 3; k++)
            {
                float a = k / 3f * Mathf.PI * 2f + 0.5f;
                Vector3 lb = c + new Vector3(Mathf.Cos(a) * 3.4f, 0, Mathf.Sin(a) * 3.4f); lb.y = G(lb.x, lb.z);
                st.Item(k == 1 ? "camp_chair" : "log_bench", lb, -a * Mathf.Rad2Deg - 90f, 1.1f, 0);
            }
            st.Item("lantern", c + new Vector3(2f, 0.02f, 1.2f), 0f, 1.4f, 0);
            // tents
            string[] tents = { "tent_a", "tent_c", "tent_b" };
            for (int k = 0; k < 3; k++)
            {
                float a = k / 3f * Mathf.PI * 2f + 1.6f;
                Vector3 tp = c + new Vector3(Mathf.Cos(a) * 9f, 0, Mathf.Sin(a) * 9f); tp.y = G(tp.x, tp.z);
                float yaw = Mathf.Atan2(c.x - tp.x, c.z - tp.z) * Mathf.Rad2Deg;
                st.Item(tents[k], tp, yaw, 1f, 1);
                st.Item("sleeping_bag", tp + Quaternion.Euler(0, yaw, 0) * new Vector3(1.6f, 0.05f, 2.4f), yaw + 80f, 1f, 0);
            }
            // picnic table and a vintage camper
            Vector3 pt = c + new Vector3(5f, 0, -6f); pt.y = G(pt.x, pt.z);
            mb.Box(pt + new Vector3(0, 0.8f, 0), new Vector3(2f, 0.1f, 1f), Wood); mb.Box(pt + new Vector3(0, 0.45f, 0.8f), new Vector3(2f, 0.08f, 0.35f), Wood); mb.Box(pt + new Vector3(0, 0.45f, -0.8f), new Vector3(2f, 0.08f, 0.35f), Wood);
            mb.Box(pt + new Vector3(-0.8f, 0.4f, 0), new Vector3(0.1f, 0.8f, 1.8f), WoodDark); mb.Box(pt + new Vector3(0.8f, 0.4f, 0), new Vector3(0.1f, 0.8f, 1.8f), WoodDark);
            Vector3 cv = c + new Vector3(-10f, 0, -4f); cv.y = G(cv.x, cv.z);
            st.Item("p_rv", cv, 30f, 1f, 1);
            // string lights between trees: a few warm halos
            for (int k = 0; k < 5; k++) st.lights.Add(new LightSpot { pos = c + new Vector3(-6f + k * 3f, 3.2f + Mathf.Sin(k) * 0.2f, 6f), color = C(255, 220, 140), haloSize = 0.8f });
            return st;
        }

        // ------------------------------------------------------------------------- fire lookout
        static Structure Lookout(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            float H = 15f;
            for (int k = 0; k < 4; k++)
            {
                float x = k % 2 == 0 ? -1 : 1, z = k < 2 ? -1 : 1;
                mb.Beam(c + new Vector3(x * 3.2f, 0, z * 3.2f), c + new Vector3(x * 2.1f, H, z * 2.1f), 0.32f, Wood);
                st.boxes.Add(new ColliderBox(c + new Vector3(x * 3f, 2f, z * 3f), new Vector3(0.5f, 4f, 0.5f), Quaternion.identity));
            }
            for (int lvl = 1; lvl <= 3; lvl++)
            {
                float y0 = (lvl - 1) * H / 3f, y1 = lvl * H / 3f;
                float r0 = Mathf.Lerp(3.2f, 2.1f, y0 / H), r1 = Mathf.Lerp(3.2f, 2.1f, y1 / H);
                for (int s = 0; s < 4; s++)
                {
                    Vector3 a0, a1, b0, b1;
                    Vector3 dA = s == 0 ? new Vector3(-1, 0, -1) : s == 1 ? new Vector3(1, 0, -1) : s == 2 ? new Vector3(1, 0, 1) : new Vector3(-1, 0, 1);
                    Vector3 dB = s == 0 ? new Vector3(1, 0, -1) : s == 1 ? new Vector3(1, 0, 1) : s == 2 ? new Vector3(-1, 0, 1) : new Vector3(-1, 0, -1);
                    a0 = c + dA * r0 + new Vector3(0, y0, 0); a1 = c + dA * r1 + new Vector3(0, y1, 0);
                    b0 = c + dB * r0 + new Vector3(0, y0, 0); b1 = c + dB * r1 + new Vector3(0, y1, 0);
                    mb.Beam(a0, b1, 0.14f, WoodDark); mb.Beam(b0, a1, 0.14f, WoodDark);
                    mb.Beam(a1, b1, 0.16f, Wood);
                }
            }
            // cabin on top
            mb.Box(c + new Vector3(0, H + 0.15f, 0), new Vector3(6f, 0.3f, 6f), Wood);
            mb.Box(c + new Vector3(0, H + 0.8f, 0), new Vector3(4.6f, 1.2f, 4.6f), C(170, 120, 80));
            mb.glow = 1f;
            for (int s = 0; s < 4; s++)
            {
                var q = Quaternion.Euler(0, s * 90f, 0);
                mb.Panel(c + new Vector3(0, H + 2.1f, 0) + q * new Vector3(0, 0, -2.31f), 4.2f, 1.4f, WarmWin, q);
            }
            mb.glow = 0f;
            for (int s = 0; s < 4; s++) { float x = s % 2 == 0 ? -2.2f : 2.2f, z = s < 2 ? -2.2f : 2.2f; mb.Box(c + new Vector3(x, H + 2.2f, z), new Vector3(0.16f, 1.6f, 0.16f), WoodDark); }
            mb.Cylinder(c + new Vector3(0, H + 2.9f, 0), 3.9f, 0.2f, 1.8f, 4, C(90, 70, 58), false, true, Mathf.PI * 0.25f);
            // railing
            for (int s = 0; s < 4; s++) { var q = Quaternion.Euler(0, s * 90f, 0); mb.Beam(c + q * new Vector3(-2.9f, H + 1.1f, -2.9f), c + q * new Vector3(2.9f, H + 1.1f, -2.9f), 0.08f, Wood); }
            // zig-zag stairs
            for (int k = 0; k < 5; k++)
            {
                float y0 = k * H / 5f, y1 = (k + 1) * H / 5f;
                float x = k % 2 == 0 ? -1.2f : 1.2f;
                mb.Beam(c + new Vector3(-x, y0, 0.2f), c + new Vector3(x, y1, 0.2f), 0.5f, WoodDark);
            }
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, H + 2.1f, 0), haloSize = 3f, range = 0f });
            return st;
        }

        // ------------------------------------------------------------------------- ski lodge & chairlift
        static Structure Lodge(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(808);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            float yaw = FaceRoadYaw(c);
            mb.SetXform(c, yaw);
            // A-frame
            float W = 14f, L = 18f, H = 12f;
            mb.Box(new Vector3(0, 0.4f, 0), new Vector3(W + 1f, 0.8f, L + 1f), Stone, Stone, Stone);
            mb.Gable(new Vector3(0, 0.8f, 0), W, L, H, 0.8f, Snow, C(150, 104, 70));
            mb.Gable(new Vector3(0, 0.78f, 0), W, L, H, 0.85f, C(110, 60, 50), C(150, 104, 70));
            var f = Quaternion.Euler(0, 180, 0);
            mb.glow = 1f;
            mb.Panel(new Vector3(0, 4.5f, L * 0.5f + 0.05f), 6f, 6.5f, WarmWin, f);
            mb.Panel(new Vector3(0, 9f, L * 0.5f + 0.05f), 2.4f, 2f, WarmWin, f);
            mb.glow = 0f;
            for (int k = -1; k <= 1; k++) mb.Panel(new Vector3(k * 2f, 4.5f, L * 0.5f + 0.07f), 0.18f, 6.5f, WoodDark, f);
            mb.Panel(new Vector3(0, 4.5f, L * 0.5f + 0.07f), 6f, 0.18f, WoodDark, f);
            // side wing
            mb.Box(new Vector3(W * 0.5f + 4f, 2.4f, -2f), new Vector3(8f, 4.8f, 10f), C(150, 104, 70), C(150, 104, 70), C(150, 104, 70));
            mb.Gable(new Vector3(W * 0.5f + 4f, 4.8f, -2f), 8f, 10f, 3f, 0.5f, Snow, C(150, 104, 70));
            mb.glow = 1f;
            for (int k = -1; k <= 1; k++) mb.Panel(new Vector3(W * 0.5f + 4f + k * 2.4f, 2.6f, 3.03f), 1.4f, 1.3f, WarmWin, f);
            mb.glow = 0f;
            mb.Box(new Vector3(-W * 0.2f, H * 0.7f, -L * 0.3f), new Vector3(1.2f, 6f, 1.2f), Stone, Stone, Stone);
            st.emitters.Add(new Emitter { kind = EmitterKind.Smoke, pos = mb.X(new Vector3(-W * 0.2f, H * 0.7f + 3.2f, -L * 0.3f)), scale = 1.2f });
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 4f, 0)), new Vector3(W, 8f, L + 1f), mb.Rot));
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(W * 0.5f + 4f, 2.4f, -2f)), new Vector3(8f, 4.8f, 10f), mb.Rot));
            st.lights.Add(new LightSpot { pos = mb.X(new Vector3(0, 3f, L * 0.5f + 2f)), haloSize = 2.5f, range = 16f, intensity = 1.4f });
            // ski racks
            for (int k = 0; k < 6; k++) mb.Box(new Vector3(-W * 0.5f - 2f, 1f, -4f + k * 0.5f), new Vector3(0.06f, 1.8f, 0.1f), rng.Pick(new[] { Red, C(60, 120, 200), C(240, 200, 60) }));
            mb.ResetXform();
            var lq = Quaternion.Euler(0, yaw, 0);
            Vector3 sm = c + lq * new Vector3(-10f, 0, 14f); sm.y = G(sm.x, sm.z);
            st.Item("snowman", sm, yaw, 1.3f, 1);
            Vector3 xt = c + lq * new Vector3(9f, 0, 14f); xt.y = G(xt.x, xt.z);
            st.Item("xmas_tree", xt, 0f, 1.5f, 1);
            st.lights.Add(new LightSpot { pos = xt + new Vector3(0, 4f, 0), color = C(255, 220, 140), haloSize = 2f, nightOnly = true });
            for (int k = 0; k < 3; k++) { Vector3 sl = c + lq * new Vector3(-6f + k * 1.6f, 0, 12f); sl.y = G(sl.x, sl.z); st.Item("sled", sl, yaw + 90f + k * 8f, 1f, 0); }
            Vector3 ig = c + lq * new Vector3(-22f, 0, 4f); ig.y = G(ig.x, ig.z);
            st.Item("igloo", ig - new Vector3(0, 0.2f, 0), yaw + 60f, 1.3f, 2);
            st.Item("log_pile", c + lq * new Vector3(-W * 0.5f - 2.5f, 0, 4f), yaw, 1f, 1);
            // chairlift up the slope
            Chairlift(st, c + Quaternion.Euler(0, yaw, 0) * new Vector3(14f, 0, -14f), new Vector3(-210f, 0, 560f));
            return st;
        }

        static void Chairlift(Structure st, Vector3 bottom, Vector3 topXZ)
        {
            var mb = st.mb;
            bottom.y = G(bottom.x, bottom.z);
            Vector3 top = OnGround(topXZ.x, topXZ.z);
            Vector3 dir = top - bottom; dir.y = 0;
            float len = dir.magnitude; dir /= len;
            Vector3 right = new Vector3(dir.z, 0, -dir.x);
            int towers = Mathf.Max(3, Mathf.RoundToInt(len / 28f));
            var cableUp = new List<Vector3>();
            var cableDown = new List<Vector3>();
            float cableH = 9f;
            for (int k = 0; k <= towers; k++)
            {
                Vector3 tp = bottom + dir * (len * k / towers); tp.y = G(tp.x, tp.z);
                bool station = k == 0 || k == towers;
                if (station)
                {
                    mb.Box(tp + new Vector3(0, 1.5f, 0), new Vector3(4f, 3f, 4f), C(110, 80, 60));
                    mb.Box(tp + new Vector3(0, cableH, 0), new Vector3(6f, 0.6f, 3f), C(80, 84, 92));
                    mb.Box(tp + new Vector3(0, cableH * 0.5f + 1.5f, 0), new Vector3(0.6f, cableH - 3f, 0.6f), Metal);
                    st.boxes.Add(new ColliderBox(tp + new Vector3(0, 1.5f, 0), new Vector3(4f, 3f, 4f), Quaternion.identity));
                }
                else
                {
                    mb.Box(tp + new Vector3(0, cableH * 0.5f, 0), new Vector3(0.5f, cableH, 0.5f), Metal);
                    mb.Beam(tp + new Vector3(0, cableH, 0) - right * 2.2f, tp + new Vector3(0, cableH, 0) + right * 2.2f, 0.25f, Metal);
                    st.boxes.Add(new ColliderBox(tp + new Vector3(0, cableH * 0.5f, 0), new Vector3(0.6f, cableH, 0.6f), Quaternion.identity));
                }
                cableUp.Add(tp + new Vector3(0, cableH - 0.1f, 0) + right * 2f);
                cableDown.Insert(0, tp + new Vector3(0, cableH - 0.1f, 0) - right * 2f);
            }
            for (int k = 0; k < cableUp.Count - 1; k++) { mb.Beam(cableUp[k], cableUp[k + 1], 0.05f, Dark); mb.Beam(cableDown[cableDown.Count - 1 - k], cableDown[cableDown.Count - 2 - k], 0.05f, Dark); }
            var path = new List<Vector3>(cableUp);
            path.AddRange(cableDown);
            var chairs = new Part { name = "Chairlift", anim = PartAnim.Chairlift, speed = 2.2f, path = path };
            // a single chair mesh (pivot at the grip); the runtime clones it along the cable
            Color32 seat = C(60, 110, 190);
            chairs.mb.Box(new Vector3(0, -0.9f, 0), new Vector3(0.06f, 1.8f, 0.06f), Dark);
            chairs.mb.Box(new Vector3(0, -1.8f, 0), new Vector3(1.6f, 0.12f, 0.6f), seat);
            chairs.mb.Box(new Vector3(0, -1.45f, -0.28f), new Vector3(1.6f, 0.6f, 0.08f), seat);
            chairs.mb.Box(new Vector3(0, -1.5f, 0.32f), new Vector3(1.6f, 0.05f, 0.05f), Dark);
            st.parts.Add(chairs);
        }

        // ------------------------------------------------------------------------- observatory
        static Structure Observatory(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            mb.Cylinder(c, 6.4f, 6.4f, 0.5f, 16, Stone);
            mb.Cylinder(c + new Vector3(0, 0.5f, 0), 6f, 6f, 5f, 16, White, false);
            mb.Cylinder(c + new Vector3(0, 5.5f, 0), 6.3f, 6.3f, 0.3f, 16, C(180, 184, 190));
            st.boxes.Add(new ColliderBox(c + new Vector3(0, 3f, 0), new Vector3(12f, 6f, 12f), Quaternion.identity));
            mb.Panel(c + new Vector3(0, 1.7f, -6.02f), 1.4f, 2.4f, Door, Quaternion.identity);
            mb.glow = 1f;
            for (int k = 0; k < 6; k++) { float a = k / 6f * Mathf.PI * 2f + 0.5f; mb.Panel(c + new Vector3(Mathf.Cos(a) * 6.03f, 3.6f, Mathf.Sin(a) * 6.03f), 0.9f, 0.9f, WarmWin, Quaternion.LookRotation(-new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)))); }
            mb.glow = 0f;
            var dome = new Part { name = "Dome", pivot = c + new Vector3(0, 5.8f, 0), axis = Vector3.up, speed = 3f };
            int lat = 5, lon = 16;
            for (int i = 0; i < lat; i++)
            {
                float a0 = i / (float)lat * Mathf.PI * 0.5f, a1 = (i + 1) / (float)lat * Mathf.PI * 0.5f;
                for (int j = 0; j < lon; j++)
                {
                    if ((j == 0 || j == 1) && i < lat - 1) continue;   // the slit
                    float b0 = j / (float)lon * Mathf.PI * 2f, b1 = (j + 1) / (float)lon * Mathf.PI * 2f;
                    Vector3 P(float a, float b) { return new Vector3(Mathf.Cos(a) * Mathf.Cos(b), Mathf.Sin(a), Mathf.Cos(a) * Mathf.Sin(b)) * 6.1f; }
                    Color32 dc = MathUtil.Jitter(C(214, 218, 224), 0.03f, (i * 7 + j) * 0.13f % 1f);
                    dome.mb.TriOut(P(a0, b0), P(a1, b0), P(a1, b1), Vector3.zero, dc);
                    dome.mb.TriOut(P(a0, b0), P(a1, b1), P(a0, b1), Vector3.zero, dc);
                }
            }
            // telescope peeking out of the slit
            dome.mb.Tube(new Vector3(0, 0.5f, 0), new Vector3(4.6f, 4.2f, 0.9f), 0.7f, 0.6f, 8, C(60, 64, 72), true);
            dome.mb.Box(new Vector3(0, 0.2f, 0), new Vector3(2.4f, 0.4f, 2.4f), C(60, 64, 72));
            st.parts.Add(dome);
            // little radio dish
            Vector3 dish = c + new Vector3(10f, 0, 4f); dish.y = G(dish.x, dish.z);
            mb.Box(dish + new Vector3(0, 1.5f, 0), new Vector3(0.3f, 3f, 0.3f), Metal);
            mb.Cylinder(dish + new Vector3(0, 3.0f, 0), 0.3f, 2.2f, 1.1f, 12, White, false, true, 0f);
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, 6.5f, -6.4f), haloSize = 1.4f, range = 8f });
            return st;
        }

        // ------------------------------------------------------------------------- radio tower
        static Structure RadioTower(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            Vector3 c = At(p, 0, 0);
            float H = 40f;
            var legs = new Vector3[3];
            for (int k = 0; k < 3; k++) { float a = k / 3f * Mathf.PI * 2f; legs[k] = new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)); }
            for (int k = 0; k < 3; k++)
            {
                mb.Beam(c + legs[k] * 2.6f, c + legs[k] * 0.5f + new Vector3(0, H, 0), 0.2f, k == 0 ? Red : White);
                st.boxes.Add(new ColliderBox(c + legs[k] * 2.4f + new Vector3(0, 2f, 0), new Vector3(0.4f, 4f, 0.4f), Quaternion.identity));
            }
            int seg = 10;
            for (int s = 0; s < seg; s++)
            {
                float y0 = s * H / seg, y1 = (s + 1) * H / seg;
                float r0 = Mathf.Lerp(2.6f, 0.5f, y0 / H), r1 = Mathf.Lerp(2.6f, 0.5f, y1 / H);
                Color32 col = s % 2 == 0 ? Red : White;
                for (int k = 0; k < 3; k++)
                {
                    Vector3 a0 = c + legs[k] * r0 + new Vector3(0, y0, 0), b1 = c + legs[(k + 1) % 3] * r1 + new Vector3(0, y1, 0), a1 = c + legs[k] * r1 + new Vector3(0, y1, 0);
                    mb.Beam(a0, b1, 0.08f, col);
                    mb.Beam(a1, b1, 0.08f, col);
                }
            }
            mb.Box(c + new Vector3(0, H + 3f, 0), new Vector3(0.15f, 6f, 0.15f), White);
            for (int k = 0; k < 3; k++) mb.Cylinder(c + new Vector3(0, H * (0.4f + k * 0.18f), 0) + legs[k] * 0.9f, 0.5f, 0.5f, 0.2f, 8, White);
            mb.glow = 1f;
            mb.Box(c + new Vector3(0, H + 6.2f, 0), new Vector3(0.45f, 0.45f, 0.45f), C(255, 60, 50));
            mb.Box(c + new Vector3(0, H * 0.5f, 0), new Vector3(0.4f, 0.4f, 0.4f), C(255, 60, 50));
            mb.glow = 0f;
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, H + 6.2f, 0), color = C(255, 40, 30), haloSize = 4f, kind = LightKind.Blink });
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, H * 0.5f, 0), color = C(255, 40, 30), haloSize = 3f, kind = LightKind.Blink, phase = 0.5f });
            // equipment hut
            Vector3 hut = c + new Vector3(6f, 0, 2f); hut.y = G(hut.x, hut.z);
            mb.Box(hut + new Vector3(0, 1.4f, 0), new Vector3(3.5f, 2.8f, 3f), C(200, 200, 196));
            mb.Box(hut + new Vector3(0, 2.9f, 0), new Vector3(3.8f, 0.2f, 3.3f), C(120, 120, 120));
            st.boxes.Add(new ColliderBox(hut + new Vector3(0, 1.4f, 0), new Vector3(3.5f, 2.8f, 3f), Quaternion.identity));
            return st;
        }

        // ------------------------------------------------------------------------- wind farm
        static Structure WindFarm(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            var spots = new List<Vector3>();
            // pick local high points around the ridge
            for (int tries = 0; tries < 400 && spots.Count < 6; tries++)
            {
                float a = Noise.Hash(tries, 3, 9) * Mathf.PI * 2f, d = 20f + Noise.Hash(tries, 4, 9) * 150f;
                float x = p.pos.x + Mathf.Cos(a) * d, z = p.pos.y + Mathf.Sin(a) * d;
                float h = G(x, z);
                if (h < 25f || Roads.RoadDistAt(x, z) < 10f || World.GroundNormal(x, z).y < 0.85f) continue;
                bool ok = true;
                foreach (var s in spots) if (Vector2.Distance(new Vector2(s.x, s.z), new Vector2(x, z)) < 55f) ok = false;
                if (!ok) continue;
                if (G(x + 12f, z) > h + 3f || G(x - 12f, z) > h + 3f || G(x, z + 12f) > h + 3f || G(x, z - 12f) > h + 3f) continue;
                spots.Add(new Vector3(x, h, z));
            }
            float windYaw = 245f;
            foreach (var s in spots)
            {
                float H = 34f;
                mb.Cylinder(s + new Vector3(0, -0.5f, 0), 1.6f, 0.9f, H + 0.5f, 10, C(240, 242, 244));
                mb.Cylinder(s + new Vector3(0, -0.5f, 0), 2.6f, 2.6f, 0.9f, 10, Stone);
                var q = Quaternion.Euler(0, windYaw, 0);
                Vector3 nac = s + new Vector3(0, H + 0.9f, 0);
                mb.BoxRot(nac + q * new Vector3(0, 0, -0.8f), new Vector3(2f, 2f, 5f), q, C(236, 238, 240), true);
                st.boxes.Add(new ColliderBox(s + new Vector3(0, 6f, 0), new Vector3(2.4f, 12f, 2.4f), Quaternion.identity));
                mb.glow = 1f; mb.Box(nac + new Vector3(0, 1.1f, 0) + q * new Vector3(0, 0, -2.5f), new Vector3(0.3f, 0.3f, 0.3f), C(255, 60, 50)); mb.glow = 0f;
                st.lights.Add(new LightSpot { pos = nac + new Vector3(0, 1.2f, 0) + q * new Vector3(0, 0, -2.5f), color = C(255, 40, 30), haloSize = 3f, kind = LightKind.Blink, phase = Noise.Hash((int)s.x, (int)s.z, 1) });
                var rotor = new Part { name = "Rotor", pivot = nac + q * new Vector3(0, 0, 1.9f), rot = q, axis = Vector3.forward, speed = 38f + Noise.Hash((int)s.x, 2, 2) * 20f };
                rotor.mb.Blob(Vector3.zero, new Vector3(0.9f, 0.9f, 1.2f), C(236, 238, 240), new Rng(1), 0f);
                for (int b = 0; b < 3; b++)
                {
                    float a = b / 3f * Mathf.PI * 2f;
                    Vector3 d = new Vector3(Mathf.Cos(a), Mathf.Sin(a), 0), side = new Vector3(-d.y, d.x, 0);
                    Vector3 r0 = d * 0.8f, r1 = d * 17f;
                    Color32 bc = C(244, 246, 248);
                    rotor.mb.Quad(r0 - side * 0.7f, r1 - side * 0.25f, r1 + side * 0.15f, r0 + side * 0.6f, bc);
                    rotor.mb.Quad(r0 + side * 0.6f, r1 + side * 0.15f, r1 - side * 0.25f, r0 - side * 0.7f, MathUtil.Jitter(bc, 0.1f, 0.2f));
                }
                st.parts.Add(rotor);
            }
            return st;
        }

        // ------------------------------------------------------------------------- crash site
        static Structure Wreck(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(909);
            var mb = st.mb;
            Vector3 c = OnGround(p.pos.x, p.pos.y);
            float yaw = p.yaw;
            var q = Quaternion.Euler(0, yaw, 0);
            Color32 hull = C(214, 218, 222), stripe = C(60, 96, 150);
            // fuselage, nose-down in the sand
            Vector3 tail = c + q * new Vector3(0, 3.4f, -12f), nose = c + q * new Vector3(0, 0.6f, 9f);
            mb.Tube(nose, tail, 2.3f, 2.1f, 12, hull, false);
            mb.Tube(nose + q * new Vector3(0, -0.05f, 0.1f), tail + q * new Vector3(0, -0.05f, 0.1f), 2.32f, 2.12f, 12, hull, false);
            mb.Tube(nose, nose + q * new Vector3(0, -0.4f, 3.2f), 2.3f, 0.6f, 12, hull, true);
            mb.Tube(nose + q * new Vector3(0, 0.6f, -1f), tail + q * new Vector3(0, 0.6f, 0f), 2.34f, 2.14f, 12, stripe, false);
            mb.Panel(nose + q * new Vector3(0, 1.3f, 1.4f), 1.8f, 0.6f, Glass, q * Quaternion.Euler(-30f, 180f, 0));
            // tail fin and stabilizers
            mb.BoxRot(tail + q * new Vector3(0, 3.2f, -1f), new Vector3(0.3f, 5f, 3.6f), q * Quaternion.Euler(-12f, 0, 0), hull, true);
            mb.BoxRot(tail + q * new Vector3(2.6f, 0.4f, -1f), new Vector3(5f, 0.25f, 2.2f), q * Quaternion.Euler(0, 0, 8f), hull, true);
            // broken wing lying in the sand + an engine
            mb.BoxRot(c + q * new Vector3(-9f, 0.5f, 2f), new Vector3(13f, 0.5f, 3.4f), q * Quaternion.Euler(4f, 18f, -6f), hull, true);
            mb.BoxRot(c + q * new Vector3(7f, 0.8f, -1f), new Vector3(6f, 0.5f, 3.2f), q * Quaternion.Euler(-6f, -10f, 14f), hull, true);
            Vector3 eng = c + q * new Vector3(-6f, 0.9f, 7f);
            mb.Tube(eng, eng + q * new Vector3(0.4f, 0.1f, 3f), 0.95f, 0.85f, 10, C(120, 124, 130), true);
            st.boxes.Add(new ColliderBox(c + q * new Vector3(0, 2f, -1.5f), new Vector3(4.4f, 4.4f, 22f), q * Quaternion.Euler(-7f, 0, 0)));
            st.boxes.Add(new ColliderBox(c + q * new Vector3(-9f, 0.5f, 2f), new Vector3(13f, 0.8f, 3.4f), q * Quaternion.Euler(4f, 18f, -6f)));
            // scattered cargo crates
            for (int k = 0; k < 10; k++)
            {
                Vector3 cr = c + q * new Vector3(rng.Range(-14f, 14f), 0, rng.Range(-18f, 16f)); cr.y = G(cr.x, cr.z) + 0.4f;
                var rr = Quaternion.Euler(rng.Range(-15f, 15f), rng.Value() * 360f, rng.Range(-10f, 10f));
                float s = 0.8f + rng.Value() * 0.8f;
                mb.BoxRot(cr, Vector3.one * s, rr, rng.Chance(0.5f) ? C(170, 130, 80) : C(110, 120, 90), true);
                st.boxes.Add(new ColliderBox(cr, Vector3.one * s, rr));
            }
            st.emitters.Add(new Emitter { kind = EmitterKind.Smoke, pos = eng + new Vector3(0, 0.8f, 0), scale = 0.6f });
            return st;
        }

        // ------------------------------------------------------------------------- mine camp
        static Structure MineCamp(Place p)
        {
            var st = new Structure(p.name);
            var rng = new Rng(1010);
            var mb = st.mb;
            Vector3 c = OnGround(p.pos.x + 8f, p.pos.y + 12f);
            mb.SetXform(c, 200f);
            mb.Box(new Vector3(0, 1.6f, 0), new Vector3(5f, 3.2f, 4f), C(150, 112, 74), C(150, 112, 74), C(150, 112, 74));
            mb.Gable(new Vector3(0, 3.2f, 0), 5f, 4f, 1.4f, 0.3f, C(120, 116, 110), C(150, 112, 74));
            mb.Panel(new Vector3(0, 1.2f, 2.02f), 1f, 2f, Door, Quaternion.Euler(0, 180, 0));
            mb.glow = 1f; mb.Panel(new Vector3(1.6f, 2f, 2.02f), 0.8f, 0.7f, WarmWin, Quaternion.Euler(0, 180, 0)); mb.glow = 0f;
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 1.6f, 0)), new Vector3(5f, 3.2f, 4f), mb.Rot));
            mb.ResetXform();
            st.lights.Add(new LightSpot { pos = c + new Vector3(0, 2.6f, 0), color = C(255, 170, 80), haloSize = 1.4f, kind = LightKind.Flicker });
            // ore carts & barrels
            for (int k = 0; k < 4; k++)
            {
                Vector3 b = OnGround(p.pos.x + rng.Range(4f, 14f), p.pos.y + rng.Range(-10f, -2f));
                mb.Cylinder(b, 0.45f, 0.45f, 1.1f, 8, rng.Chance(0.5f) ? C(140, 90, 60) : C(170, 70, 50));
            }
            Vector3 sign = OnGround(p.pos.x + 12f, p.pos.y - 6f);
            mb.Box(sign + new Vector3(0, 1f, 0), new Vector3(0.15f, 2f, 0.15f), WoodDark);
            mb.Box(sign + new Vector3(0, 2.1f, 0), new Vector3(1.8f, 0.6f, 0.08f), C(196, 160, 110));
            // the old mining train on a stretch of track, a water tower and the usual clutter
            // find a level stretch clear of the mine road for 50 m of track
            Vector3 t0 = Vector3.zero; float ty = 0f; bool found = false;
            for (int k = 0; k < 400 && !found; k++)
            {
                float a = k * 2.39996f, d = 16f + (k % 20) * 2f;
                var cand = OnGround(p.pos.x + Mathf.Cos(a) * d, p.pos.y + Mathf.Sin(a) * d);
                for (int yi = 0; yi < 6 && !found; yi++)
                {
                    float yy = yi * 30f;
                    var qq = Quaternion.Euler(0, yy, 0);
                    bool ok = true;
                    float lo = float.MaxValue, hi = float.MinValue;
                    for (int s2 = -3; s2 <= 3 && ok; s2++)
                    {
                        var tp = cand + qq * new Vector3(0, 0, s2 * 8f);
                        if (Roads.RoadDistAt(tp.x, tp.z) < 7f || TerrainMesher.BehindPortal(tp.x, tp.z) || Tubes.At(new Vector3(tp.x, G(tp.x, tp.z) + 1f, tp.z)) != null) ok = false;
                        float gy = G(tp.x, tp.z); lo = Mathf.Min(lo, gy); hi = Mathf.Max(hi, gy);
                    }
                    if (ok && hi - lo < 1.2f) { t0 = cand; ty = yy; found = true; }
                }
            }
            if (found)
            {
                var tq = Quaternion.Euler(0, ty, 0);
                for (int k = -2; k <= 2; k++) { Vector3 tp = t0 + tq * new Vector3(0, 0, k * 10f); tp.y = G(tp.x, tp.z) + 0.05f; st.Item("rail_track", tp, ty, 1f, 0); }
                Vector3 loco = t0 + tq * new Vector3(0, 0, 6f); loco.y = G(loco.x, loco.z) + 0.15f;
                st.Item("locomotive", loco, ty, 1f, 1);
                Vector3 car = t0 + tq * new Vector3(0, 0, -4f); car.y = G(car.x, car.z) + 0.15f;
                st.Item("coal_car", car, ty, 1f, 1);
                Vector3 wt2 = t0 + tq * new Vector3(6f, 0, -12f); wt2.y = G(wt2.x, wt2.z);
                if (Roads.RoadDistAt(wt2.x, wt2.z) > 5f) st.Item("water_tower", wt2, ty, 1.2f, 1);
            }
            st.Item("wagon", OnGround(p.pos.x + 2f, p.pos.y - 12f), 110f, 1f, 1);
            st.Item("wheelbarrow", OnGround(p.pos.x + 5f, p.pos.y - 4f), 70f, 1f, 0);
            for (int k = 0; k < 3; k++) st.Item("barrel", OnGround(p.pos.x + 9f + k * 1f, p.pos.y + 6f + (k % 2) * 0.9f), k * 40f, 1f, 1);
            st.Item("wagon_wheel", OnGround(p.pos.x + 7f, p.pos.y + 9f), 80f, 1f, 0);
            return st;
        }

        // ------------------------------------------------------------------------- Sun Arch
        static Structure Arch(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            var rng = new Rng(1111);
            // canyon direction at the arch
            Road r = Roads.Main;
            Roads.Nearest(new Vector3(p.pos.x, 0, p.pos.y), out r, out int idx, 80f);
            Vector2 d = r.dir[idx];
            Vector3 right = new Vector3(d.y, 0, -d.x);
            Vector3 c = new Vector3(r.p[idx].x, 0, r.p[idx].z);
            float span = 50f;
            Vector3 L = c - right * span, R = c + right * span;
            L.y = G(L.x, L.z) - 3f; R.y = G(R.x, R.z) - 3f;
            float rise = 13f;
            int segs = 22;
            Vector3 fwd = new Vector3(d.x, 0, d.y);
            var rings = new List<Vector3[]>();
            for (int k = 0; k <= segs; k++)
            {
                float t = k / (float)segs;
                Vector3 center = Vector3.Lerp(L, R, t) + new Vector3(0, Mathf.Sin(t * Mathf.PI) * rise + 4f, 0);
                float thick = Mathf.Lerp(7f, 3.6f, Mathf.Sin(t * Mathf.PI)), width = Mathf.Lerp(10f, 6f, Mathf.Sin(t * Mathf.PI));
                var ring = new Vector3[8];
                for (int j = 0; j < 8; j++)
                {
                    float a = j / 8f * Mathf.PI * 2f;
                    float jit = 1f + (Noise.Hash(k, j, 5) - 0.5f) * 0.35f;
                    ring[j] = center + (fwd * Mathf.Cos(a) * width * 0.5f + Vector3.up * Mathf.Sin(a) * thick * 0.5f) * jit;
                }
                rings.Add(ring);
            }
            for (int k = 0; k < segs; k++)
            {
                Vector3 axis = (Vector3.Lerp(L, R, (k + 0.5f) / segs)) + new Vector3(0, Mathf.Sin((k + 0.5f) / segs * Mathf.PI) * rise + 4f, 0);
                for (int j = 0; j < 8; j++)
                {
                    int j2 = (j + 1) % 8;
                    Vector3 a = rings[k][j], b = rings[k + 1][j], cc = rings[k + 1][j2], dd = rings[k][j2];
                    float yAvg = (a.y + b.y + cc.y) / 3f;
                    int band = Mathf.FloorToInt(yAvg / 2.6f);
                    Color32 col = new[] { C(198, 102, 64), C(216, 130, 82), C(178, 84, 56), C(228, 156, 100) }[(int)(Noise.Hash(band, 3) * 4) % 4];
                    mb.TriOut(a, b, cc, axis, col); mb.TriOut(a, cc, dd, axis, col);
                    st.col.TriOut(a, b, cc, axis, col); st.col.TriOut(a, cc, dd, axis, col);
                }
            }
            return st;
        }

        // ------------------------------------------------------------------------- frozen lake
        static Structure FrozenLake(Place p)
        {
            var st = new Structure(p.name);
            var mb = st.mb;
            var rng = new Rng(1212);
            Lake L = null;
            foreach (var l in World.Lakes) if (l.frozen) L = l;
            if (L == null) return st;
            float y = L.level + 0.05f;
            int segs = 40;
            Vector3 center = new Vector3(L.center.x, y, L.center.y);
            for (int k = 0; k < segs; k++)
            {
                float a0 = k / (float)segs * Mathf.PI * 2f, a1 = (k + 1) / (float)segs * Mathf.PI * 2f;
                float r0 = L.radius + 6f, r1 = L.radius + 6f;
                Vector3 p0 = center + new Vector3(Mathf.Cos(a0) * r0, 0, Mathf.Sin(a0) * r0), p1 = center + new Vector3(Mathf.Cos(a1) * r1, 0, Mathf.Sin(a1) * r1);
                // ring of triangles with slight color variation reads as cracked ice
                for (int ring = 0; ring < 3; ring++)
                {
                    float f0 = ring / 3f, f1 = (ring + 1) / 3f;
                    Vector3 i0 = Vector3.Lerp(center, p0, f0), i1 = Vector3.Lerp(center, p1, f0), o0 = Vector3.Lerp(center, p0, f1), o1 = Vector3.Lerp(center, p1, f1);
                    Color32 ic = MathUtil.Jitter(MathUtil.Mix(C(196, 226, 244), C(230, 244, 252), Noise.Hash(k, ring, 6)), 0.04f, Noise.Hash(k, ring, 7));
                    if (ring == 0) mb.TriW(center, o1, o0, ic);
                    else { mb.QuadW(i0, i1, o1, o0, ic); }
                    if (ring == 0) st.col.TriW(center, o1, o0, ic); else st.col.QuadW(i0, i1, o1, o0, ic);
                }
            }
            st.iceDisk = new Vector3(center.x, y, center.z);
            // ice fishing hut + skating marker cones
            Vector3 hut = center + new Vector3(12f, 0, -8f);
            mb.SetXform(hut, 30f);
            mb.Box(new Vector3(0, 1.2f, 0), new Vector3(2.4f, 2.4f, 2.4f), C(196, 60, 50), C(196, 60, 50), C(196, 60, 50));
            mb.Gable(new Vector3(0, 2.4f, 0), 2.4f, 2.4f, 1f, 0.2f, C(240, 240, 240), C(196, 60, 50));
            mb.glow = 1f; mb.Panel(new Vector3(0, 1.5f, 1.22f), 0.6f, 0.6f, WarmWin, Quaternion.Euler(0, 180, 0)); mb.glow = 0f;
            st.boxes.Add(new ColliderBox(mb.X(new Vector3(0, 1.2f, 0)), new Vector3(2.4f, 2.4f, 2.4f), mb.Rot));
            mb.ResetXform();
            for (int k = 0; k < 12; k++)
            {
                float a = k / 12f * Mathf.PI * 2f;
                Vector3 cone = center + new Vector3(Mathf.Cos(a) * 24f, 0, Mathf.Sin(a) * 24f);
                mb.Cylinder(cone, 0.25f, 0.02f, 0.6f, 6, C(255, 120, 40));
            }
            return st;
        }

        // ------------------------------------------------------------------------- clouds
        public static List<MeshBuilder> Clouds(int count)
        {
            var list = new List<MeshBuilder>();
            var rng = new Rng(31337);
            for (int i = 0; i < count; i++)
            {
                var mb = new MeshBuilder();
                int puffs = rng.Range(4, 9);
                float len = 30f + rng.Value() * 60f;
                for (int k = 0; k < puffs; k++)
                {
                    float t = k / (float)(puffs - 1) - 0.5f;
                    float r = (10f + rng.Value() * 12f) * (1f - Mathf.Abs(t) * 0.8f);
                    Vector3 c = new Vector3(t * len, rng.Range(-2f, 4f), rng.Range(-8f, 8f));
                    mb.Blob(c, new Vector3(r * 1.3f, r * 0.75f, r), C(255, 255, 255), rng, 0.15f, C(236, 240, 248));
                }
                list.Add(mb);
            }
            return list;
        }
    }
}
