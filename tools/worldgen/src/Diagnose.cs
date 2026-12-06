using System;
using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>
    /// Road sanity report (run with "worldgen.dll .bake --diagnose"): terrain poking through road
    /// surfaces, steps in road profiles, roads crossing or overlapping at different heights, junction
    /// height mismatches and blocked tunnel mouths. Prints one line per problem run.
    /// </summary>
    public static class Diagnose
    {
        static bool InHole(float x, float z)
        {
            float fx = (x + World.Half) / World.Cell, fz = (z + World.Half) / World.Cell;
            int i = Mathf.Clamp(Mathf.FloorToInt(fx), 0, World.N - 1), j = Mathf.Clamp(Mathf.FloorToInt(fz), 0, World.N - 1);
            var tri = new Vector3[3];
            for (int k = 0; k < 2; k++)
            {
                World.TriangleVerts(i, j, k, tri);
                if (PointInTri(new Vector2(x, z), tri) && World.Hole[(j * World.N + i) * 2 + k]) return true;
            }
            return false;
        }

        static bool PointInTri(Vector2 p, Vector3[] t)
        {
            Vector2 a = new Vector2(t[0].x, t[0].z), b = new Vector2(t[1].x, t[1].z), c = new Vector2(t[2].x, t[2].z);
            float d1 = (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y);
            float d2 = (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y);
            float d3 = (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y);
            bool neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0;
            return !(neg && pos);
        }

        static Vector3 Right(Vector2 d) { return new Vector3(d.y, 0f, -d.x); }

        /// <summary>Cover over every cave/tunnel: floor, roof, shell top vs natural and final ground.</summary>
        public static void Tubes()
        {
            foreach (var t in Backroads.Tubes.All)
            {
                Console.WriteLine($"== {t.name} {t.style} open {t.openStart}/{t.openEnd} n={t.path.Count} len={t.length:0}");
                for (int i = 0; i < t.path.Count; i += 2)
                {
                    var p = t.path[i];
                    float nat = World.NaturalHeight(p.x, p.z), g = World.GroundHeight(p.x, p.z);
                    float roof = p.y + t.ceil[i], shellTop = roof + t.shell;
                    Console.WriteLine($"  {i,3} s={t.along[i],5:0} ({p.x,6:0},{p.z,6:0}) floor {p.y,6:0.0} roof {roof,6:0.0} nat {nat,6:0.0} ground {g,6:0.0} cover {g - shellTop,6:0.0} hw {t.halfW[i]:0.0}{(InHole(p.x, p.z) ? " HOLE" : "")}");
                }
            }
        }

        public static int Run()
        {
            int problems = 0;
            var dbg = System.Environment.GetEnvironmentVariable("BR_AT");
            if (dbg != null) { var xy = dbg.Split(','); TerrainMesher.DebugAt(float.Parse(xy[0]), float.Parse(xy[1])); }
            void Report(string kind, string where, string detail) { problems++; Console.WriteLine($"  [{kind}] {where}: {detail}"); }
            string At(Vector3 p) => $"({p.x:0},{p.z:0}) godot ({p.x:0},{-p.z:0})";

            // 1. terrain above the road surface (ground spans only), 2. steps in the profile
            foreach (var r in Roads.All)
            {
                int n = r.p.Count;
                int runStart = -1; float runMax = 0f;
                for (int i = 0; i <= n; i++)
                {
                    float worst = 0f;
                    if (i < n && r.span[i] == Span.Ground)
                    {
                        var a = r.p[i];
                        var rt = Right(r.dir[i]);
                        for (int s = -2; s <= 2; s++)
                        {
                            var q = a + rt * (r.halfWidth * s / 2f);
                            if (InHole(q.x, q.z) || TerrainMesher.BehindPortal(q.x, q.z)) continue;
                            float sh = TerrainMesher.SurfaceHeight(q.x, q.z);
                            if (!float.IsNaN(sh)) worst = Mathf.Max(worst, sh - a.y);
                        }
                    }
                    if (worst > 0.3f)
                    {
                        if (runStart < 0) { runStart = i; runMax = 0f; }
                        runMax = Mathf.Max(runMax, worst);
                    }
                    else if (runStart >= 0)
                    {
                        Report("TERRAIN OVER ROAD", r.name + " #" + runStart + "-" + (i - 1) + " " + At(r.p[runStart]), $"up to {runMax:0.0} m over {(i - runStart) * 2} m");
                        runStart = -1;
                    }
                }
                for (int i = 1; i < n; i++)
                {
                    float dy = Mathf.Abs(r.p[i].y - r.p[i - 1].y);
                    float dxz = Vector2.Distance(new Vector2(r.p[i].x, r.p[i].z), new Vector2(r.p[i - 1].x, r.p[i - 1].z));
                    if (dy > 0.5f || dxz > 3.5f) Report("STEP", r.name + " #" + i + " " + At(r.p[i]), $"dy {dy:0.00} m, dxz {dxz:0.00} m");
                }
            }

            // 3. crossings and overlaps between different roads
            for (int ra = 0; ra < Roads.All.Count; ra++)
                for (int rb = ra + 1; rb < Roads.All.Count; rb++)
                {
                    var A = Roads.All[ra]; var B = Roads.All[rb];
                    int lastReported = -100;
                    for (int i = 0; i < A.p.Count; i++)
                    {
                        var a = A.p[i];
                        // nearest sample of B
                        float bd = float.MaxValue; int bj = -1;
                        for (int j = 0; j < B.p.Count; j++)
                        {
                            float d = (new Vector2(B.p[j].x - a.x, B.p[j].z - a.z)).sqrMagnitude;
                            if (d < bd) { bd = d; bj = j; }
                        }
                        float dist = Mathf.Sqrt(bd);
                        float reach = A.halfWidth + B.halfWidth + 3f;
                        if (dist > reach) continue;
                        float dy = a.y - B.p[bj].y;
                        bool sep = (A.span[i] != Span.Ground || B.span[bj] != Span.Ground) && Mathf.Abs(dy) > 6f;
                        if (sep) continue;
                        // a branch meeting its parent is checked at the seam below (it climbs away at its own grade)
                        bool joinEnd = (A.startJoin == B || A.endJoin == B || B.startJoin == A || B.endJoin == A);
                        if (joinEnd) continue;
                        if (Mathf.Abs(dy) > 0.35f && i - lastReported > 6)
                        {
                            Report("CROSSING", A.name + " #" + i + " x " + B.name + " #" + bj + " " + At(a),
                                $"centers {dist:0.0} m apart, heights differ {dy:0.00} m ({A.span[i]}/{B.span[bj]})");
                            lastReported = i;
                        }
                    }
                }

            // 4. joins: the part of a branch's ribbon on its parent tucks under the parent's surface; where
            // the ribbon leaves the parent's edge the two surfaces must meet without a step
            foreach (var r in Roads.All)
            {
                foreach (var end in new[] { 0, r.p.Count - 1 })
                {
                    Road parent = end == 0 ? r.startJoin : r.endJoin;
                    if (parent == null) continue;
                    int step = end == 0 ? 1 : -1;
                    float worst = 0f; Vector3 worstAt = r.p[end];
                    for (int k = 0, i = end; k < 40 && i >= 0 && i < r.p.Count; k++, i += step)
                    {
                        Vector3 c = r.p[i];
                        Vector3 rr = new Vector3(r.dir[i].y, 0f, -r.dir[i].x);
                        bool any = false;
                        for (float off = -r.RenderHalf; off <= r.RenderHalf + 0.01f; off += r.RenderHalf / 4f)
                        {
                            Vector3 q = c + rr * off;
                            float py = Roads.SurfaceY(parent, new Vector2(q.x, q.z), out float d);
                            float gap = d - parent.RenderHalf;
                            if (gap < -0.05f || gap > 1.0f) { any |= gap <= 1.0f; continue; }
                            any = true;
                            float s = Mathf.Abs(c.y - py);
                            if (s > worst) { worst = s; worstAt = q; }
                        }
                        if (!any && k > 2) break;
                    }
                    // the mesher bends the ribbon over RoadMesher.SeamBlend metres: flag it if that is steep
                    if (worst / RoadMesher.SeamBlend > 0.12f) Report("JOIN STEP", r.name + (end == 0 ? " start" : " end") + " on " + parent.name + " " + At(r.p[end]), $"{worst:0.00} m height change where the ribbon leaves the parent's edge, at {At(worstAt)}");
                }
            }

            // 5. tunnel / cave mouths: terrain in front of the opening along the road
            foreach (var r in Roads.All)
            {
                int n = r.p.Count;
                for (int i = 1; i < n; i++)
                {
                    bool enter = r.span[i] == Span.Tunnel && r.span[i - 1] != Span.Tunnel;
                    bool exit = r.span[i - 1] == Span.Tunnel && r.span[i] != Span.Tunnel;
                    if (!enter && !exit) continue;
                    int dirStep = enter ? -1 : 1;
                    float worst = 0f;
                    Vector3 worstAt = Vector3.zero;
                    for (int k = 0; k < 15; k++)
                    {
                        int idx = i + dirStep * k;
                        if (idx < 0 || idx >= n) break;
                        var a = r.p[idx];
                        var rt = Right(r.dir[idx]);
                        for (int s = -2; s <= 2; s++)
                        {
                            var q = a + rt * (r.halfWidth * s / 2f);
                            if (InHole(q.x, q.z) || TerrainMesher.BehindPortal(q.x, q.z)) continue;
                            float h = TerrainMesher.SurfaceHeight(q.x, q.z) - a.y;
                            if (float.IsNaN(h)) continue;
                            // inside the cutting the walls may rise, but not over the lane
                            if (h > worst) { worst = h; worstAt = q; }
                        }
                    }
                    if (worst > 0.3f) Report("PORTAL BLOCKED", r.name + " " + (enter ? "entrance" : "exit") + " #" + i + " " + At(r.p[i]), $"terrain up to {worst:0.0} m above the road within 30 m of the mouth, at {At(worstAt)}");
                }
            }
            using (var w = new System.IO.StreamWriter("/tmp/road_profiles.tsv"))
                foreach (var r in Roads.All)
                    for (int i = 0; i < r.p.Count; i++)
                        w.WriteLine($"{r.name}\t{i}\t{r.p[i].x:0.0}\t{r.p[i].y:0.00}\t{r.p[i].z:0.0}\t{r.nat[i]:0.00}\t{r.span[i]}\t{World.GroundHeight(r.p[i].x, r.p[i].z):0.00}");
            Console.WriteLine($"diagnose: {problems} problems");
            return problems;
        }
    }
}
