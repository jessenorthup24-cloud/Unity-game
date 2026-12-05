using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public class RoadPiece
    {
        public string name;
        public MeshBuilder render = new MeshBuilder();
        public MeshBuilder col = new MeshBuilder();
        public readonly List<PackInst> pack = new List<PackInst>();
        public readonly List<ColliderBox> boxes = new List<ColliderBox>();
        public readonly List<LightSpot> lights = new List<LightSpot>();
        public Vector3 center;
    }

    /// <summary>Road ribbons with markings, shoulders, bridges, guardrails, delineators, chevrons, power lines and street lamps.</summary>
    public static class RoadMesher
    {
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
        static readonly Color32 Asphalt = C(64, 66, 72), AsphaltSnow = C(92, 96, 104), Shoulder = C(150, 138, 118), Line = C(240, 240, 232), Yellow = C(240, 196, 60);
        static readonly Color32 Gravel = C(170, 154, 126), Dirt = C(146, 108, 72), DirtTrack = C(118, 86, 58), Concrete = C(168, 166, 160), ConcreteDark = C(128, 126, 122);
        static readonly Color32 Rail = C(178, 182, 188), Post = C(236, 236, 230), SnowBank = C(236, 242, 250), Wood = C(116, 84, 58);

        static Vector3 Right(Vector2 d) { return new Vector3(d.y, 0f, -d.x); }

        // per-road junction info, rebuilt for each road in Build
        static bool[] skipSeg;          // branch segments lying on the parent road's surface
        static bool[] noSkirtL, noSkirtR;   // parent skirts where a branch meets the road

        static float DistToRoad(Road o, Vector3 p, out int idx)
        {
            idx = 0; float best = float.MaxValue;
            for (int j = 0; j < o.p.Count; j++)
            {
                float d = (new Vector2(o.p[j].x - p.x, o.p[j].z - p.z)).sqrMagnitude;
                if (d < best) { best = d; idx = j; }
            }
            return Mathf.Sqrt(best);
        }

        static void Junctions(Road r)
        {
            int n = r.p.Count;
            skipSeg = new bool[n];
            noSkirtL = new bool[n];
            noSkirtR = new bool[n];
            // as a branch: drop the segments that sit on the parent's lanes
            foreach (var end in new[] { 0, n - 1 })
            {
                Road parent = end == 0 ? r.startJoin : r.endJoin;
                if (parent == null) continue;
                int step = end == 0 ? 1 : -1;
                float edge = parent.halfWidth + (parent.kind == RoadKind.Highway ? 0.9f : 0.2f) - 0.5f;
                for (int k = 0, i = end; k < 20 && i >= 0 && i < n; k++, i += step)
                {
                    int i2 = i + step;
                    if (i2 < 0 || i2 >= n) break;
                    float d1 = DistToRoad(parent, r.p[i], out _), d2 = DistToRoad(parent, r.p[i2], out _);
                    if (d1 < edge && d2 < edge) skipSeg[Mathf.Min(i, i2)] = true;
                    else break;
                }
            }
            // as a parent: no skirts on the side a branch comes in from
            foreach (var o in Roads.All)
            {
                if (o == r) continue;
                foreach (var end in new[] { 0, o.p.Count - 1 })
                {
                    Road parent = end == 0 ? o.startJoin : o.endJoin;
                    if (parent != r) continue;
                    int step = end == 0 ? 1 : -1;
                    // the branch point where it leaves this road's edge
                    Vector3 bp = o.p[end];
                    for (int k = 0, i = end; k < 20 && i >= 0 && i < o.p.Count; k++, i += step)
                    {
                        bp = o.p[i];
                        if (DistToRoad(r, bp, out _) > r.halfWidth + 1.5f) break;
                    }
                    float clear = o.halfWidth + 3.5f;
                    for (int i = 0; i < n; i++)
                    {
                        Vector2 a2 = new Vector2(r.p[i].x, r.p[i].z);
                        if (Vector2.Distance(a2, new Vector2(bp.x, bp.z)) > clear + r.halfWidth + 2f) continue;
                        float side = Vector2.Dot(new Vector2(bp.x, bp.z) - a2, new Vector2(r.dir[i].y, -r.dir[i].x));
                        if (side >= 0f) noSkirtR[i] = true; else noSkirtL[i] = true;
                    }
                }
            }
        }

        public static List<RoadPiece> Build(Road r)
        {
            var pieces = new List<RoadPiece>();
            int n = r.p.Count;
            int segs = r.loop ? n : n - 1;
            Junctions(r);
            const int perPiece = 90;
            var village = Places.Get(PlaceKind.Village);
            for (int start = 0; start < segs; start += perPiece)
            {
                var piece = new RoadPiece { name = r.name + " " + (start / perPiece) };
                int end = Mathf.Min(segs, start + perPiece);
                Vector3 sum = Vector3.zero;
                for (int i = start; i < end; i++)
                {
                    int i2 = (i + 1) % n;
                    sum += r.p[i];
                    if (skipSeg[i]) continue;
                    Segment(r, i, i2, piece);
                    Roadside(r, i, piece, village);
                }
                piece.center = sum / Mathf.Max(1, end - start);
                pieces.Add(piece);
            }
            return pieces;
        }

        static float TunnelLamp(Tube t, Vector3 p, out float exposure)
        {
            exposure = 1f;
            if (t == null) return 0f;
            t.Project(new Vector2(p.x, p.z), out float s, out float fy, out float hw, out float c, out int seg);
            float depth = Mathf.Min(t.openStart ? s : 999f, t.openEnd ? t.length - s : 999f);
            exposure = Mathf.Lerp(1f, 0.06f, MathUtil.Smoothstep(0f, 26f, depth));
            float m = Mathf.Repeat(s, 14f);
            float lamp = Mathf.Exp(-Mathf.Pow((m - 7f) / 3.5f, 2f));
            return 0.18f + lamp * 0.5f;
        }

        static Tube TubeFor(Road r, int i)
        {
            if (r.span[i] != Span.Tunnel) return null;
            Vector3 p = r.p[i];
            foreach (var t in r.tunnels) if (p.x >= t.min.x && p.x <= t.max.x && p.z >= t.min.y && p.z <= t.max.y) return t;
            return null;
        }

        static void Segment(Road r, int i, int i2, RoadPiece piece)
        {
            var mb = piece.render;
            Vector3 a = r.p[i], b = r.p[i2];
            Vector3 ra = Right(r.dir[i]), rb = Right(r.dir[i2]);
            float hw = r.halfWidth;
            bool tunnel = r.span[i] == Span.Tunnel || r.span[i2] == Span.Tunnel;
            bool bridge = r.span[i] == Span.Bridge && r.span[i2] == Span.Bridge;
            Tube tube = tunnel ? (TubeFor(r, i) ?? TubeFor(r, i2)) : null;
            float lampGlow = TunnelLamp(tube, a, out float expo);
            mb.exposure = (byte)(expo * 255f);
            mb.glow = tunnel ? 1f + lampGlow : 0f;

            float jit = Noise.Hash(i, r.name.Length, 5);
            Color32 surf;
            switch (r.kind)
            {
                case RoadKind.Highway: surf = MathUtil.Jitter(r.snowy ? AsphaltSnow : Asphalt, 0.04f, jit); break;
                case RoadKind.Gravel: surf = MathUtil.Jitter(r.snowy || a.y > World.SnowLine(a.z) ? MathUtil.Mix(Gravel, SnowBank, 0.4f) : Gravel, 0.06f, jit); break;
                default: surf = MathUtil.Jitter(Dirt, 0.06f, jit); break;
            }
            if (r.kind != RoadKind.Highway && World.Weights(a.x, a.z).desert > 0.6f) surf = MathUtil.Mix(surf, C(206, 168, 118), 0.5f);
            if (r.kind == RoadKind.Dirt && a.y > World.SnowLine(a.z) + 5f) surf = MathUtil.Mix(surf, SnowBank, 0.55f);

            Vector3 P(Vector3 c, Vector3 rr, float off, float dy) { return c + rr * off + new Vector3(0, dy, 0); }

            // main surface
            mb.QuadW(P(a, ra, -hw, 0), P(b, rb, -hw, 0), P(b, rb, hw, 0), P(a, ra, hw, 0), surf);
            // collider top
            float colW = hw + (r.kind == RoadKind.Highway ? 0.9f : 0.4f);
            piece.col.QuadW(P(a, ra, -colW, 0), P(b, rb, -colW, 0), P(b, rb, colW, 0), P(a, ra, colW, 0), surf);

            if (r.kind == RoadKind.Highway)
            {
                // shoulders
                Color32 sh = r.snowy ? SnowBank : MathUtil.Jitter(Shoulder, 0.05f, jit);
                float bank = r.snowy && !tunnel && !bridge ? 0.28f : -0.04f;
                mb.QuadW(P(a, ra, -hw - 0.9f, bank), P(b, rb, -hw - 0.9f, bank), P(b, rb, -hw, -0.01f), P(a, ra, -hw, -0.01f), sh);
                mb.QuadW(P(a, ra, hw, -0.01f), P(b, rb, hw, -0.01f), P(b, rb, hw + 0.9f, bank), P(a, ra, hw + 0.9f, bank), sh);
                // edge lines
                float lw = 0.13f, eo = hw - 0.35f;
                mb.QuadW(P(a, ra, -eo - lw, 0.012f), P(b, rb, -eo - lw, 0.012f), P(b, rb, -eo, 0.012f), P(a, ra, -eo, 0.012f), Line);
                mb.QuadW(P(a, ra, eo, 0.012f), P(b, rb, eo, 0.012f), P(b, rb, eo + lw, 0.012f), P(a, ra, eo + lw, 0.012f), Line);
                // center dashes (solid double line in tunnels)
                if (tunnel)
                {
                    mb.QuadW(P(a, ra, -0.18f, 0.012f), P(b, rb, -0.18f, 0.012f), P(b, rb, -0.06f, 0.012f), P(a, ra, -0.06f, 0.012f), Yellow);
                    mb.QuadW(P(a, ra, 0.06f, 0.012f), P(b, rb, 0.06f, 0.012f), P(b, rb, 0.18f, 0.012f), P(a, ra, 0.18f, 0.012f), Yellow);
                }
                else if ((i % 5) < 2)
                    mb.QuadW(P(a, ra, -0.07f, 0.012f), P(b, rb, -0.07f, 0.012f), P(b, rb, 0.07f, 0.012f), P(a, ra, 0.07f, 0.012f), Yellow);
                hw += 0.9f;
            }
            else if (r.kind == RoadKind.Dirt)
            {
                Color32 tr = MathUtil.Mix(DirtTrack, surf, 0.35f);
                mb.QuadW(P(a, ra, -1.2f, 0.01f), P(b, rb, -1.2f, 0.01f), P(b, rb, -0.6f, 0.01f), P(a, ra, -0.6f, 0.01f), tr);
                mb.QuadW(P(a, ra, 0.6f, 0.01f), P(b, rb, 0.6f, 0.01f), P(b, rb, 1.2f, 0.01f), P(a, ra, 1.2f, 0.01f), tr);
            }

            if (!bridge && !tunnel)
            {
                // skirts that tuck into the terrain. Gravel and dirt tracks get them in the colour of the
                // ground beside them, so a track reads as worn into the ground rather than a raised slab.
                bool track = r.kind != RoadKind.Highway;
                Color32 sk = r.snowy ? SnowBank : MathUtil.Jitter(r.kind == RoadKind.Highway ? Shoulder : surf, 0.1f, 0.3f);
                float ed = r.snowy && r.kind == RoadKind.Highway ? 0.28f : -0.04f;
                Color32 SideCol(Vector3 m, Vector3 rr, float side)
                {
                    if (!track || r.snowy) return sk;
                    Vector3 q = m + rr * (side * (hw + 1.2f));
                    return World.TerrainColor(q.x, q.z, World.GroundHeight(q.x, q.z), World.GroundNormal(q.x, q.z).y, 0.5f);
                }
                Vector3 mid = (a + b) * 0.5f, rm = (ra + rb).normalized;
                if (!noSkirtL[i] && !noSkirtL[i2])
                    mb.QuadW(P(a, ra, -hw - 1.6f, -1.4f), P(b, rb, -hw - 1.6f, -1.4f), P(b, rb, -hw, ed), P(a, ra, -hw, ed), SideCol(mid, rm, -1f));
                if (!noSkirtR[i] && !noSkirtR[i2])
                    mb.QuadW(P(a, ra, hw, ed), P(b, rb, hw, ed), P(b, rb, hw + 1.6f, -1.4f), P(a, ra, hw + 1.6f, -1.4f), SideCol(mid, rm, 1f));
                // a track that just stops: close its end with a skirt too
                int last = r.p.Count - 1;
                if (track && r.noSnapEnd && i2 == last && r.endTube == null)
                {
                    Vector3 f = new Vector3(r.dir[i2].x, 0, r.dir[i2].y).normalized;
                    Vector3 e0 = P(b, rb, -hw, ed), e1 = P(b, rb, hw, ed);
                    Vector3 o = f * 1.6f + new Vector3(0, -1.4f - ed, 0);
                    mb.QuadW(e0, e0 + o - rb * 1.2f, e1 + o + rb * 1.2f, e1, SideCol(b + f * 1.4f, rb, 0f));
                }
            }
            if (bridge) BridgeSegment(r, i, a, b, ra, rb, hw, piece);
            mb.glow = 0f; mb.exposure = 255;
        }

        static void BridgeSegment(Road r, int i, Vector3 a, Vector3 b, Vector3 ra, Vector3 rb, float hw, RoadPiece piece)
        {
            var mb = piece.render;
            float d = 1.1f;
            Vector3 P(Vector3 c, Vector3 rr, float off, float dy) { return c + rr * off + new Vector3(0, dy, 0); }
            // deck sides and underside
            mb.QuadW(P(a, ra, -hw, -d), P(b, rb, -hw, -d), P(b, rb, -hw, 0), P(a, ra, -hw, 0), ConcreteDark);
            mb.QuadW(P(a, ra, hw, 0), P(b, rb, hw, 0), P(b, rb, hw, -d), P(a, ra, hw, -d), ConcreteDark);
            mb.QuadW(P(a, ra, hw, -d), P(b, rb, hw, -d), P(b, rb, -hw, -d), P(a, ra, -hw, -d), ConcreteDark);
            // parapets: inner face, top, outer face (and colliders)
            float ph = 0.85f, pt = 0.35f;
            for (int side = -1; side <= 1; side += 2)
            {
                float inner = side * (hw - pt), outer = side * hw;
                Vector3 ai = P(a, ra, inner, 0), bi = P(b, rb, inner, 0), ao = P(a, ra, outer, 0), bo = P(b, rb, outer, 0);
                Vector3 up = new Vector3(0, ph, 0);
                if (side < 0)
                {
                    mb.QuadW(ai, ai + up, bi + up, bi, Concrete);
                    mb.QuadW(ao + up, bo + up, bi + up, ai + up, MathUtil.Jitter(Concrete, 0.1f, 0.8f));
                    mb.QuadW(bo, bo + up, ao + up, ao, Concrete);
                    piece.col.QuadW(ai, ai + up, bi + up, bi, Concrete);
                }
                else
                {
                    mb.QuadW(bi, bi + up, ai + up, ai, Concrete);
                    mb.QuadW(ai + up, bi + up, bo + up, ao + up, MathUtil.Jitter(Concrete, 0.1f, 0.8f));
                    mb.QuadW(ao, ao + up, bo + up, bo, Concrete);
                    piece.col.QuadW(bi, bi + up, ai + up, ai, Concrete);
                }
            }
            // piers every 18 m
            if (i % 9 == 0)
            {
                float ground = Mathf.Min(World.NaturalHeight(a.x, a.z), World.WaterLevelAt(a.x, a.z) - 0.5f + 0.5f);
                ground = Mathf.Min(ground, World.GroundHeight(a.x, a.z)) - 1.5f;
                float top = a.y - d;
                if (top - ground > 0.5f)
                {
                    var rot = Quaternion.LookRotation(new Vector3(r.dir[i].x, 0, r.dir[i].y));
                    for (int side = -1; side <= 1; side += 2)
                    {
                        Vector3 c = a + ra * (side * (hw - 1.6f)) + new Vector3(0, (top + ground) * 0.5f - a.y, 0);
                        mb.BoxRot(c, new Vector3(1.4f, top - ground, 1.4f), rot, ConcreteDark);
                        piece.boxes.Add(new ColliderBox(c, new Vector3(1.4f, top - ground, 1.4f), rot));
                    }
                    Vector3 cap = a + new Vector3(0, -d - 0.4f, 0);
                    mb.BoxRot(cap, new Vector3(hw * 2f - 1.5f, 0.8f, 1.8f), rot, Concrete, true);
                }
            }
        }

        static float Curvature(Road r, int i)
        {
            int n = r.p.Count;
            int a = r.loop ? (i - 6 + n) % n : Mathf.Max(0, i - 6), b = r.loop ? (i + 6) % n : Mathf.Min(n - 1, i + 6);
            Vector2 da = r.dir[a], db = r.dir[b];
            float cross = da.x * db.y - da.y * db.x;
            float ang = Mathf.Acos(Mathf.Clamp(Vector2.Dot(da, db), -1f, 1f)) * Mathf.Rad2Deg;
            return ang * Mathf.Sign(cross);   // + = turning left
        }

        static void Roadside(Road r, int i, RoadPiece piece, Place village)
        {
            if (r.span[i] != Span.Ground) return;
            var mb = piece.render;
            Vector3 p = r.p[i];
            Vector3 rt = Right(r.dir[i]);
            Vector3 fw = new Vector3(r.dir[i].x, 0, r.dir[i].y);
            float hw = r.halfWidth + (r.kind == RoadKind.Highway ? 0.9f : 0.3f);
            bool inVillage = village != null && Vector2.Distance(village.pos, new Vector2(p.x, p.z)) < village.radius + 20f;
            bool major = r.kind != RoadKind.Dirt;

            // guardrails where the ground drops away
            if (major && !inVillage)
            {
                for (int side = -1; side <= 1; side += 2)
                {
                    Vector3 o = p + rt * (side * (hw + 4.5f));
                    float g = World.GroundHeight(o.x, o.z);
                    if (g > p.y - 2.8f) continue;
                    int n = r.p.Count;
                    int i2 = (i + 1) % n;
                    if (!r.loop && i2 == 0) continue;
                    if (r.span[i2] != Span.Ground) continue;
                    Vector3 q = r.p[i2];
                    Vector3 rq = Right(r.dir[i2]);
                    Vector3 a0 = p + rt * (side * (hw + 0.3f)), b0 = q + rq * (side * (hw + 0.3f));
                    Vector3 lo = new Vector3(0, 0.45f, 0), hi = new Vector3(0, 0.8f, 0);
                    if (side > 0) { mb.QuadW(a0 + lo, a0 + hi, b0 + hi, b0 + lo, Rail); mb.QuadW(b0 + lo, b0 + hi, a0 + hi, a0 + lo, MathUtil.Jitter(Rail, 0.2f, 0.2f)); }
                    else { mb.QuadW(b0 + lo, b0 + hi, a0 + hi, a0 + lo, Rail); mb.QuadW(a0 + lo, a0 + hi, b0 + hi, b0 + lo, MathUtil.Jitter(Rail, 0.2f, 0.2f)); }
                    piece.col.QuadW(a0, a0 + new Vector3(0, 1.1f, 0), b0 + new Vector3(0, 1.1f, 0), b0, Rail);
                    piece.col.QuadW(b0, b0 + new Vector3(0, 1.1f, 0), a0 + new Vector3(0, 1.1f, 0), a0, Rail);
                    if (i % 2 == 0) mb.Box(a0 + new Vector3(0, 0.35f, 0) + rt * (side * 0.12f), new Vector3(0.12f, 0.9f, 0.12f), C(120, 124, 130));
                }
            }

            // delineator posts with reflectors that glint at night
            if (major && !inVillage && i % 15 == 0)
            {
                for (int side = -1; side <= 1; side += 2)
                {
                    Vector3 o = p + rt * (side * (hw + 1.0f));
                    o.y = World.GroundHeight(o.x, o.z);
                    if (o.y < p.y - 1.5f) o.y = p.y - 0.2f;
                    mb.Box(o + new Vector3(0, 0.55f, 0), new Vector3(0.11f, 1.1f, 0.11f), Post);
                    mb.glow = 0.9f;
                    mb.Box(o + new Vector3(0, 0.95f, 0) - fw * 0.06f * side, new Vector3(0.12f, 0.12f, 0.03f), side > 0 ? C(255, 120, 40) : C(255, 255, 255));
                    mb.glow = 0f;
                }
            }

            // chevron signs on the outside of sharp bends
            if (major && i % 6 == 0)
            {
                float curv = Curvature(r, i);
                if (Mathf.Abs(curv) > 32f)
                {
                    int side = curv > 0 ? 1 : -1;   // turning left -> outside is right
                    Vector3 o = p + rt * (side * (hw + 1.6f));
                    o.y = Mathf.Max(World.GroundHeight(o.x, o.z), p.y - 0.6f);
                    mb.Box(o + new Vector3(0, 0.7f, 0), new Vector3(0.1f, 1.4f, 0.1f), C(140, 140, 146));
                    var face = Quaternion.LookRotation(-fw);
                    Vector3 board = o + new Vector3(0, 1.5f, 0) - fw * 0.07f;
                    mb.Panel(board, 0.7f, 0.6f, Yellow, face);
                    mb.glow = 0.5f;
                    // chevron arrow pointing toward the turn
                    Vector3 sx = face * new Vector3(0.22f * -side, 0, 0), sy = face * new Vector3(0, 0.2f, 0);
                    Vector3 bc = board - fw * 0.01f;
                    mb.TriW(bc - sx + sy, bc + sx, bc - sx * 0.4f + sy, C(30, 30, 30));
                    mb.TriW(bc + sx, bc - sx - sy, bc - sx * 0.4f - sy, C(30, 30, 30));
                    mb.TriW(bc - sx + sy, bc + sx, bc - sx - sy, C(30, 30, 30));
                    mb.glow = 0f;
                }
            }

            // power lines along the island loop
            if (r == Roads.Main && !inVillage && i % 24 == 0)
            {
                int j = i + 24;
                if (j < r.p.Count && r.span[j] == Span.Ground && World.Weights(p.x, p.z).desert < 0.95f || (j < r.p.Count && r.span[j] == Span.Ground))
                {
                    Vector3 a = PolePos(r, i, hw), b = PolePos(r, j, hw);
                    bool inCanyon = p.x < -110f && p.z > -220f && p.z < -90f;
                    if (!inCanyon && Vector3.Distance(a, b) < 70f)
                    {
                        bool packPole = Pack.Has("power_pole");
                        if (packPole) piece.pack.Add(Pack.Make("power_pole", a + new Vector3(0, 0.15f, 0), Mathf.Atan2(r.dir[i].x, r.dir[i].y) * Mathf.Rad2Deg, 1.1f));
                        else Pole(mb, a, r.dir[i]);
                        piece.boxes.Add(new ColliderBox(a + new Vector3(0, 4.5f, 0), new Vector3(0.4f, 9f, 0.4f), Quaternion.identity));
                        Vector3 rtA = Right(r.dir[i]), rtB = Right(r.dir[j]);
                        // the pack pole's insulators sit on a 2.4 m crossarm at 9.1 m (side) and the tip (center)
                        float hs = packPole ? 9.12f : 8.6f, hc = packPole ? 9.25f : 9.2f, lat = packPole ? 0.99f : 0.9f;
                        for (int w = -1; w <= 1; w++)
                        {
                            Vector3 wa = a + new Vector3(0, w == 0 ? hc : hs, 0) + rtA * (w * lat);
                            Vector3 wb = b + new Vector3(0, w == 0 ? hc : hs, 0) + rtB * (w * lat);
                            Wire(mb, wa, wb, 1.4f);
                        }
                    }
                }
            }

            // village street lamps
            if (inVillage && major && i % 12 == 0)
            {
                int side = (i / 12) % 2 == 0 ? 1 : -1;
                Vector3 o = p + rt * (side * (hw + 1.4f));
                o.y = p.y - 0.1f;
                mb.Cylinder(o, 0.12f, 0.09f, 5.2f, 6, C(60, 64, 70));
                Vector3 head = o + new Vector3(0, 5.2f, 0) - rt * (side * 1.1f);
                mb.Beam(o + new Vector3(0, 5.1f, 0), head, 0.1f, C(60, 64, 70));
                mb.Box(head + new Vector3(0, -0.1f, 0), new Vector3(0.6f, 0.2f, 0.35f), C(50, 52, 58));
                mb.glow = 1f;
                mb.Box(head + new Vector3(0, -0.24f, 0), new Vector3(0.45f, 0.06f, 0.25f), C(255, 226, 170));
                mb.glow = 0f;
                piece.lights.Add(new LightSpot { pos = head + new Vector3(0, -0.4f, 0), color = C(255, 210, 150), haloSize = 2.2f, range = 14f, intensity = 1.2f });
                piece.boxes.Add(new ColliderBox(o + new Vector3(0, 2.5f, 0), new Vector3(0.3f, 5f, 0.3f), Quaternion.identity));
            }
        }

        static Vector3 PolePos(Road r, int i, float hw)
        {
            Vector3 o = r.p[i] + Right(r.dir[i]) * (hw + 4.5f);
            o.y = World.GroundHeight(o.x, o.z) - 0.2f;
            return o;
        }

        static void Pole(MeshBuilder mb, Vector3 b, Vector2 dir)
        {
            Color32 wood = C(110, 88, 66);
            mb.Cylinder(b, 0.17f, 0.13f, 9.6f, 6, wood);
            Vector3 rt = Right(dir);
            mb.Beam(b + new Vector3(0, 8.6f, 0) - rt * 1.2f, b + new Vector3(0, 8.6f, 0) + rt * 1.2f, 0.14f, wood);
            for (int w = -1; w <= 1; w++)
            {
                Vector3 ins = b + new Vector3(0, w == 0 ? 9.6f : 8.7f, 0) + rt * (w * 0.9f);
                mb.Cylinder(ins, 0.06f, 0.05f, 0.18f, 4, C(90, 150, 110));
            }
        }

        static void Wire(MeshBuilder mb, Vector3 a, Vector3 b, float sag)
        {
            const int segs = 8;
            Color32 c = C(40, 40, 44);
            Vector3 prev = a;
            Vector3 dir = (b - a); dir.y = 0; dir = dir.normalized;
            Vector3 side = new Vector3(dir.z, 0, -dir.x) * 0.025f;
            for (int k = 1; k <= segs; k++)
            {
                float t = k / (float)segs;
                Vector3 p = Vector3.Lerp(a, b, t) - new Vector3(0, sag * 4f * t * (1f - t), 0);
                Vector3 up = new Vector3(0, 0.03f, 0);
                mb.QuadW(prev - up, prev + up, p + up, p - up, c);
                mb.QuadW(p - up, p + up, prev + up, prev - up, c);
                prev = p;
            }
        }
    }
}
