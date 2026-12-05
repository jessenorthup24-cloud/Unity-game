using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>
    /// The railway: a raised ballast bed with sleepers and two steel rails, steel-girder bridges on
    /// concrete piers where it crosses low ground, and the station platform at Juniper Junction.
    /// r.p.y is the ground the bed sits on; the rail tops are RailTop above it.
    /// </summary>
    public static class RailMesher
    {
        public const float BedTop = 0.35f, RailTop = 0.62f, Gauge = 1.44f;
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
        static readonly Color32 Ballast = C(128, 120, 110), BallastSide = C(112, 104, 96), Sleeper = C(96, 70, 52);
        static readonly Color32 Steel = C(150, 152, 158), SteelDark = C(70, 72, 78), Girder = C(120, 62, 48), Pier = C(168, 166, 160);

        static Vector3 Right(Vector2 d) { return new Vector3(d.y, 0f, -d.x); }
        static Vector3 P(Vector3 a, Vector3 r, float lat, float dy) { return a + r * lat + new Vector3(0, dy, 0); }

        public static List<RoadPiece> Build(Road r)
        {
            var pieces = new List<RoadPiece>();
            int n = r.p.Count;
            const int perPiece = 90;
            float sleeperAcc = 0f;
            for (int start = 0; start < n; start += perPiece)
            {
                var piece = new RoadPiece { name = r.name + " " + (start / perPiece) };
                int end = Mathf.Min(n, start + perPiece);
                Vector3 sum = Vector3.zero;
                for (int i = start; i < end; i++)
                {
                    int i2 = (i + 1) % n;
                    sum += r.p[i];
                    Segment(r, i, i2, piece, ref sleeperAcc);
                }
                piece.center = sum / Mathf.Max(1, end - start);
                pieces.Add(piece);
            }
            return pieces;
        }

        static void Segment(Road r, int i, int i2, RoadPiece piece, ref float sleeperAcc)
        {
            var mb = piece.render;
            Vector3 a = r.p[i], b = r.p[i2];
            Vector3 ra = Right(r.dir[i]), rb = Right(r.dir[i2]);
            bool bridge = r.span[i] == Span.Bridge || r.span[i2] == Span.Bridge;
            if (!bridge)
            {
                // ballast bed: flat top, sloped shoulders down to the ground
                mb.QuadW(P(a, ra, -1.7f, BedTop), P(b, rb, -1.7f, BedTop), P(b, rb, 1.7f, BedTop), P(a, ra, 1.7f, BedTop), Ballast);
                mb.QuadW(P(a, ra, -2.8f, -0.15f), P(b, rb, -2.8f, -0.15f), P(b, rb, -1.7f, BedTop), P(a, ra, -1.7f, BedTop), BallastSide);
                mb.QuadW(P(a, ra, 1.7f, BedTop), P(b, rb, 1.7f, BedTop), P(b, rb, 2.8f, -0.15f), P(a, ra, 2.8f, -0.15f), BallastSide);
                piece.col.QuadW(P(a, ra, -1.7f, BedTop), P(b, rb, -1.7f, BedTop), P(b, rb, 1.7f, BedTop), P(a, ra, 1.7f, BedTop), Ballast);
                piece.col.QuadW(P(a, ra, -2.8f, -0.15f), P(b, rb, -2.8f, -0.15f), P(b, rb, -1.7f, BedTop), P(a, ra, -1.7f, BedTop), Ballast);
                piece.col.QuadW(P(a, ra, 1.7f, BedTop), P(b, rb, 1.7f, BedTop), P(b, rb, 2.8f, -0.15f), P(a, ra, 2.8f, -0.15f), Ballast);
            }
            else
            {
                // deck with girders and a walkway rail on each side
                mb.QuadW(P(a, ra, -2.2f, BedTop), P(b, rb, -2.2f, BedTop), P(b, rb, 2.2f, BedTop), P(a, ra, 2.2f, BedTop), Ballast);
                piece.col.QuadW(P(a, ra, -2.2f, BedTop), P(b, rb, -2.2f, BedTop), P(b, rb, 2.2f, BedTop), P(a, ra, 2.2f, BedTop), Ballast);
                for (int s = -1; s <= 1; s += 2)
                {
                    mb.QuadW(P(a, ra, s * 2.2f, BedTop), P(b, rb, s * 2.2f, BedTop), P(b, rb, s * 2.2f, -1.3f), P(a, ra, s * 2.2f, -1.3f), Girder);
                    mb.QuadW(P(b, rb, s * 2.2f, BedTop), P(a, ra, s * 2.2f, BedTop), P(a, ra, s * 2.2f, -1.3f), P(b, rb, s * 2.2f, -1.3f), Girder);
                    mb.Beam(P(a, ra, s * 2.1f, BedTop + 1.0f), P(b, rb, s * 2.1f, BedTop + 1.0f), 0.07f, SteelDark);
                }
                mb.QuadW(P(b, rb, -2.2f, -1.3f), P(a, ra, -2.2f, -1.3f), P(a, ra, 2.2f, -1.3f), P(b, rb, 2.2f, -1.3f), Girder);
                if (i % 7 == 0)
                {
                    float g = World.GroundHeight(a.x, a.z);
                    if (a.y - g > 1.2f)
                    {
                        float h = a.y - 1.3f - (g - 1f);
                        mb.Box(new Vector3(a.x, g - 1f + h * 0.5f, a.z), new Vector3(1.6f, h, 1.6f), Pier, Pier, Pier);
                        piece.boxes.Add(new ColliderBox(new Vector3(a.x, g - 1f + h * 0.5f, a.z), new Vector3(1.6f, h, 1.6f), Quaternion.identity));
                    }
                    for (int s = -1; s <= 1; s += 2) mb.Box(P(a, ra, s * 2.1f, BedTop + 0.5f), new Vector3(0.1f, 1.0f, 0.1f), SteelDark);
                }
            }
            // sleepers every 0.75 m along the track
            float len = Vector3.Distance(a, b);
            Vector3 fwd = (b - a).normalized;
            var rot = Quaternion.LookRotation(fwd == Vector3.zero ? Vector3.forward : fwd);
            while (sleeperAcc < len)
            {
                float t = sleeperAcc / Mathf.Max(len, 1e-3f);
                Vector3 c = Vector3.Lerp(a, b, t);
                mb.BoxRot(c + new Vector3(0, BedTop + 0.06f, 0), new Vector3(2.5f, 0.12f, 0.24f), rot, Sleeper);
                sleeperAcc += 0.75f;
            }
            sleeperAcc -= len;
            // rails: a head and a web, continuous along the samples
            for (int s = -1; s <= 1; s += 2)
            {
                Vector3 pa = P(a, ra, s * Gauge * 0.5f, RailTop - 0.08f), pb = P(b, rb, s * Gauge * 0.5f, RailTop - 0.08f);
                mb.Beam(pa, pb, 0.11f, Steel);
            }
        }

        /// <summary>Platform, depot and lamps beside the track nearest Juniper Junction.</summary>
        public static Structure Station(Road r)
        {
            var village = Places.Get(PlaceKind.Village);
            int best = 0; float bd = float.MaxValue;
            for (int i = 0; i < r.p.Count; i++)
            {
                if (r.span[i] != Span.Ground) continue;
                float d = Vector2.Distance(new Vector2(r.p[i].x, r.p[i].z), village.pos);
                if (d < bd) { bd = d; best = i; }
            }
            StationIndex = best;
            var st = new Structure("Juniper Junction Station");
            var mb = st.mb;
            Vector3 c = r.p[best];
            Vector3 rt = Right(r.dir[best]);
            // platform on the side facing town
            float side = Vector2.Dot(new Vector2(rt.x, rt.z), (village.pos - new Vector2(c.x, c.z)).normalized) > 0f ? 1f : -1f;
            for (int k = -9; k < 9; k++)
            {
                int j = (best + k + r.p.Count) % r.p.Count;
                int j2 = (j + 1) % r.p.Count;
                Vector3 a = r.p[j], b = r.p[j2];
                Vector3 ra = Right(r.dir[j]), rb = Right(r.dir[j2]);
                float h = RailTop + 0.35f;
                mb.QuadW(P(a, ra, side > 0 ? 2.2f : -5.5f, h), P(b, rb, side > 0 ? 2.2f : -5.5f, h), P(b, rb, side > 0 ? 5.5f : -2.2f, h), P(a, ra, side > 0 ? 5.5f : -2.2f, h), C(196, 190, 178));
                st.col.QuadW(P(a, ra, side > 0 ? 2.2f : -5.5f, h), P(b, rb, side > 0 ? 2.2f : -5.5f, h), P(b, rb, side > 0 ? 5.5f : -2.2f, h), P(a, ra, side > 0 ? 5.5f : -2.2f, h), C(196, 190, 178));
                // platform edge stripe and front face
                mb.QuadW(P(a, ra, side * 2.2f, h + 0.005f), P(b, rb, side * 2.2f, h + 0.005f), P(b, rb, side * 2.55f, h + 0.005f), P(a, ra, side * 2.55f, h + 0.005f), C(240, 200, 60));
                if (side > 0) mb.QuadW(P(b, rb, 2.2f, h), P(a, ra, 2.2f, h), P(a, ra, 2.2f, -0.2f), P(b, rb, 2.2f, -0.2f), C(150, 146, 140));
                else mb.QuadW(P(a, ra, -2.2f, h), P(b, rb, -2.2f, h), P(b, rb, -2.2f, -0.2f), P(a, ra, -2.2f, -0.2f), C(150, 146, 140));
            }
            st.boxes.Add(new ColliderBox(c + rt * (side * 3.85f) + new Vector3(0, (RailTop + 0.35f) * 0.5f, 0), new Vector3(3.3f, RailTop + 0.35f, 36f), Quaternion.LookRotation(new Vector3(r.dir[best].x, 0, r.dir[best].y))));
            float yawAlong = Mathf.Atan2(r.dir[best].x, r.dir[best].y) * Mathf.Rad2Deg;
            float yawToTrack = Mathf.Atan2(-rt.x * side, -rt.z * side) * Mathf.Rad2Deg;
            // depot facing the track, benches and lamps on the platform
            Vector3 depot = c + rt * (side * 11f); depot.y = World.GroundHeight(depot.x, depot.z);
            st.Item("general_store", depot - new Vector3(0, 0.1f, 0), yawToTrack, 1.15f, 2);
            for (int k = -1; k <= 1; k += 2)
            {
                Vector3 bench = c + rt * (side * 4.6f) + new Vector3(r.dir[best].x, 0, r.dir[best].y) * (k * 6f);
                bench.y = c.y + RailTop + 0.35f;
                st.Item("log_bench", bench, yawAlong, 1f, 0);
                Vector3 lamp = c + rt * (side * 5.1f) + new Vector3(r.dir[best].x, 0, r.dir[best].y) * (k * 12f);
                lamp.y = c.y + RailTop + 0.35f;
                st.Item("street_light", lamp, yawToTrack + 180f, 0.8f, 1);
                st.lights.Add(new LightSpot { pos = lamp + new Vector3(0, 5.6f, 0) - rt * (side * 1.2f), color = C(255, 214, 160), haloSize = 2f, range = 12f });
            }
            st.lights.Add(new LightSpot { pos = depot + new Vector3(0, 3.2f, 0) - rt * (side * 4f), haloSize = 1.6f, range = 10f });
            return st;
        }

        public static int StationIndex = -1;
    }
}
