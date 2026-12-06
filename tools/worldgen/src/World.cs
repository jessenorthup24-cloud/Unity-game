using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public enum Surface : byte { Asphalt, Gravel, Dirt, Sand, Grass, Snow, Ice, Rock, Wood, Concrete, Water }

    public struct BiomeWeights
    {
        public float desert, meadow, farm, forest, alpine, snow;
    }

    public class Lake
    {
        public string name;
        public Vector2 center;
        public float radius;
        public float level;
        public bool frozen;
        public float Distance(float x, float z)
        {
            float d = Vector2.Distance(new Vector2(x, z), center);
            return d + Noise.Fbm(x / 60f + center.x * 0.01f, z / 60f, 2) * radius * 0.14f;
        }
    }

    /// <summary>
    /// The island: a 1.68 km heightfield with hand-placed regions (desert + red rock canyon in the south-west,
    /// woods + lake in the east, farmland south-east, pine hills west, snowy mountains north).
    /// Pure math, no Unity objects — the builders turn this into meshes.
    /// </summary>
    public static partial class World
    {
        public const int N = 240;
        public const int V = N + 1;
        public const float Cell = 7f;
        public const float Half = N * Cell * 0.5f;
        public const int ChunkCells = 20;
        public const int ChunkCount = N / ChunkCells;
        public const float SeaLevel = 0f;

        public static float[] Height;   // final heights per grid vertex
        public static float[] Natural;  // heights before roads/tunnels were applied
        public static bool[] Hole;      // per triangle (cell*2 + k)
        /// <summary>Triangles that cross a cave/tunnel but rise well above it: only the part above this height is kept.</summary>
        public static readonly Dictionary<int, float> HoleClip = new Dictionary<int, float>();
        public static float[] RoadDist; // per grid vertex: distance to nearest road edge (for prop exclusion)

        public static readonly List<Lake> Lakes = new List<Lake>();

        // ---------------- region layout ----------------
        static readonly Vector2 cDesert = new Vector2(-420f, -400f);
        static readonly Vector2 cMeadow = new Vector2(20f, -40f);
        static readonly Vector2 cFarm = new Vector2(340f, -440f);
        static readonly Vector2 cForest = new Vector2(450f, 110f);
        static readonly Vector2 cAlpine = new Vector2(-520f, 170f);
        static readonly Vector2 cSnow = new Vector2(-20f, 600f);

        struct Peak { public Vector2 c; public float h, r; public Peak(float x, float z, float h, float r) { c = new Vector2(x, z); this.h = h; this.r = r; } }
        static readonly Peak[] Peaks =
        {
            new Peak(-120f, 610f, 190f, 230f),   // Frostpeak (main summit)
            new Peak(230f, 615f, 150f, 170f),
            new Peak(-440f, 570f, 130f, 170f),
            new Peak(500f, 520f, 105f, 150f),
            new Peak(60f, 478f, 95f, 105f),      // the tunnel mountain
            new Peak(-620f, 380f, 80f, 140f),
            new Peak(615f, -125f, 20f, 80f),     // lookout hill
            new Peak(-215f, 430f, 26f, 70f),     // lodge knoll
        };

        struct Headland { public Vector2 c; public float h, r; public Headland(float x, float z, float h, float r) { c = new Vector2(x, z); this.h = h; this.r = r; } }
        static readonly Headland[] Headlands =
        {
            new Headland(590f, -545f, 22f, 75f),   // Gull Point
            new Headland(-720f, 120f, 18f, 60f),
        };

        public struct Mesa { public Vector2 c; public float r, h; public Mesa(float x, float z, float r, float h) { c = new Vector2(x, z); this.r = r; this.h = h; } }
        public static readonly Mesa[] Mesas =
        {
            new Mesa(-470f, -440f, 80f, 44f),   // Table Mesa (Crystal Cave)
            new Mesa(-300f, -520f, 44f, 30f),
            new Mesa(-590f, -290f, 50f, 38f),   // Lucky Strike mesa (mine)
            new Mesa(-150f, -500f, 26f, 32f),   // butte
            new Mesa(-420f, -620f, 34f, 24f),
            new Mesa(-300f, -350f, 22f, 36f),   // Needle Butte
        };

        public static readonly Vector2[] CanyonPath =
        {
            new Vector2(-720f, -120f), new Vector2(-620f, -135f), new Vector2(-530f, -112f), new Vector2(-450f, -160f),
            new Vector2(-365f, -140f), new Vector2(-285f, -172f), new Vector2(-205f, -150f), new Vector2(-120f, -165f),
        };

        public static readonly Vector2[] ValleyPath =
        {
            new Vector2(-698f, 0f), new Vector2(-688f, 92f), new Vector2(-645f, 150f), new Vector2(-575f, 178f), new Vector2(-480f, 190f),
            new Vector2(-380f, 212f), new Vector2(-280f, 226f), new Vector2(-180f, 226f), new Vector2(-80f, 212f), new Vector2(20f, 204f),
        };
        static Vector2[] canyonDense, valleyDense;

        static void EnsurePaths()
        {
            if (canyonDense == null) canyonDense = MathUtil.SplineXZ(CanyonPath, 5f).ToArray();
            if (valleyDense == null) valleyDense = MathUtil.SplineXZ(ValleyPath, 6f).ToArray();
        }

        /// <summary>A gentle valley through the western pine hills so the loop road has somewhere to go.</summary>
        static float ValleyCarve(float x, float z, float h)
        {
            if (z < -60f || z > 420f || x > 80f) return h;
            float d = DistToPolyline(new Vector2(x, z), valleyDense, out float along);
            if (d > 170f) return h;
            float floor = Mathf.Lerp(5f, 30f, MathUtil.Smoothstep(0.08f, 1f, along)) + Noise.Fbm(x / 90f, z / 90f, 2) * 1.5f;
            float target = floor + Mathf.Max(0f, d - 26f) * 0.42f;
            float mask = MathUtil.Smoothstep(170f, 120f, d);
            return Mathf.Lerp(h, Mathf.Min(h, target), mask);
        }

        public static float SnowLine(float z) { return 92f - 58f * MathUtil.Smoothstep(120f, 460f, z); }

        public static BiomeWeights Weights(float x, float z)
        {
            float wx = x + 70f * Noise.Fbm(x / 330f + 2.3f, z / 330f + 7.1f, 3);
            float wz = z + 70f * Noise.Fbm(x / 330f - 5.2f, z / 330f + 1.3f, 3);
            var p = new Vector2(wx, wz);
            BiomeWeights w;
            w.desert = G(p, cDesert, 330f) * MathUtil.Smoothstep(160f, -40f, wz);
            w.meadow = G(p, cMeadow, 240f);
            w.farm = G(p, cFarm, 220f);
            w.forest = G(p, cForest, 290f);
            w.alpine = G(p, cAlpine, 260f);
            w.snow = G(p, cSnow, 300f) * (1f + 3f * MathUtil.Smoothstep(300f, 520f, wz));
            float s = w.desert + w.meadow + w.farm + w.forest + w.alpine + w.snow + 1e-4f;
            w.desert /= s; w.meadow /= s; w.farm /= s; w.forest /= s; w.alpine /= s; w.snow /= s;
            return w;
        }

        static float G(Vector2 p, Vector2 c, float sigma)
        {
            float d = Vector2.Distance(p, c) / sigma;
            return Mathf.Exp(-d * d * 1.6f);
        }

        // ---------------- natural height ----------------
        public static float NaturalHeight(float x, float z)
        {
            return LakeCarve(x, z, NaturalNoLake(x, z));
        }

        static float NaturalNoLake(float x, float z)
        {
            EnsurePaths();
            var w = Weights(x, z);
            float h = 0f;
            if (w.meadow > 0.001f) h += w.meadow * (13f + Noise.Fbm(x / 260f + 3.1f, z / 260f + 1.7f, 3) * 9f + Noise.Fbm(x / 70f, z / 70f, 2) * 2.2f);
            if (w.farm > 0.001f) h += w.farm * (9f + Noise.Fbm(x / 320f + 7f, z / 320f, 3) * 4.5f + Noise.Fbm(x / 60f, z / 60f, 2) * 0.9f);
            if (w.forest > 0.001f) h += w.forest * (19f + Noise.Fbm(x / 190f + 5f, z / 190f + 2f, 4) * 15f + Noise.Fbm(x / 55f, z / 55f, 2) * 3f);
            if (w.alpine > 0.001f) h += w.alpine * (30f + Noise.Ridged(x / 280f + 2f, z / 280f + 9f, 4) * 62f + Noise.Fbm(x / 80f, z / 80f, 2) * 6f);
            if (w.snow > 0.001f) h += w.snow * (40f + Noise.Ridged(x / 300f, z / 300f, 5) * 70f + Noise.Fbm(x / 70f, z / 70f, 2) * 5f);
            if (w.desert > 0.001f) h += w.desert * DesertHeight(x, z);

            for (int i = 0; i < Peaks.Length; i++)
            {
                float d = Vector2.Distance(new Vector2(x, z), Peaks[i].c);
                if (d >= Peaks[i].r) continue;
                float k = Mathf.Pow(1f - d / Peaks[i].r, 1.7f);
                h += Peaks[i].h * k * (0.72f + 0.28f * Noise.Ridged(x / 120f + i, z / 120f - i, 4));
            }

            h = CanyonCarve(x, z, h, w.desert);
            h = ValleyCarve(x, z, h);
            h = IslandMask(x, z, h);
            return h;
        }

        static float DesertHeight(float x, float z)
        {
            float h = 7f + Noise.Fbm(x / 240f + 9f, z / 240f + 4f, 3) * 4f;
            // dunes along the southern shore
            float duneMask = MathUtil.Smoothstep(-470f, -610f, z) * MathUtil.Smoothstep(80f, -40f, x);
            if (duneMask > 0f)
            {
                float dn = Noise.Fbm(x / 90f, z / 90f, 2);
                float s = 0.5f + 0.5f * Mathf.Sin(x * 0.05f + z * 0.022f + dn * 4f);
                h += s * s * 6.5f * duneMask;
            }
            for (int i = 0; i < Mesas.Length; i++)
            {
                var m = Mesas[i];
                float d = Vector2.Distance(new Vector2(x, z), m.c);
                if (d > m.r * 1.5f) continue;
                d += Noise.Fbm(x / 35f + i * 3.3f, z / 35f, 3) * m.r * 0.16f;
                float top = MathUtil.Smoothstep(m.r * 1.03f, m.r * 0.94f, d);
                float talus = MathUtil.Smoothstep(m.r * 1.4f, m.r * 0.98f, d) * 0.2f;
                float k = Mathf.Max(top, talus);
                h += MathUtil.Terrace(k * m.h, m.h / 3f, 0.55f);
            }
            // scattered small buttes
            float b = MathUtil.Smoothstep(0.43f, 0.5f, Noise.Fbm(x / 105f + 31f, z / 105f - 12f, 3));
            if (b > 0f) h += MathUtil.Terrace(b * 20f, 6.7f, 0.5f) * MathUtil.Smoothstep(-80f, -200f, z);
            return h;
        }

        public static float DistToPolyline(Vector2 p, Vector2[] pts, out float along01)
        {
            float best = float.MaxValue, total = 0f, bestAlong = 0f;
            for (int i = 0; i < pts.Length - 1; i++) total += Vector2.Distance(pts[i], pts[i + 1]);
            float acc = 0f;
            for (int i = 0; i < pts.Length - 1; i++)
            {
                float seg = Vector2.Distance(pts[i], pts[i + 1]);
                float d = MathUtil.DistToSegment(p, pts[i], pts[i + 1], out float t);
                if (d < best) { best = d; bestAlong = (acc + t * seg) / total; }
                acc += seg;
            }
            along01 = bestAlong;
            return best;
        }

        static float CanyonCarve(float x, float z, float h, float desertW)
        {
            if (z < -330f || z > 40f || x > 40f) return h;
            var p = new Vector2(x, z);
            float d = DistToPolyline(p, canyonDense, out float along);
            if (d > 130f) return h;
            float plateauMask = MathUtil.Smoothstep(125f, 78f, d) * MathUtil.Smoothstep(0.0f, 0.14f, along) * MathUtil.Smoothstep(1.0f, 0.86f, along)
                         * MathUtil.Smoothstep(0.15f, 0.55f, desertW);
            float plateau = 44f + Noise.Fbm(x / 150f, z / 150f, 3) * 5f;
            float top = Mathf.Lerp(h, Mathf.Max(h, plateau), plateauMask);
            float wd = d + Noise.Fbm(x / 38f, z / 38f, 2) * 7f;
            float wall = MathUtil.Smoothstep(17f, 42f, wd);
            wall = MathUtil.Terrace(wall * 3f, 1f, 0.55f) / 3f;
            float floorH = Mathf.Lerp(11f, 7f, along) + Noise.Fbm(x / 60f, z / 60f, 2) * 1.2f;
            float carved = floorH + (top - floorH) * wall;
            float gorge = MathUtil.Smoothstep(0.0f, 0.05f, along);
            return Mathf.Lerp(top, Mathf.Min(top, carved), gorge);
        }

        /// <summary>Super-ellipse coast so the island fills the square world, wobbled with noise.</summary>
        public static float CoastRadius(float x, float z)
        {
            float r = Mathf.Sqrt(x * x + z * z) + 1e-3f;
            float cx = Mathf.Abs(x) / r, cz = Mathf.Abs(z) / r;
            float k = Mathf.Pow(Mathf.Pow(cx, 2.6f) + Mathf.Pow(cz, 2.6f), 1f / 2.6f);
            return 742f / k + Noise.Fbm(x / 300f + 50f, z / 300f - 20f, 3) * 48f;
        }

        static float IslandMask(float x, float z, float h)
        {
            float r = Mathf.Sqrt(x * x + z * z);
            float coast = CoastRadius(x, z);
            if (r > coast - 115f)
            {
                float sea = -20f + Noise.Fbm(x / 120f, z / 120f, 2) * 3f;
                float h1 = Mathf.Lerp(h, 1.4f, MathUtil.Smoothstep(coast - 115f, coast - 35f, r));
                h = Mathf.Lerp(h1, sea, MathUtil.Smoothstep(coast - 45f, coast + 45f, r));
            }
            for (int i = 0; i < Headlands.Length; i++)
            {
                var hd = Headlands[i];
                float d = Vector2.Distance(new Vector2(x, z), hd.c) + Noise.Fbm(x / 30f, z / 30f, 2) * hd.r * 0.2f;
                if (d > hd.r) continue;
                float k = MathUtil.Smoothstep(hd.r, hd.r * 0.55f, d);
                h = Mathf.Max(h, Mathf.Lerp(h, MathUtil.Terrace(hd.h * k, hd.h / 2.5f, 0.6f) + 0.5f, MathUtil.Smoothstep(hd.r, hd.r * 0.8f, d)));
            }
            return h;
        }

        static float LakeCarve(float x, float z, float h)
        {
            for (int i = 0; i < Lakes.Count; i++)
            {
                var L = Lakes[i];
                if (Mathf.Abs(x - L.center.x) > L.radius + 45f || Mathf.Abs(z - L.center.y) > L.radius + 45f) continue;
                float d = L.Distance(x, z);
                float inside = MathUtil.Smoothstep(L.radius + 2f, L.radius - 8f, d);
                float bowl = L.level - 0.8f - 7f * MathUtil.Smoothstep(L.radius * 0.95f, L.radius * 0.25f, d);
                h = Mathf.Lerp(h, Mathf.Min(h, bowl), inside);
                float rim = L.level + 0.35f + Mathf.Max(0f, d - L.radius) * 0.06f;
                float rimMask = MathUtil.Smoothstep(L.radius + 40f, L.radius + 8f, d) * (1f - inside);
                h = Mathf.Lerp(h, Mathf.Max(h, rim), rimMask);
            }
            return h;
        }

        // ---------------- grid helpers ----------------
        public static int Vi(int i, int j) { return j * V + i; }
        public static float GX(int i) { return -Half + i * Cell; }
        public static float GZ(int j) { return -Half + j * Cell; }
        public static bool DiagFlip(int i, int j) { return ((i * 7 + j * 13) & 3) == 0 ? false : ((i + j) & 1) == 1; }

        /// <summary>Ground height matching the triangulated terrain mesh exactly.</summary>
        public static float GroundHeight(float x, float z)
        {
            float fx = (x + Half) / Cell, fz = (z + Half) / Cell;
            int i = Mathf.Clamp(Mathf.FloorToInt(fx), 0, N - 1), j = Mathf.Clamp(Mathf.FloorToInt(fz), 0, N - 1);
            float u = Mathf.Clamp01(fx - i), v = Mathf.Clamp01(fz - j);
            float h00 = Height[Vi(i, j)], h10 = Height[Vi(i + 1, j)], h01 = Height[Vi(i, j + 1)], h11 = Height[Vi(i + 1, j + 1)];
            if (!DiagFlip(i, j))
            {
                // diagonal 00-11
                if (u >= v) return h00 + (h10 - h00) * u + (h11 - h10) * v;
                return h00 + (h01 - h00) * v + (h11 - h01) * u;
            }
            else
            {
                // diagonal 10-01
                if (u + v <= 1f) return h00 + (h10 - h00) * u + (h01 - h00) * v;
                return h11 + (h01 - h11) * (1f - u) + (h10 - h11) * (1f - v);
            }
        }

        /// <summary>Vertices of terrain triangle k (0/1) in cell (i,j), wound so the normal points up.</summary>
        public static void TriangleVerts(int i, int j, int k, Vector3[] o)
        {
            Vector3 a = GP(i, j), b = GP(i + 1, j), c = GP(i + 1, j + 1), d = GP(i, j + 1);
            if (!DiagFlip(i, j))
            {
                if (k == 0) { o[0] = a; o[1] = c; o[2] = b; }
                else { o[0] = a; o[1] = d; o[2] = c; }
            }
            else
            {
                if (k == 0) { o[0] = a; o[1] = d; o[2] = b; }
                else { o[0] = b; o[1] = d; o[2] = c; }
            }
        }

        public static Vector3 GP(int i, int j) { return new Vector3(GX(i), Height[Vi(i, j)], GZ(j)); }

        public static Vector3 GroundNormal(float x, float z)
        {
            float e = 1.5f;
            float hl = GroundHeight(x - e, z), hr = GroundHeight(x + e, z), hd = GroundHeight(x, z - e), hu = GroundHeight(x, z + e);
            return new Vector3(hl - hr, 2f * e, hd - hu).normalized;
        }

        public static bool InWorld(float x, float z, float margin = 0f) { return x > -Half + margin && x < Half - margin && z > -Half + margin && z < Half - margin; }

        public static Lake LakeAt(float x, float z, float pad = 0f)
        {
            for (int i = 0; i < Lakes.Count; i++)
                if (Lakes[i].Distance(x, z) < Lakes[i].radius + pad) return Lakes[i];
            return null;
        }

        public static float WaterLevelAt(float x, float z)
        {
            var L = LakeAt(x, z, 6f);
            return L != null ? L.level : SeaLevel;
        }

        // ---------------- generation ----------------
        public static void Generate(System.Action<float, string> progress = null)
        {
            Noise.Seed(20261204);
            Lakes.Clear();
            Lakes.Add(new Lake { name = "Mirror Lake", center = new Vector2(430f, 40f), radius = 88f });
            Lakes.Add(new Lake { name = "Frozen Lake", center = new Vector2(-445f, 462f), radius = 58f, frozen = true });
            foreach (var L in Lakes)
            {
                float sum = 0f, mn = float.MaxValue; int cnt = 0;
                for (int a = 0; a < 24; a++)
                {
                    float ang = a / 24f * Mathf.PI * 2f;
                    float hh = NaturalNoLake(L.center.x + Mathf.Cos(ang) * (L.radius + 25f), L.center.y + Mathf.Sin(ang) * (L.radius + 25f));
                    sum += hh; mn = Mathf.Min(mn, hh); cnt++;
                }
                L.level = Mathf.Max(3f, Mathf.Lerp(sum / cnt, mn, 0.6f) - 1.2f);
            }

            progress?.Invoke(0.02f, "Raising the land");
            Natural = new float[V * V];
            Height = new float[V * V];
            for (int j = 0; j < V; j++)
                for (int i = 0; i < V; i++)
                {
                    float h = NaturalHeight(GX(i), GZ(j));
                    Natural[Vi(i, j)] = h;
                    Height[Vi(i, j)] = h;
                }
            Hole = new bool[N * N * 2];
            HoleClip.Clear();
            RoadDist = new float[V * V];
            for (int k = 0; k < RoadDist.Length; k++) RoadDist[k] = 9999f;

            progress?.Invoke(0.12f, "Surveying roads");
            Places.Define();
            Tubes.Clear();
            Caves.Define();
            Roads.Define();
            Roads.BuildAll();
            progress?.Invoke(0.2f, "Cutting roads and tunnels");
            Roads.ApplyToTerrain();
            Places.ApplyPads();
            Tubes.ApplyToTerrain();
            Roads.KeepGroundUnder();
        }

        public static float NaturalGround(float x, float z)
        {
            float fx = (x + Half) / Cell, fz = (z + Half) / Cell;
            int i = Mathf.Clamp(Mathf.FloorToInt(fx), 0, N - 1), j = Mathf.Clamp(Mathf.FloorToInt(fz), 0, N - 1);
            float u = Mathf.Clamp01(fx - i), v = Mathf.Clamp01(fz - j);
            float a = Mathf.LerpUnclamped(Natural[Vi(i, j)], Natural[Vi(i + 1, j)], u);
            float b = Mathf.LerpUnclamped(Natural[Vi(i, j + 1)], Natural[Vi(i + 1, j + 1)], u);
            return Mathf.LerpUnclamped(a, b, v);
        }

        // ---------------- colors & surfaces ----------------
        static readonly Color32 kGrass = MathUtil.C(104, 158, 68);
        static readonly Color32 kGrass2 = MathUtil.C(128, 170, 74);
        static readonly Color32 kForest = MathUtil.C(78, 128, 58);
        static readonly Color32 kForest2 = MathUtil.C(98, 140, 62);
        static readonly Color32 kFarm = MathUtil.C(156, 186, 84);
        static readonly Color32 kAlpine = MathUtil.C(104, 140, 82);
        static readonly Color32 kSand = MathUtil.C(232, 192, 134);
        static readonly Color32 kSand2 = MathUtil.C(222, 172, 112);
        static readonly Color32 kBeach = MathUtil.C(238, 218, 166);
        static readonly Color32 kSnow = MathUtil.C(238, 244, 250);
        static readonly Color32 kSnowShade = MathUtil.C(214, 226, 240);
        static readonly Color32 kRock = MathUtil.C(128, 122, 116);
        static readonly Color32 kRockDark = MathUtil.C(98, 94, 92);
        static readonly Color32 kSeabed = MathUtil.C(176, 166, 122);
        static readonly Color32 kDirt = MathUtil.C(150, 112, 74);
        static readonly Color32[] Strata =
        {
            MathUtil.C(198, 102, 64), MathUtil.C(216, 130, 82), MathUtil.C(178, 84, 56), MathUtil.C(228, 156, 100), MathUtil.C(190, 112, 72), MathUtil.C(208, 96, 60)
        };
        static readonly Color32[] Crops =
        {
            MathUtil.C(226, 196, 92), MathUtil.C(122, 168, 64), MathUtil.C(150, 110, 70), MathUtil.C(196, 206, 90), MathUtil.C(214, 176, 80)
        };

        static Color AddW(Color acc, Color32 c, float w) { return acc + ((Color)c) * w; }

        public static Color32 TerrainColor(float x, float z, float h, float ny, float rnd)
        {
            var w = Weights(x, z);
            float n = Noise.Fbm(x / 45f, z / 45f, 2) * 0.5f + 0.5f;
            Color acc = new Color(0, 0, 0, 0);
            acc = AddW(acc, MathUtil.Mix(kGrass, kGrass2, n), w.meadow);
            acc = AddW(acc, MathUtil.Mix(kForest, kForest2, n), w.forest);
            acc = AddW(acc, FarmColor(x, z, n), w.farm);
            acc = AddW(acc, MathUtil.Mix(kAlpine, kGrass, n * 0.5f), w.alpine);
            acc = AddW(acc, MathUtil.Mix(kAlpine, kSnowShade, 0.35f), w.snow);
            acc = AddW(acc, MathUtil.Mix(kSand, kSand2, n), w.desert);
            Color32 col = acc;

            // dirt patches in grassland
            float dirt = MathUtil.Smoothstep(0.62f, 0.72f, Noise.Fbm(x / 33f + 40f, z / 33f, 2) * 0.5f + 0.5f) * (1f - w.desert) * (1f - w.snow);
            col = MathUtil.Mix(col, kDirt, dirt * 0.7f);

            // steep slopes become rock (red strata in the desert)
            float steep = MathUtil.Smoothstep(0.86f, 0.62f, ny);
            if (steep > 0f)
            {
                Color32 rock;
                if (w.desert > 0.35f)
                {
                    int band = Mathf.FloorToInt((h + Noise.Fbm(x / 80f, z / 80f, 2) * 2f) / 3.1f);
                    rock = Strata[(int)(Noise.Hash(band, 7) * Strata.Length) % Strata.Length];
                }
                else rock = MathUtil.Mix(kRock, kRockDark, n);
                col = MathUtil.Mix(col, rock, steep);
            }
            // mesa tops & canyon plateau keep a dusty orange cap
            if (w.desert > 0.4f && h > 20f && steep < 0.5f) col = MathUtil.Mix(col, MathUtil.C(214, 150, 98), 0.55f * MathUtil.Smoothstep(20f, 30f, h));

            // snow cover
            float snowLine = SnowLine(z) + Noise.Fbm(x / 70f, z / 70f, 2) * 10f;
            float snow = MathUtil.Smoothstep(snowLine - 6f, snowLine + 6f, h);
            snow = Mathf.Max(snow, w.snow * MathUtil.Smoothstep(300f, 380f, z));
            snow *= MathUtil.Smoothstep(0.55f, 0.75f, ny);
            if (snow > 0f) col = MathUtil.Mix(col, MathUtil.Mix(kSnow, kSnowShade, rnd * 0.8f), snow);

            // beaches and sea floor
            if (h < 2.6f && w.desert < 0.8f)
            {
                float beach = MathUtil.Smoothstep(2.6f, 1.2f, h) * MathUtil.Smoothstep(0.5f, 0.8f, ny);
                bool nearSea = x * x + z * z > 400f * 400f;
                if (nearSea) col = MathUtil.Mix(col, kBeach, beach);
            }
            if (h < -0.3f) col = MathUtil.Mix(col, kSeabed, MathUtil.Smoothstep(-0.3f, -3f, h));

            return MathUtil.Jitter(col, 0.055f, rnd);
        }

        static Color32 FarmColor(float x, float z, float n)
        {
            // fields: a rotated grid of patches with crop stripes
            float ca = 0.94f, sa = 0.34f;
            float u = x * ca - z * sa, v = x * sa + z * ca;
            int fu = Mathf.FloorToInt(u / 62f), fv = Mathf.FloorToInt(v / 48f);
            float hsh = Noise.Hash(fu, fv, 3);
            if (hsh < 0.25f) return MathUtil.Mix(kFarm, kGrass2, n);
            var crop = Crops[(int)(hsh * 97f) % Crops.Length];
            float stripe = Mathf.Repeat(v, 4f) < 2f ? 1f : 0.9f;
            return new Color32((byte)(crop.r * stripe), (byte)(crop.g * stripe), (byte)(crop.b * stripe), 255);
        }

        public static Surface SurfaceAt(float x, float z, float h, float ny)
        {
            var L = LakeAt(x, z);
            if (L != null && L.frozen && h <= L.level + 0.3f) return Surface.Ice;
            if (h < SeaLevel + 0.2f) return Surface.Sand;
            var w = Weights(x, z);
            float snowLine = SnowLine(z);
            if (h > snowLine || w.snow * MathUtil.Smoothstep(300f, 380f, z) > 0.5f) return ny < 0.7f ? Surface.Rock : Surface.Snow;
            if (ny < 0.7f) return Surface.Rock;
            if (w.desert > 0.5f) return Surface.Sand;
            if (h < 2.6f && x * x + z * z > 400f * 400f) return Surface.Sand;
            if (w.farm > 0.5f) return Surface.Dirt;
            return Surface.Grass;
        }
    }
}
