using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public enum RoadKind { Highway, Gravel, Dirt, Rail }
    public enum Span : byte { Ground, Bridge, Tunnel }

    public class Road
    {
        public string name;
        public RoadKind kind;
        public float halfWidth;
        public bool allowTunnels, allowBridges, loop, snowy, noSnapEnd;
        public readonly List<Vector3> ctrl = new List<Vector3>();   // y = pinned height, NaN = auto
        public readonly List<Vector3> p = new List<Vector3>();      // samples every ~2 m (y = surface)
        public readonly List<Vector2> dir = new List<Vector2>();
        public readonly List<Span> span = new List<Span>();
        public readonly List<float> nat = new List<float>();
        public Tube startTube, endTube;
        public bool startTubeAtStart = true, endTubeAtStart = true;
        public Road startJoin, endJoin;
        public readonly List<Vector2> portalPos = new List<Vector2>();
        public readonly List<Vector2> portalDir = new List<Vector2>();   // pointing into the mountain
        public readonly List<Tube> tunnels = new List<Tube>();

        public float Grade { get { return GradeOverride > 0f ? GradeOverride : kind == RoadKind.Rail ? 0.045f : kind == RoadKind.Highway ? 0.095f : kind == RoadKind.Gravel ? 0.13f : 0.17f; } }
        public int SmoothRadius { get { return kind == RoadKind.Rail ? 30 : kind == RoadKind.Highway ? 20 : kind == RoadKind.Gravel ? 9 : 5; } }
        public Surface Surface { get { return kind == RoadKind.Highway ? Surface.Asphalt : kind == RoadKind.Dirt ? Surface.Dirt : Surface.Gravel; } }
        public float Core { get { return halfWidth + World.Cell * 1.3f; } }
        /// <summary>Half width of what is drawn and driven on: the lanes plus a highway's shoulders.</summary>
        public float RenderHalf { get { return halfWidth + (kind == RoadKind.Highway ? 0.9f : 0f); } }
        public float Blend { get { return kind == RoadKind.Highway ? 24f : kind == RoadKind.Gravel || kind == RoadKind.Rail ? 16f : 10f; } }

        public Road Pin(int ctrlIndex, float y) { var c = ctrl[ctrlIndex]; c.y = y; ctrl[ctrlIndex] = c; return this; }
        public readonly List<Vector2Int2> straight = new List<Vector2Int2>();
        /// <summary>Force a straight grade between two pinned control points (used to drive tunnels through mountains).</summary>
        public Road Straight(int ca, float ya, int cb, float yb) { Pin(ca, ya); Pin(cb, yb); straight.Add(new Vector2Int2(ca, cb)); return this; }
        public float GradeOverride = -1f;
    }

    public struct Vector2Int2 { public int a, b; public Vector2Int2(int a, int b) { this.a = a; this.b = b; } }

    public static class Roads
    {
        public const float Spacing = 2f;
        public static readonly List<Road> All = new List<Road>();

        static Road Add(string name, RoadKind kind, params float[] xz)
        {
            var r = new Road { name = name, kind = kind };
            r.halfWidth = kind == RoadKind.Highway ? 4.3f : kind == RoadKind.Gravel ? 3.4f : 2.7f;
            r.allowTunnels = kind == RoadKind.Highway;
            r.allowBridges = kind != RoadKind.Dirt;
            for (int i = 0; i + 1 < xz.Length; i += 2) r.ctrl.Add(new Vector3(xz[i], float.NaN, xz[i + 1]));
            All.Add(r);
            return r;
        }

        public static Road Main, Mountain, Rail;

        public static void Define()
        {
            All.Clear();
            // Outer loop: Juniper Junction -> Red Rock Canyon -> west beach -> pine foothills -> lake woods -> east coast -> farm -> south desert -> diner -> home.
            Main = Add("Island Loop", RoadKind.Highway,
                10, -40, 6, -2, -32, 10, -78, -18, -110, -70, -128, -126, -162, -160, -205, -150, -285, -172, -365, -140, -450, -160, -530, -112, -620, -135,
                -692, -118, -708, -40, -698, 20, -688, 92, -645, 150, -575, 178, -480, 190, -380, 212, -280, 226, -180, 226, -80, 212,
                20, 204, 130, 210, 240, 205, 330, 196, 420, 192, 520, 172, 598, 118, 628, 22, 560, -30, 528, -140,
                518, -250, 470, -350, 400, -430, 300, -498, 180, -530, 60, -540, -60, -522, -150, -470, -200, -400,
                -262, -312, -190, -268, -110, -226, -50, -150, -16, -86);
            Main.loop = true;

            Add("Valley Road", RoadKind.Highway, 6, -2, 30, 60, 26, 140, 20, 204);

            // Northern mountain loop: snowy plateau, Powder Lodge, Frostpeak Tunnel, down through the pines.
            Mountain = Add("Frostpeak Road", RoadKind.Highway,
                -280, 226, -350, 240, -410, 256, -432, 270, -434, 288, -414, 298, -360, 302, -300, 304, -274, 314, -274, 334,
                -298, 344, -360, 352, -404, 368, -410, 390, -372, 406, -330, 415, -300, 418, -230, 395, -160, 410,
                -100, 440, 0, 462, 100, 462, 175, 452, 250, 432, 310, 405, 362, 352, 410, 280, 420, 192);
            Mountain.snowy = true;
            Mountain.GradeOverride = 0.125f;
            Mountain.Straight(19, 89f, 22, 78f);

            Add("Observatory Road", RoadKind.Gravel, -300, 418, -252, 445, -302, 470, -246, 495, -298, 520, -278, 530).noSnapEnd = true;
            var crystalW = Add("Table Mesa Trail", RoadKind.Dirt, -200, -400, -270, -432, -360, -452, -400, -530, -480, -548, -548, -512, -540, -480);
            crystalW.endTube = Caves.Crystal; crystalW.endTubeAtStart = true;
            var crystalE = Add("Mesa Trail", RoadKind.Dirt, -405, -392, -352, -362, -318, -312, -262, -312);
            crystalE.startTube = Caves.Crystal; crystalE.startTubeAtStart = false;
            var mine = Add("Mine Road", RoadKind.Dirt, -352, -362, -420, -330, -490, -300, -540, -292);
            mine.endTube = Caves.Mine; mine.endTubeAtStart = true;
            Add("Dune Trail", RoadKind.Dirt, -60, -522, -110, -575, -150, -606, -100, -640, -10, -652, 70, -640).noSnapEnd = true;
            Add("Lighthouse Lane", RoadKind.Gravel, 470, -350, 512, -430, 552, -500, 586, -540).noSnapEnd = true;
            Add("Farm Drive", RoadKind.Gravel, 340, -480, 316, -440, 300, -410).noSnapEnd = true;
            Add("Cabin Trail", RoadKind.Dirt, 420, 192, 404, 168, 396, 150).noSnapEnd = true;
            Add("Camp Trail", RoadKind.Dirt, 598, 118, 590, 170, 576, 200).noSnapEnd = true;
            Add("Lookout Trail", RoadKind.Dirt, 560, -30, 610, -40, 662, -90, 652, -160, 612, -150, 606, -128).noSnapEnd = true;
            // Branches leave their parent roughly square on: one that doubled back alongside the road it
            // came from used to lie across that road's lanes at another height (a ridge through the street).
            Add("Ice Road", RoadKind.Dirt, -391, 400, -394, 416, -390, 430).noSnapEnd = true;
            var ice = Add("Glacier Trail", RoadKind.Dirt, 316, 400, 324, 418, 312, 440, 298, 466);
            ice.endTube = Caves.Ice; ice.endTubeAtStart = true;
            Add("Tower Trail", RoadKind.Dirt, -180, 226, -188, 252, -196, 270).noSnapEnd = true;
            Add("Turbine Track", RoadKind.Dirt, -575, 178, -562, 152, -548, 132).noSnapEnd = true;

            // The railway: a loop through the island's east half, Juniper Junction station -> the lake
            // woods -> the east hills -> past Sunny Acres -> the southern scrub -> back to town. It stays
            // clear of every road, so the trains never have to cross traffic.
            Rail = Add("Railway", RoadKind.Rail,
                80, -20, 130, 60, 220, 110, 300, 90, 335, 20, 360, -60, 440, -110, 470, -190, 440, -270, 380, -315,
                290, -318, 190, -330, 100, -380, 20, -410, -20, -340, -30, -260, 10, -190, 50, -110);
            Rail.loop = true;
            Rail.halfWidth = 2.7f;
            Rail.allowTunnels = false;
            Rail.allowBridges = true;
        }

        // -------------------------------------------------------------------------------------------
        public static void BuildAll()
        {
            for (int ri = 0; ri < All.Count; ri++)
            {
                var r = All[ri];
                // snap ends onto tubes or existing roads
                var pins = new List<KeyValuePair<int, float>>();
                if (r.startTube != null)
                {
                    var tp = r.startTubeAtStart ? r.startTube.path[0] : r.startTube.path[r.startTube.path.Count - 1];
                    r.ctrl[0] = tp;
                }
                else if (!r.loop) SnapEnd(r, 0, ri, true);
                if (r.endTube != null)
                {
                    var tp = r.endTubeAtStart ? r.endTube.path[0] : r.endTube.path[r.endTube.path.Count - 1];
                    r.ctrl[r.ctrl.Count - 1] = tp;
                }
                else if (!r.loop && !r.noSnapEnd) SnapEnd(r, r.ctrl.Count - 1, ri, false);

                var xz = new List<Vector2>();
                foreach (var c in r.ctrl) xz.Add(new Vector2(c.x, c.z));
                List<Vector2> pts;
                if (r.loop)
                {
                    var ext = new List<Vector2>(xz); ext.Add(xz[0]);
                    pts = SplineClosed(xz, Spacing);
                }
                else pts = MathUtil.SplineXZ(xz, Spacing);

                r.p.Clear(); r.nat.Clear(); r.dir.Clear(); r.span.Clear();
                for (int i = 0; i < pts.Count; i++)
                {
                    float h = World.NaturalHeight(pts[i].x, pts[i].y);
                    r.nat.Add(h);
                    r.p.Add(new Vector3(pts[i].x, h, pts[i].y));
                    r.span.Add(Span.Ground);
                }
                for (int i = 0; i < pts.Count; i++)
                {
                    int a = r.loop ? (i - 1 + pts.Count) % pts.Count : Mathf.Max(0, i - 1);
                    int b = r.loop ? (i + 1) % pts.Count : Mathf.Min(pts.Count - 1, i + 1);
                    r.dir.Add((pts[b] - pts[a]).normalized);
                }
                Profile(r);
                Classify(r);
            }
        }

        static void SnapEnd(Road r, int ci, int ri, bool isStart)
        {
            Vector2 c = new Vector2(r.ctrl[ci].x, r.ctrl[ci].z);
            float best = 30f; Road br = null; int bi = -1;
            for (int k = 0; k < ri; k++)
            {
                var o = All[k];
                for (int i = 0; i < o.p.Count; i++)
                {
                    if (o.span[i] != Span.Ground) continue;
                    float d = Vector2.Distance(c, new Vector2(o.p[i].x, o.p[i].z));
                    if (d < best) { best = d; br = o; bi = i; }
                }
            }
            if (br == null) return;
            r.ctrl[ci] = br.p[bi];   // y is pinned to the other road's surface
            if (isStart) r.startJoin = br; else r.endJoin = br;
        }

        static List<Vector2> SplineClosed(List<Vector2> c, float spacing)
        {
            int n = c.Count;
            var ext = new List<Vector2>();
            ext.Add(c[n - 1]);
            for (int i = 0; i < n; i++) ext.Add(c[i]);
            ext.Add(c[0]); ext.Add(c[1]);
            // spline through ext[1..n+1] (closing back to c0) with ext[0] and ext[n+2] as tangent helpers
            var dense = new List<Vector2>();
            for (int i = 1; i <= n; i++)
            {
                Vector2 p0 = ext[i - 1], p1 = ext[i], p2 = ext[i + 1], p3 = ext[Mathf.Min(ext.Count - 1, i + 2)];
                int steps = Mathf.Max(4, Mathf.CeilToInt(Vector2.Distance(p1, p2) / (spacing * 0.25f)));
                for (int s = 0; s < steps; s++) dense.Add(MathUtil.CatmullRom(p0, p1, p2, p3, s / (float)steps));
            }
            var outPts = new List<Vector2> { dense[0] };
            float acc = 0f;
            for (int i = 1; i <= dense.Count; i++)
            {
                Vector2 a = dense[i - 1], b = dense[i % dense.Count];
                float seg = Vector2.Distance(a, b);
                while (acc + seg >= spacing)
                {
                    float need = spacing - acc;
                    a = a + (b - a) * (need / seg);
                    seg = Vector2.Distance(a, b);
                    outPts.Add(a);
                    acc = 0f;
                }
                acc += seg;
            }
            if (Vector2.Distance(outPts[outPts.Count - 1], outPts[0]) < spacing * 0.5f) outPts.RemoveAt(outPts.Count - 1);
            return outPts;
        }

        static void Profile(Road r)
        {
            int n = r.p.Count;
            var y = new float[n];
            for (int i = 0; i < n; i++)
            {
                float h = r.nat[i];
                float wl = World.WaterLevelAt(r.p[i].x, r.p[i].z);
                if (h < wl + 2.2f) h = wl + 2.7f;
                y[i] = h;
            }
            // smoothing (box blur x3 ~ gaussian)
            int R = r.SmoothRadius;
            var tmp = new float[n];
            for (int pass = 0; pass < 3; pass++)
            {
                for (int i = 0; i < n; i++)
                {
                    float s = 0f; int cnt = 0;
                    for (int k = -R; k <= R; k++)
                    {
                        int idx = i + k;
                        if (r.loop) idx = (idx % n + n) % n;
                        else if (idx < 0 || idx >= n) continue;
                        s += y[idx]; cnt++;
                    }
                    tmp[i] = s / cnt;
                }
                System.Array.Copy(tmp, y, n);
            }
            // pins: control point pins and junction / tube ends
            var fixedIdx = new bool[n];
            var pinList = new List<KeyValuePair<int, float>>();
            for (int c = 0; c < r.ctrl.Count; c++)
            {
                if (float.IsNaN(r.ctrl[c].y)) continue;
                int idx = NearestSample(r, new Vector2(r.ctrl[c].x, r.ctrl[c].z));
                pinList.Add(new KeyValuePair<int, float>(idx, r.ctrl[c].y));
            }
            // junctions: while any part of the branch lies on its parent, its centre sits exactly on the
            // parent's surface there (interpolated, not the nearest 2 m sample), so the two ribbons agree
            foreach (var end in new[] { 0, n - 1 })
            {
                Road parent = end == 0 ? r.startJoin : r.endJoin;
                if (parent == null) continue;
                int step = end == 0 ? 1 : -1;
                float reach = parent.RenderHalf + r.RenderHalf + 1.5f;
                for (int k = 0, i = end; k < 40 && i >= 0 && i < n; k++, i += step)
                {
                    float py = SurfaceY(parent, new Vector2(r.p[i].x, r.p[i].z), out float d);
                    if (d > reach && k > 1) break;
                    pinList.Add(new KeyValuePair<int, float>(i, py));
                }
            }
            // blend each sample toward its nearest pin (one pin per sample, so later pins never pull
            // earlier pinned samples off their value), then set the pinned samples exactly
            int blendR = R * 2 + 8;
            var bestK = new int[n];
            var bestV = new float[n];
            for (int i = 0; i < n; i++) bestK[i] = int.MaxValue;
            foreach (var pin in pinList)
            {
                for (int k = -blendR; k <= blendR; k++)
                {
                    int idx = pin.Key + k;
                    if (r.loop) idx = (idx % n + n) % n;
                    else if (idx < 0 || idx >= n) continue;
                    if (Mathf.Abs(k) < bestK[idx]) { bestK[idx] = Mathf.Abs(k); bestV[idx] = pin.Value; }
                }
            }
            for (int i = 0; i < n; i++)
                if (bestK[i] != int.MaxValue) y[i] = Mathf.Lerp(y[i], bestV[i], MathUtil.Smoothstep(blendR, 0f, bestK[i]));
            foreach (var pin in pinList)
            {
                fixedIdx[pin.Key] = true;
                y[pin.Key] = pin.Value;
            }
            foreach (var st in r.straight)
            {
                int ia = NearestSample(r, new Vector2(r.ctrl[st.a].x, r.ctrl[st.a].z));
                int ib = NearestSample(r, new Vector2(r.ctrl[st.b].x, r.ctrl[st.b].z));
                if (ib < ia) { int t = ia; ia = ib; ib = t; }
                float ya = y[ia], yb = y[ib];
                for (int k = ia; k <= ib; k++) { y[k] = Mathf.Lerp(ya, yb, (k - ia) / (float)Mathf.Max(1, ib - ia)); fixedIdx[k] = true; }
            }
            // grade limit. Between two fixed anchors the road may need to be steeper than its usual grade
            // (a pinned tunnel end high above a junction): use the grade those anchors require there,
            // otherwise the passes below would leave a cliff next to a fixed sample.
            float g0 = r.Grade * Spacing;
            var gLocal = new float[n];
            for (int i = 0; i < n; i++) gLocal[i] = g0;
            int prevA = -1;
            for (int i = 0; i < n; i++)
            {
                if (!fixedIdx[i]) continue;
                if (prevA >= 0 && i - prevA > 1)
                {
                    float need = Mathf.Abs(y[i] - y[prevA]) / (i - prevA) * 1.04f;
                    if (need > g0) for (int k = prevA + 1; k <= i; k++) gLocal[k] = need;
                }
                prevA = i;
            }
            for (int pass = 0; pass < 4; pass++)
            {
                for (int i = 1; i < n; i++) if (!fixedIdx[i]) y[i] = Mathf.Clamp(y[i], y[i - 1] - gLocal[i], y[i - 1] + gLocal[i]);
                for (int i = n - 2; i >= 0; i--) if (!fixedIdx[i]) y[i] = Mathf.Clamp(y[i], y[i + 1] - gLocal[i + 1], y[i + 1] + gLocal[i + 1]);
            }
            if (System.Environment.GetEnvironmentVariable("BR_DEBUG") == r.name)
            {
                foreach (var pin in pinList) System.Console.WriteLine($"pin {pin.Key} -> {pin.Value:0.00}");
                for (int i = 0; i < 6; i++) System.Console.WriteLine($"y[{i}] = {y[i]:0.00} fixed {fixedIdx[i]}");
            }
            for (int i = 0; i < n; i++) { var p = r.p[i]; p.y = y[i]; r.p[i] = p; }
        }

        /// <summary>Height of road o's surface at q (roads are flat across, so this is the centreline
        /// height at q's projection, interpolated between samples) and q's distance from the centreline.</summary>
        public static float SurfaceY(Road o, Vector2 q, out float dist)
        {
            int n = o.p.Count;
            int segs = o.loop ? n : n - 1;
            float best = float.MaxValue, y = o.p.Count > 0 ? o.p[0].y : 0f;
            for (int i = 0; i < segs; i++)
            {
                Vector3 a = o.p[i], b = o.p[(i + 1) % n];
                float d = MathUtil.DistToSegment(q, new Vector2(a.x, a.z), new Vector2(b.x, b.z), out float t);
                if (d < best) { best = d; y = Mathf.LerpUnclamped(a.y, b.y, t); }
            }
            dist = best;
            return y;
        }

        static int NearestSample(Road r, Vector2 c)
        {
            int bi = 0; float bd = float.MaxValue;
            for (int i = 0; i < r.p.Count; i++)
            {
                float d = Vector2.Distance(c, new Vector2(r.p[i].x, r.p[i].z));
                if (d < bd) { bd = d; bi = i; }
            }
            return bi;
        }

        static void Classify(Road r)
        {
            int n = r.p.Count;
            for (int i = 0; i < n; i++)
            {
                float d = r.p[i].y - r.nat[i];
                Span s = Span.Ground;
                if (r.allowTunnels && d < -10.5f) s = Span.Tunnel;
                else if (r.allowBridges && d > 4.8f) s = Span.Bridge;
                r.span[i] = s;
            }
            // remove short runs / keep runs away from the ends
            int edge = r.loop ? 0 : 8;
            for (int i = 0; i < n;)
            {
                Span s = r.span[i];
                int j = i;
                while (j < n && r.span[j] == s) j++;
                int len = j - i;
                bool kill = false;
                if (s == Span.Tunnel && (len < 14 || i < edge || j > n - edge)) kill = true;
                if (s == Span.Bridge && (len < 3 || i < edge || j > n - edge)) kill = true;
                if (s == Span.Bridge && !kill)
                {
                    float maxGap = 0f;
                    for (int k = i; k < j; k++) maxGap = Mathf.Max(maxGap, r.p[k].y - r.nat[k]);
                    if (maxGap < 7.5f && !OverWater(r, i, j)) kill = true;
                }
                if (kill) for (int k = i; k < j; k++) r.span[k] = Span.Ground;
                i = j;
            }
            // extend bridges by one sample each side so abutments sit on the embankment
            var copy = new List<Span>(r.span);
            for (int i = 1; i < n - 1; i++)
                if (copy[i] == Span.Ground && (copy[i - 1] == Span.Bridge || copy[i + 1] == Span.Bridge)) r.span[i] = Span.Bridge;

            // tunnels -> tubes
            r.portalPos.Clear(); r.portalDir.Clear(); r.tunnels.Clear();
            for (int i = 0; i < n;)
            {
                if (r.span[i] != Span.Tunnel) { i++; continue; }
                int j = i;
                while (j < n && r.span[j] == Span.Tunnel) j++;
                var t = new Tube { name = r.tunnels.Count == 0 ? "Frostpeak Tunnel" : "Tunnel", style = TubeStyle.Road };
                int a = Mathf.Max(0, i - 1), b = Mathf.Min(n - 1, j);
                for (int k = a; k <= b; k++)
                {
                    t.path.Add(r.p[k]);
                    t.halfW.Add(r.halfWidth + 1.5f);
                    t.ceil.Add(7.6f);
                    r.span[k] = Span.Tunnel;
                }
                t.shell = 2.6f;
                t.Finish();
                Tubes.All.Add(t);
                r.tunnels.Add(t);
                r.portalPos.Add(new Vector2(r.p[a].x, r.p[a].z)); r.portalDir.Add(r.dir[a]);
                r.portalPos.Add(new Vector2(r.p[b].x, r.p[b].z)); r.portalDir.Add(-r.dir[b]);
                i = j + 1;
            }
            if (r.tunnels.Count > 0)
            {
                Tube longest = r.tunnels[0];
                foreach (var tt in r.tunnels) if (tt.length > longest.length) longest = tt;
                foreach (var tt in r.tunnels) tt.name = tt == longest ? "Frostpeak Tunnel" : "Notch Tunnel";
            }
            if (r.startTube != null)
            {
                r.portalPos.Add(new Vector2(r.p[0].x, r.p[0].z));
                r.portalDir.Add(-r.dir[0]);
            }
            if (r.endTube != null)
            {
                r.portalPos.Add(new Vector2(r.p[n - 1].x, r.p[n - 1].z));
                r.portalDir.Add(r.dir[n - 1]);
            }
        }

        static bool OverWater(Road r, int i, int j)
        {
            for (int k = i; k < j; k++) if (r.nat[k] < World.WaterLevelAt(r.p[k].x, r.p[k].z) + 0.5f) return true;
            return false;
        }

        // -------------------------------------------------------------------------------------------
        public static void ApplyToTerrain()
        {
            int VV = World.V * World.V;
            var bestD = new float[VV];
            var bestY = new float[VV];
            var bestCore = new float[VV];
            var bestBlend = new float[VV];
            for (int k = 0; k < VV; k++) bestD[k] = float.MaxValue;

            foreach (var r in All)
            {
                float core = r.Core, blend = r.Blend, reach = core + blend;
                int n = r.p.Count;
                int segs = r.loop ? n : n - 1;
                for (int i = 0; i < segs; i++)
                {
                    int i2 = (i + 1) % n;
                    if (r.span[i] != Span.Ground || r.span[i2] != Span.Ground) continue;
                    Vector3 a = r.p[i], b = r.p[i2];
                    Vector2 a2 = new Vector2(a.x, a.z), b2 = new Vector2(b.x, b.z);
                    // portals close to this segment: keep the mountain behind them intact
                    int pc = 0; int[] near = null;
                    for (int q = 0; q < r.portalPos.Count; q++)
                        if (Vector2.Distance(r.portalPos[q], a2) < reach + 30f) { if (near == null) near = new int[r.portalPos.Count]; near[pc++] = q; }

                    int i0 = Mathf.Clamp(Mathf.FloorToInt((Mathf.Min(a.x, b.x) - reach + World.Half) / World.Cell), 0, World.N);
                    int i1 = Mathf.Clamp(Mathf.CeilToInt((Mathf.Max(a.x, b.x) + reach + World.Half) / World.Cell), 0, World.N);
                    int j0 = Mathf.Clamp(Mathf.FloorToInt((Mathf.Min(a.z, b.z) - reach + World.Half) / World.Cell), 0, World.N);
                    int j1 = Mathf.Clamp(Mathf.CeilToInt((Mathf.Max(a.z, b.z) + reach + World.Half) / World.Cell), 0, World.N);
                    for (int j = j0; j <= j1; j++)
                        for (int ii = i0; ii <= i1; ii++)
                        {
                            Vector2 v = new Vector2(World.GX(ii), World.GZ(j));
                            float d = MathUtil.DistToSegment(v, a2, b2, out float t);
                            if (d > reach) continue;
                            bool blocked = false;
                            for (int q = 0; q < pc; q++)
                            {
                                int pi = near[q];
                                if (Vector2.Dot(v - r.portalPos[pi], r.portalDir[pi]) > -0.5f && Vector2.Distance(v, r.portalPos[pi]) < reach + 20f) { blocked = true; break; }
                            }
                            if (blocked) continue;
                            int vi = World.Vi(ii, j);
                            World.RoadDist[vi] = Mathf.Min(World.RoadDist[vi], d - r.halfWidth);
                            if (d < bestD[vi])
                            {
                                bestD[vi] = d;
                                bestY[vi] = Mathf.LerpUnclamped(a.y, b.y, t);
                                bestCore[vi] = core;
                                bestBlend[vi] = blend;
                            }
                        }
                }
            }
            for (int vi = 0; vi < VV; vi++)
            {
                if (bestD[vi] == float.MaxValue) continue;
                float target = bestY[vi] - 0.22f;
                float d = bestD[vi];
                if (d <= bestCore[vi]) World.Height[vi] = target;
                else World.Height[vi] = Mathf.Lerp(target, World.Height[vi], MathUtil.Smoothstep(bestCore[vi], bestCore[vi] + bestBlend[vi], d));
            }
            // bridges: keep the ground under the deck clear
            foreach (var r in All)
            {
                for (int i = 0; i < r.p.Count; i++)
                {
                    if (r.span[i] != Span.Bridge) continue;
                    Vector3 a = r.p[i];
                    float reach = r.halfWidth + 5f;
                    int i0 = Mathf.Clamp(Mathf.FloorToInt((a.x - reach + World.Half) / World.Cell), 0, World.N);
                    int i1 = Mathf.Clamp(Mathf.CeilToInt((a.x + reach + World.Half) / World.Cell), 0, World.N);
                    int j0 = Mathf.Clamp(Mathf.FloorToInt((a.z - reach + World.Half) / World.Cell), 0, World.N);
                    int j1 = Mathf.Clamp(Mathf.CeilToInt((a.z + reach + World.Half) / World.Cell), 0, World.N);
                    for (int j = j0; j <= j1; j++)
                        for (int ii = i0; ii <= i1; ii++)
                        {
                            Vector2 v = new Vector2(World.GX(ii), World.GZ(j));
                            float d = Vector2.Distance(v, new Vector2(a.x, a.z));
                            if (d > reach) continue;
                            int vi = World.Vi(ii, j);
                            World.RoadDist[vi] = Mathf.Min(World.RoadDist[vi], d - r.halfWidth);
                            World.Height[vi] = Mathf.Min(World.Height[vi], a.y - 3.2f);
                        }
                }
            }
        }

        // -------------------------------------------------------------------------------------------
        /// <summary>
        /// The ground is a 7 m grid, so a triangle reaching from a vertex on the flattened road bed out
        /// to a higher one beside it (a cutting, a bank, a junction corner) can slope up through the
        /// road's edge: grass poking into the street. After every other change to the ground, check the
        /// meshed surface under each road and lower the vertices of any triangle that comes up through it.
        /// </summary>
        public static void KeepGroundUnder()
        {
            const float clear = 0.06f;
            var tri = new Vector3[3];
            for (int pass = 0; pass < 6; pass++)
            {
                var drop = new Dictionary<int, float>();
                foreach (var r in All)
                {
                    if (r.kind == RoadKind.Rail) continue;
                    int n = r.p.Count;
                    int segs = r.loop ? n : n - 1;
                    float half = r.RenderHalf + 0.35f;
                    for (int i = 0; i < segs; i++)
                    {
                        int i2 = (i + 1) % n;
                        if (r.span[i] != Span.Ground || r.span[i2] != Span.Ground) continue;
                        Vector3 a = r.p[i], b = r.p[i2];
                        Vector3 ra = new Vector3(r.dir[i].y, 0f, -r.dir[i].x), rb = new Vector3(r.dir[i2].y, 0f, -r.dir[i2].x);
                        for (float t = 0f; t < 1f; t += 0.5f)
                        {
                            Vector3 c = Vector3.Lerp(a, b, t), rr = Vector3.Lerp(ra, rb, t).normalized;
                            for (float off = -half; off <= half + 0.01f; off += half / 4f)
                            {
                                Vector3 q = c + rr * off;
                                if (TerrainMesher.BehindPortal(q.x, q.z)) continue;
                                int gi = Mathf.Clamp(Mathf.FloorToInt((q.x + World.Half) / World.Cell), 0, World.N - 1);
                                int gj = Mathf.Clamp(Mathf.FloorToInt((q.z + World.Half) / World.Cell), 0, World.N - 1);
                                for (int k = 0; k < 2; k++)
                                {
                                    if (World.Hole[(gj * World.N + gi) * 2 + k]) continue;
                                    World.TriangleVerts(gi, gj, k, tri);
                                    if (!Bary(new Vector2(q.x, q.z), tri, out float h)) continue;
                                    float excess = h - (c.y - clear);
                                    if (excess <= 0.005f) break;
                                    for (int v = 0; v < 3; v++)
                                    {
                                        if (TerrainMesher.BehindPortal(tri[v].x, tri[v].z)) continue;
                                        int vi = World.Vi(Mathf.RoundToInt((tri[v].x + World.Half) / World.Cell), Mathf.RoundToInt((tri[v].z + World.Half) / World.Cell));
                                        drop[vi] = Mathf.Max(drop.TryGetValue(vi, out float old) ? old : 0f, excess + 0.02f);
                                    }
                                    break;
                                }
                            }
                        }
                    }
                }
                if (drop.Count == 0) break;
                foreach (var kv in drop) World.Height[kv.Key] -= kv.Value;
            }
        }

        static bool Bary(Vector2 p, Vector3[] t, out float h)
        {
            h = 0f;
            Vector3 a = t[0], b = t[1], c = t[2];
            float det = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z);
            if (Mathf.Abs(det) < 1e-9f) return false;
            float l1 = ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / det;
            float l2 = ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / det;
            float l3 = 1f - l1 - l2;
            if (l1 < -1e-4f || l2 < -1e-4f || l3 < -1e-4f) return false;
            h = l1 * a.y + l2 * b.y + l3 * c.y;
            return true;
        }

        // -------------------------------------------------------------------------------------------
        /// <summary>Nearest road sample (any road). Slow-ish; use for respawn / UI, not per frame.</summary>
        public static bool Nearest(Vector3 pos, out Road road, out int index, float maxDist = 99999f)
        {
            road = null; index = -1; float best = maxDist * maxDist;
            foreach (var r in All)
                for (int i = 0; i < r.p.Count; i += 2)
                {
                    float dx = r.p[i].x - pos.x, dz = r.p[i].z - pos.z;
                    float d = dx * dx + dz * dz;
                    if (d < best) { best = d; road = r; index = i; }
                }
            return road != null;
        }

        public static float RoadDistAt(float x, float z)
        {
            float fx = (x + World.Half) / World.Cell, fz = (z + World.Half) / World.Cell;
            int i = Mathf.Clamp(Mathf.FloorToInt(fx), 0, World.N - 1), j = Mathf.Clamp(Mathf.FloorToInt(fz), 0, World.N - 1);
            float u = Mathf.Clamp01(fx - i), v = Mathf.Clamp01(fz - j);
            float a = Mathf.Lerp(World.RoadDist[World.Vi(i, j)], World.RoadDist[World.Vi(i + 1, j)], u);
            float b = Mathf.Lerp(World.RoadDist[World.Vi(i, j + 1)], World.RoadDist[World.Vi(i + 1, j + 1)], u);
            return Mathf.Lerp(a, b, v);
        }
    }
}
