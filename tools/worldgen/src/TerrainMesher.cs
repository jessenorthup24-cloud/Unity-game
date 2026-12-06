using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>Chunk output: render mesh for the ground, a welded collider mesh, and prop meshes.</summary>
    public class ChunkData
    {
        public int ci, cj;
        public Vector3 center;
        public MeshBuilder ground = new MeshBuilder();
        public List<Vector3> colVerts = new List<Vector3>();
        public List<int> colTris = new List<int>();
        public MeshBuilder props = new MeshBuilder();     // near detail
        public MeshBuilder propsFar = new MeshBuilder();  // far LOD
        public MeshBuilder propCol = new MeshBuilder();   // trunks & rocks for physics
        public readonly List<PackInst> inst = new List<PackInst>();   // handcrafted pack items
        public int trees, rocks, small;
    }

    public static partial class TerrainMesher
    {
        public static ChunkData BuildChunk(int ci, int cj)
        {
            var cd = new ChunkData { ci = ci, cj = cj };
            int i0 = ci * World.ChunkCells, j0 = cj * World.ChunkCells;
            cd.center = new Vector3(World.GX(i0) + World.ChunkCells * World.Cell * 0.5f, 0f, World.GZ(j0) + World.ChunkCells * World.Cell * 0.5f);
            var tri = new Vector3[3];
            // collider: welded grid
            int n = World.ChunkCells + 1;
            for (int j = 0; j < n; j++)
                for (int i = 0; i < n; i++)
                    cd.colVerts.Add(World.GP(i0 + i, j0 + j));
            float hsum = 0f;
            for (int j = j0; j < j0 + World.ChunkCells; j++)
                for (int i = i0; i < i0 + World.ChunkCells; i++)
                {
                    for (int k = 0; k < 2; k++)
                    {
                        if (World.Hole[(j * World.N + i) * 2 + k]) continue;
                        World.TriangleVerts(i, j, k, tri);
                        Vector3 c = (tri[0] + tri[1] + tri[2]) / 3f;
                        Vector3 nrm = Vector3.Cross(tri[1] - tri[0], tri[2] - tri[0]).normalized;
                        float rnd = Noise.Hash(i * 2 + k, j, 11);
                        Color32 col = World.TerrainColor(c.x, c.z, c.y, nrm.y, rnd);
                        if (World.HoleClip.TryGetValue((j * World.N + i) * 2 + k, out float yc))
                        {
                            // a clipped triangle at a cave mouth still gets the portal split first, so it
                            // matches its split neighbours
                            if (SplitAtPortal(tri, out var po, out var pi))
                            {
                                foreach (var part in new[] { po, pi })
                                {
                                    var cp = ClipAbove(part, yc);
                                    if (cp.Count >= 3) EmitPoly(cd, cp, col);
                                }
                                SealCracks(cd, tri, col, i, j, k);
                            }
                            else
                            {
                                var poly = ClipAbove(new List<Vector3>(tri), yc);
                                if (poly.Count >= 3) EmitPoly(cd, poly, col);
                            }
                            hsum += c.y;
                            continue;
                        }
                        if (ClipAtPortal(cd, tri, col, i, j, k)) { hsum += c.y; continue; }
                        cd.ground.TriW(tri[0], tri[1], tri[2], col);
                        hsum += c.y;
                        // collider triangle indices (local grid)
                        cd.colTris.Add(LocalIndex(tri[0], i0, j0, n));
                        cd.colTris.Add(LocalIndex(tri[1], i0, j0, n));
                        cd.colTris.Add(LocalIndex(tri[2], i0, j0, n));
                    }
                }
            cd.center.y = hsum / Mathf.Max(1, cd.ground.VertexCount / 3);
            Scatter(cd);
            return cd;
        }

        // ------------------------------------------------------------------------------------------
        // Tunnel and cave mouths. The ground is a 7 m grid, so a triangle reaching from the raised
        // hillside behind a portal down to the flattened road in front of it used to slope right
        // across the opening. Such triangles are split along the facade plane instead: the part in
        // front keeps the low (road side) heights, the part behind keeps the hillside heights, and the
        // step between them hides inside the facade block.
        struct PortalCut { public Vector2 p, inward, side; public float w, top, open, floor; }
        static List<PortalCut> cuts;

        static void EnsureCuts()
        {
            if (cuts != null) return;
            cuts = new List<PortalCut>();
            foreach (var t in Tubes.All)
            {
                for (int e = 0; e < 2; e++)
                {
                    bool start = e == 0;
                    if (start ? !t.openStart : !t.openEnd) continue;
                    int idx = start ? 0 : t.path.Count - 1;
                    Vector2 inward = start ? t.dir[idx] : -t.dir[idx];
                    var pc = new PortalCut();
                    pc.inward = inward.normalized;
                    pc.side = new Vector2(-pc.inward.y, pc.inward.x);
                    // same plane the road cut uses to keep the hillside (Roads.ApplyToTerrain: -0.5 m)
                    pc.p = new Vector2(t.path[idx].x, t.path[idx].z) - pc.inward * 0.5f;
                    pc.w = Tubes.FacadeHalfWidth(t, idx) - 0.4f;
                    // the step at the cut has to stay inside the facade block: a mesa much taller than the
                    // facade must not keep its full height right at the cut (that opened a window above it)
                    pc.top = t.path[idx].y + Tubes.FacadeTop(t, idx) - 0.8f;
                    pc.open = t.halfW[idx] + 1.2f;
                    pc.floor = t.path[idx].y;
                    cuts.Add(pc);
                }
            }
        }

        /// <summary>The part of a triangle above height yc (Sutherland-Hodgman against one plane).</summary>
        static List<Vector3> ClipAbove(List<Vector3> tri, float yc)
        {
            var o = new List<Vector3>();
            for (int v = 0; v < tri.Count; v++)
            {
                Vector3 a = tri[v], b = tri[(v + 1) % tri.Count];
                bool ia = a.y >= yc, ib = b.y >= yc;
                if (ia) o.Add(a);
                if (ia != ib) o.Add(Vector3.Lerp(a, b, (yc - a.y) / (b.y - a.y)));
            }
            return o;
        }

        static bool ClipAtPortal(ChunkData cd, Vector3[] tri, Color32 col, int ci, int cj, int ck)
        {
            if (!SplitAtPortal(tri, out var outside, out var inside)) return false;
            EmitPoly(cd, outside, col);
            EmitPoly(cd, inside, col);
            SealCracks(cd, tri, col, ci, cj, ck);
            // close the step between the two pieces; the facade hides it, except where the facade's
            // rocky outline dips below the cut height
            var cutLo = new List<Vector3>();
            var cutIn = new List<Vector3>();
            foreach (var q in outside) if (!InList(tri, q)) cutLo.Add(q);
            foreach (var q in inside) if (!InList(tri, q)) cutIn.Add(q);
            if (cutLo.Count == 2 && cutIn.Count == 2 && OutsideOpening(cutLo[0]) && OutsideOpening(cutLo[1]))
            {
                // match the pairs by position
                if ((new Vector2(cutLo[0].x - cutIn[0].x, cutLo[0].z - cutIn[0].z)).sqrMagnitude > 1e-4f) cutIn.Reverse();
                Fin(cd, cutLo[0], cutLo[1], cutIn[1], col);
                Fin(cd, cutLo[0], cutIn[1], cutIn[0], col);
            }
            return true;
        }

        /// <summary>
        /// A split triangle no longer follows its edges where they cross the portal plane. When the
        /// neighbor across such an edge is not split, the sliver between that neighbor's straight edge
        /// and the stepped boundary is filled (both sides) so no crack shows next to the facade.
        /// </summary>
        static void SealCracks(ChunkData cd, Vector3[] tri, Color32 col, int ci, int cj, int ck)
        {
            var nb = new Vector3[3];
            foreach (var pc in cuts)
            {
                var s = new float[3];
                for (int v = 0; v < 3; v++) s[v] = Vector2.Dot(new Vector2(tri[v].x, tri[v].z) - pc.p, pc.inward);
                if (!(Mathf.Min(s[0], Mathf.Min(s[1], s[2])) < 0f && Mathf.Max(s[0], Mathf.Max(s[1], s[2])) > 0f)) continue;
                for (int v = 0; v < 3; v++)
                {
                    Vector3 a = tri[v], b = tri[(v + 1) % 3];
                    float sa = s[v], sb = s[(v + 1) % 3];
                    if ((sa < 0f) == (sb < 0f)) continue;
                    float t = sa / (sa - sb);
                    Vector3 line = Vector3.Lerp(a, b, t);
                    if (!OutsideOpening(line)) continue;   // never put a fin across the road or cave floor
                    if (!NeighborUnsplit(a, b, ci, cj, ck, nb)) continue;
                    Vector3 lo = sa < 0f ? a : b, hi = sa < 0f ? b : a;
                    Vector3 cLo = new Vector3(line.x, lo.y, line.z);
                    Vector3 cIn = new Vector3(line.x, Mathf.Max(lo.y, Mathf.Min(hi.y, pc.top)), line.z);
                    Fin(cd, lo, cLo, line, col);
                    Fin(cd, hi, cIn, line, col);
                }
                return;
            }
        }

        /// <summary>Beside the cave/tunnel mouth (never across the opening itself).</summary>
        static bool OutsideOpening(Vector3 q)
        {
            foreach (var pc in cuts)
            {
                Vector2 rel = new Vector2(q.x, q.z) - pc.p;
                if (Mathf.Abs(Vector2.Dot(rel, pc.inward)) > 0.5f) continue;
                return Mathf.Abs(Vector2.Dot(rel, pc.side)) > pc.open;
            }
            return false;
        }

        static bool InList(Vector3[] tri, Vector3 q)
        {
            for (int v = 0; v < 3; v++) if ((tri[v] - q).sqrMagnitude < 1e-6f) return true;
            return false;
        }

        static void Fin(ChunkData cd, Vector3 a, Vector3 b, Vector3 c, Color32 col)
        {
            if (Vector3.Cross(b - a, c - a).sqrMagnitude < 1e-4f) return;
            cd.ground.TriW(a, b, c, col);
            cd.ground.TriW(a, c, b, col);
        }

        static bool NeighborUnsplit(Vector3 a, Vector3 b, int ci, int cj, int ck, Vector3[] nb)
        {
            for (int dj = -1; dj <= 1; dj++)
                for (int di = -1; di <= 1; di++)
                    for (int k = 0; k < 2; k++)
                    {
                        int i = ci + di, j = cj + dj;
                        if (i < 0 || j < 0 || i >= World.N || j >= World.N || (di == 0 && dj == 0 && k == ck)) continue;
                        World.TriangleVerts(i, j, k, nb);
                        int hits = 0;
                        for (int v = 0; v < 3; v++)
                            if ((nb[v] - a).sqrMagnitude < 1e-4f || (nb[v] - b).sqrMagnitude < 1e-4f) hits++;
                        if (hits < 2) continue;
                        if (World.Hole[(j * World.N + i) * 2 + k]) return false;
                        return !SplitAtPortal(nb, out var o, out var n);
                    }
            return false;
        }

        /// <summary>True behind a portal's facade plane (inside the facade or cave mouth).</summary>
        public static bool BehindPortal(float x, float z)
        {
            EnsureCuts();
            foreach (var pc in cuts)
            {
                Vector2 rel = new Vector2(x, z) - pc.p;
                float sIn = Vector2.Dot(rel, pc.inward);
                if (sIn > 0f && sIn < 20f && Mathf.Abs(Vector2.Dot(rel, pc.side)) < pc.w) return true;
            }
            return false;
        }

        /// <summary>Ground surface height as meshed (grid triangles, split at portals); NaN over holes.</summary>
        public static float SurfaceHeight(float x, float z)
        {
            float fx = (x + World.Half) / World.Cell, fz = (z + World.Half) / World.Cell;
            int i = Mathf.Clamp(Mathf.FloorToInt(fx), 0, World.N - 1), j = Mathf.Clamp(Mathf.FloorToInt(fz), 0, World.N - 1);
            var tri = new Vector3[3];
            var q = new Vector2(x, z);
            for (int k = 0; k < 2; k++)
            {
                World.TriangleVerts(i, j, k, tri);
                if (!InTri(q, tri[0], tri[1], tri[2], out float h)) continue;
                if (World.Hole[(j * World.N + i) * 2 + k]) return float.NaN;
                bool clipped = World.HoleClip.TryGetValue((j * World.N + i) * 2 + k, out float yc);
                if (!SplitAtPortal(tri, out var o, out var n)) return clipped && h < yc ? float.NaN : h;
                foreach (var poly in new[] { o, n })
                    for (int t = 1; t + 1 < poly.Count; t++)
                        if (InTri(q, poly[0], poly[t], poly[t + 1], out float hh)) return clipped && hh < yc ? float.NaN : hh;
                return clipped && h < yc ? float.NaN : h;
            }
            return World.GroundHeight(x, z);
        }

        static bool InTri(Vector2 p, Vector3 a, Vector3 b, Vector3 c, out float h)
        {
            h = 0f;
            float det = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z);
            if (Mathf.Abs(det) < 1e-9f) return false;
            float l1 = ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / det;
            float l2 = ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / det;
            float l3 = 1f - l1 - l2;
            if (l1 < -1e-4f || l2 < -1e-4f || l3 < -1e-4f) return false;
            h = l1 * a.y + l2 * b.y + l3 * c.y;
            return true;
        }

        public static void DebugAt(float x, float z)
        {
            EnsureCuts();
            float fx = (x + World.Half) / World.Cell, fz = (z + World.Half) / World.Cell;
            int i = Mathf.FloorToInt(fx), j = Mathf.FloorToInt(fz);
            var tri = new Vector3[3];
            for (int k = 0; k < 2; k++)
            {
                World.TriangleVerts(i, j, k, tri);
                bool inT = InTri(new Vector2(x, z), tri[0], tri[1], tri[2], out float h);
                System.Console.WriteLine($" tri k={k} in={inT} h={h:0.0} hole={World.Hole[(j * World.N + i) * 2 + k]} verts {tri[0]} {tri[1]} {tri[2]}");
                foreach (var pc in cuts)
                {
                    if (Vector2.Distance(pc.p, new Vector2(x, z)) > 40f) continue;
                    var sb = new System.Text.StringBuilder();
                    for (int v = 0; v < 3; v++)
                    {
                        Vector2 rel = new Vector2(tri[v].x, tri[v].z) - pc.p;
                        sb.Append($" s={Vector2.Dot(rel, pc.inward):0.0} l={Vector2.Dot(rel, pc.side):0.0} y={tri[v].y:0.0};");
                    }
                    System.Console.WriteLine($"   cut at {pc.p} inward {pc.inward} w {pc.w:0.0}:{sb}");
                }
            }
        }

        static bool SplitAtPortal(Vector3[] tri, out List<Vector3> outside, out List<Vector3> inside)
        {
            outside = null; inside = null;
            EnsureCuts();
            foreach (var pc in cuts)
            {
                var s = new float[3];
                bool near = false;
                for (int v = 0; v < 3; v++)
                {
                    Vector2 rel = new Vector2(tri[v].x, tri[v].z) - pc.p;
                    s[v] = Vector2.Dot(rel, pc.inward);
                    if (Mathf.Abs(Vector2.Dot(rel, pc.side)) < pc.w + World.Cell * 1.5f && Mathf.Abs(s[v]) < World.Cell * 2f) near = true;
                }
                if (!near) continue;
                if (!(Mathf.Min(s[0], Mathf.Min(s[1], s[2])) < 0f && Mathf.Max(s[0], Mathf.Max(s[1], s[2])) > 0f)) continue;
                // where the triangle edges cross the plane, and are those crossings within the facade?
                outside = new List<Vector3>();
                inside = new List<Vector3>();
                bool within = true;
                for (int v = 0; v < 3; v++)
                {
                    Vector3 a = tri[v], b = tri[(v + 1) % 3];
                    float sa = s[v], sb = s[(v + 1) % 3];
                    if (sa < 0f) outside.Add(a); else inside.Add(a);
                    if ((sa < 0f) != (sb < 0f))
                    {
                        float t = sa / (sa - sb);
                        Vector3 x = Vector3.Lerp(a, b, t);
                        float lat = Vector2.Dot(new Vector2(x.x, x.z) - pc.p, pc.side);
                        if (Mathf.Abs(lat) > pc.w) within = false;
                        // each side keeps its own height at the cut
                        Vector3 lo = sa < 0f ? a : b, hi = sa < 0f ? b : a;
                        // across the opening the ground in front never stands above the cave or tunnel
                        // floor: a grid vertex a few metres out (up on a dune or the road's crest) used to
                        // carry its height right to the mouth, leaving a lip you couldn't drive out over
                        float yo = Mathf.Abs(lat) < pc.open + 1.5f ? Mathf.Min(lo.y, pc.floor - 0.05f) : lo.y;
                        outside.Add(new Vector3(x.x, yo, x.z));
                        inside.Add(new Vector3(x.x, Mathf.Max(lo.y, Mathf.Min(hi.y, pc.top)), x.z));
                    }
                }
                if (!within) { outside = null; inside = null; return false; }
                return true;
            }
            return false;
        }

        static void EmitPoly(ChunkData cd, List<Vector3> poly, Color32 col)
        {
            for (int q = 1; q + 1 < poly.Count; q++)
            {
                Vector3 a = poly[0], b = poly[q], c = poly[q + 1];
                // keep the grid's winding (counter-clockwise seen from above in this frame)
                Vector3 nrm = Vector3.Cross(b - a, c - a);
                if (nrm.y < 0f) { var t = b; b = c; c = t; }
                if (Vector3.Cross(b - a, c - a).sqrMagnitude < 1e-6f) continue;
                cd.ground.TriW(a, b, c, col);
                int baseIdx = cd.colVerts.Count;
                cd.colVerts.Add(a); cd.colVerts.Add(b); cd.colVerts.Add(c);
                cd.colTris.Add(baseIdx); cd.colTris.Add(baseIdx + 1); cd.colTris.Add(baseIdx + 2);
            }
        }

        static int LocalIndex(Vector3 p, int i0, int j0, int n)
        {
            int i = Mathf.RoundToInt((p.x + World.Half) / World.Cell) - i0;
            int j = Mathf.RoundToInt((p.z + World.Half) / World.Cell) - j0;
            return j * n + i;
        }

        // ------------------------------------------------------------------------------------------
        static readonly Color32[] FlowerCols = { MathUtil.C(250, 220, 70), MathUtil.C(240, 240, 250), MathUtil.C(220, 90, 150), MathUtil.C(150, 110, 230), MathUtil.C(250, 140, 60) };

        static void Scatter(ChunkData cd)
        {
            float step = 4.6f;
            float x0 = World.GX(cd.ci * World.ChunkCells), z0 = World.GZ(cd.cj * World.ChunkCells);
            float size = World.ChunkCells * World.Cell;
            int cells = Mathf.FloorToInt(size / step);
            for (int gj = 0; gj < cells; gj++)
                for (int gi = 0; gi < cells; gi++)
                {
                    int hx = cd.ci * 1000 + gi, hz = cd.cj * 1000 + gj;
                    float jx = Noise.Hash(hx, hz, 1), jz = Noise.Hash(hx, hz, 2), roll = Noise.Hash(hx, hz, 3), pick = Noise.Hash(hx, hz, 4);
                    float x = x0 + (gi + 0.15f + jx * 0.7f) * step, z = z0 + (gj + 0.15f + jz * 0.7f) * step;
                    var rng = new Rng(hx * 7919 + hz * 104729);
                    PlaceOne(cd, x, z, roll, pick, rng);
                }
        }

        static bool HoleNear(float x, float z)
        {
            int i = Mathf.Clamp(Mathf.FloorToInt((x + World.Half) / World.Cell), 1, World.N - 2);
            int j = Mathf.Clamp(Mathf.FloorToInt((z + World.Half) / World.Cell), 1, World.N - 2);
            for (int dj = -1; dj <= 1; dj++)
                for (int di = -1; di <= 1; di++)
                {
                    int b = ((j + dj) * World.N + (i + di)) * 2;
                    if (World.Hole[b] || World.Hole[b + 1] || World.HoleClip.ContainsKey(b) || World.HoleClip.ContainsKey(b + 1)) return true;
                }
            return false;
        }

        public static bool DebugFloat;

        static void PlaceOne(ChunkData cd, float x, float z, float roll, float pick, Rng rng)
        {
            if (!World.InWorld(x, z, 2f)) return;
            float h = World.GroundHeight(x, z);
            if (h < 0.6f) return;
            float roadD = Roads.RoadDistAt(x, z);
            if (roadD < 2.2f) return;
            var lake = World.LakeAt(x, z, 4f);
            if (lake != null && h < lake.level + 0.5f)
            {
                if (!lake.frozen && h > lake.level - 0.6f && roll < 0.5f) Props.Reeds(cd.props, new Vector3(x, h, z), rng);
                return;
            }
            if (Places.InClearZone(x, z))
            {
                // clearings around places still get grass, flowers and the odd bush, just not on anything
                if (Pack.Available && roll < 0.2f && roadD > 3f && !HoleNear(x, z) && !Locations.Occupied(x, z))
                    ClearingClutter(cd, new Vector3(x, h, z), roll, rng, x, z, h);
                return;
            }
            if (HoleNear(x, z)) return;
            if (DebugFloat)
            {
                float sh = SurfaceHeight(x, z);
                if (float.IsNaN(sh) || Mathf.Abs(sh - h) > 0.3f) System.Console.WriteLine($"FLOAT {x:0.0} {z:0.0} h={h:0.0} surf={sh:0.0}");
            }
            Vector3 n = World.GroundNormal(x, z);
            Vector3 p = new Vector3(x, h, z);
            var w = World.Weights(x, z);
            bool treeOk = roadD > 4.5f;
            float snowLine = World.SnowLine(z);
            bool snowy = h > snowLine - 8f || w.snow * MathUtil.Smoothstep(300f, 380f, z) > 0.45f;
            bool beach = h < 2.8f && x * x + z * z > 420f * 420f && w.desert < 0.8f;

            if (Pack.Available)
            {
                PlacePack(cd, p, n, w, roll, pick, rng, treeOk, snowy, beach, h, x, z);
                return;
            }
            // steep ground: rocks only
            if (n.y < 0.72f)
            {
                if (roll < 0.07f)
                {
                    Color32 rc = w.desert > 0.4f ? MathUtil.C(178, 102, 70) : MathUtil.C(128, 124, 120);
                    float s = 0.8f + pick * 2.2f;
                    Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, rc, snowy && n.y > 0.5f);
                    cd.rocks++;
                }
                return;
            }

            if (beach)
            {
                if (roll < 0.006f) { Props.Log(cd.props, p, pick * 360f, 3f + pick * 2f, rng); cd.small++; }
                else if (roll < 0.02f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1f, 0.6f, 0.9f) * (0.6f + pick), rng, MathUtil.C(150, 146, 138), false); cd.rocks++; }
                else if (roll < 0.06f && h > 1.6f) { Props.Grass(cd.props, p, rng, MathUtil.C(176, 176, 110), 0.9f); cd.small++; }
                return;
            }

            // choose a biome for this spot by weight
            float r = pick;
            if ((r -= w.desert) < 0f) { Desert(cd, p, roll, rng, treeOk, h); return; }
            if (snowy) { Snowy(cd, p, roll, rng, treeOk, h); return; }
            if ((r -= w.forest) < 0f) { Forest(cd, p, roll, rng, treeOk, x, z); return; }
            if ((r -= w.alpine) < 0f) { Alpine(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.snow) < 0f) { Alpine(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.farm) < 0f) { Farm(cd, p, roll, rng, treeOk, x, z); return; }
            Meadow(cd, p, roll, rng, treeOk);
        }

        static void Forest(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float x, float z)
        {
            float dens = 0.30f + 0.16f * Noise.Fbm(x / 90f + 20f, z / 90f, 2);
            if (treeOk && roll < dens)
            {
                float t = rng.Value(), s = 0.85f + rng.Value() * 0.5f;
                bool autumn = Noise.Fbm(x / 140f - 7f, z / 140f + 3f, 2) > 0.28f && rng.Chance(0.6f);
                if (t < 0.55f) Props.Oak(cd.props, cd.propsFar, cd.propCol, p, s, rng, autumn);
                else if (t < 0.82f) Props.Pine(cd.props, cd.propsFar, cd.propCol, p, s * 1.1f, rng, false);
                else Props.Birch(cd.props, cd.propsFar, cd.propCol, p, s, rng);
                cd.trees++;
                return;
            }
            roll = (roll - dens) / (1f - dens);
            if (roll < 0.10f) { Props.Shrub(cd.props, p, 1f + rng.Value() * 0.6f, rng, MathUtil.C(74, 126, 56)); cd.small++; }
            else if (roll < 0.13f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1.1f, 0.7f, 1f) * (0.6f + rng.Value()), rng, MathUtil.C(124, 124, 118), false); cd.rocks++; }
            else if (roll < 0.16f) { Props.Mushrooms(cd.props, p, rng); cd.small++; }
            else if (roll < 0.18f) { Props.Log(cd.props, p, rng.Value() * 360f, 2.5f + rng.Value() * 2f, rng); cd.small++; }
            else if (roll < 0.30f) { Props.Grass(cd.props, p, rng, MathUtil.C(84, 140, 60)); cd.small++; }
            else if (roll < 0.34f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
        }

        static void Meadow(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.035f) { Props.Oak(cd.props, cd.propsFar, cd.propCol, p, 1f + rng.Value() * 0.4f, rng, rng.Chance(0.15f)); cd.trees++; }
            else if (roll < 0.06f) { Props.Shrub(cd.props, p, 1f + rng.Value() * 0.5f, rng, MathUtil.C(96, 148, 64)); cd.small++; }
            else if (roll < 0.075f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1f, 0.6f, 0.9f) * (0.6f + rng.Value()), rng, MathUtil.C(140, 136, 128), false); cd.rocks++; }
            else if (roll < 0.20f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
            else if (roll < 0.42f) { Props.Grass(cd.props, p, rng, MathUtil.C(118, 170, 72)); cd.small++; }
        }

        static void Farm(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float x, float z)
        {
            if (treeOk && roll < 0.012f) { Props.Oak(cd.props, cd.propsFar, cd.propCol, p, 1.1f + rng.Value() * 0.3f, rng, false); cd.trees++; }
            else if (roll < 0.05f) { Props.Grass(cd.props, p, rng, MathUtil.C(170, 180, 90), 0.8f); cd.small++; }
            else if (roll < 0.06f) { Props.Flowers(cd.props, p, rng, MathUtil.C(250, 220, 70)); cd.small++; }
        }

        static void Alpine(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.22f) { Props.Pine(cd.props, cd.propsFar, cd.propCol, p, 0.9f + rng.Value() * 0.6f, rng, false); cd.trees++; }
            else if (roll < 0.37f) { float s = 0.7f + rng.Value() * 1.8f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, MathUtil.C(132, 128, 122), false); cd.rocks++; }
            else if (roll < 0.42f) { Props.Shrub(cd.props, p, 0.9f + rng.Value() * 0.4f, rng, MathUtil.C(84, 128, 64)); cd.small++; }
            else if (roll < 0.55f) { Props.Grass(cd.props, p, rng, MathUtil.C(110, 150, 76)); cd.small++; }
            else if (roll < 0.58f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
        }

        static void Snowy(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float h)
        {
            bool aboveTrees = h > 150f;
            if (treeOk && !aboveTrees && roll < 0.2f) { Props.Pine(cd.props, cd.propsFar, cd.propCol, p, 0.9f + rng.Value() * 0.6f, rng, true); cd.trees++; }
            else if (roll < 0.31f) { float s = 0.8f + rng.Value() * 2f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, MathUtil.C(118, 120, 128), true); cd.rocks++; }
            else if (!aboveTrees && roll < 0.325f) { Props.DeadTree(cd.props, cd.propCol, p, 0.9f, rng, MathUtil.C(110, 100, 92)); cd.trees++; }
        }

        static void Desert(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float h)
        {
            if (treeOk && roll < 0.03f) { Props.Saguaro(cd.props, cd.propsFar, cd.propCol, p, 0.8f + rng.Value() * 0.5f, rng); cd.trees++; }
            else if (roll < 0.055f) { Props.PricklyPear(cd.props, p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.07f) { Props.BarrelCactus(cd.props, p, 0.8f + rng.Value() * 0.6f, rng); cd.small++; }
            else if (roll < 0.14f) { Props.Shrub(cd.props, p, 0.8f + rng.Value() * 0.5f, rng, MathUtil.C(156, 160, 116)); cd.small++; }
            else if (roll < 0.17f) { float s = 0.6f + rng.Value() * 1.6f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.3f, s * 0.7f, s), rng, MathUtil.C(186, 112, 76), false); cd.rocks++; }
            else if (treeOk && roll < 0.175f) { Props.DeadTree(cd.props, cd.propCol, p, 0.8f, rng, MathUtil.C(150, 126, 100)); cd.trees++; }
            else if (roll < 0.185f) { Props.Tumbleweed(cd.props, p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.21f) { Props.Grass(cd.props, p, rng, MathUtil.C(190, 176, 110), 0.6f); cd.small++; }
        }
    }
}
