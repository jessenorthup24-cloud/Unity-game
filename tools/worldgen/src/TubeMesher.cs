using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>Builds tunnel/cave interiors, rock shells, portal facades and interior dressing.</summary>
    public static class TubeMesher
    {
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }

        public static Structure Build(Tube t)
        {
            var st = new Structure(t.name);
            st.origin = t.path[t.path.Count / 2];
            int rings = t.path.Count;
            var prof = new List<Vector2[]>();
            for (int i = 0; i < rings; i++) prof.Add(Profile(t, i, false));

            var mb = st.mb;
            var col = st.col;
            // exposure & lamp light per ring
            var expo = new float[rings];
            var lampL = new float[rings];
            for (int i = 0; i < rings; i++)
            {
                float s = t.along[i];
                float depth = Mathf.Min(t.openStart ? s : 999f, t.openEnd ? t.length - s : 999f);
                expo[i] = Mathf.Lerp(1f, t.style == TubeStyle.Ice ? 0.3f : 0.06f, MathUtil.Smoothstep(0f, 24f, depth));
                if (t.style == TubeStyle.Road)
                {
                    float m = Mathf.Repeat(s, 14f);
                    lampL[i] = Mathf.Exp(-Mathf.Pow((m - 7f) / 3.2f, 2f));
                }
            }

            for (int i = 0; i < rings - 1; i++)
            {
                Vector3[] A = Ring(t, i, prof[i]), B = Ring(t, i + 1, prof[i + 1]);
                Vector3 axis = t.path[i] + new Vector3(0, t.ceil[i] * 0.45f, 0);
                int K = A.Length;
                for (int k = 0; k < K - 1; k++)
                {
                    float vfrac = prof[i][k].y / Mathf.Max(1f, t.ceil[i]);
                    Color32 c = WallColor(t, i, k, vfrac);
                    mb.exposure = (byte)(expo[i] * 255f);
                    mb.glow = 1f + BaseGlow(t) + lampL[i] * (t.style == TubeStyle.Road ? 0.32f : 0f);
                    // inner surface faces the axis
                    TriIn(mb, A[k], B[k], B[k + 1], axis, c);
                    TriIn(mb, A[k], B[k + 1], A[k + 1], axis, c);
                    TriIn(col, A[k], B[k], B[k + 1], axis, c);
                    TriIn(col, A[k], B[k + 1], A[k + 1], axis, c);
                }
                // floor
                Color32 fc = FloorColor(t, i);
                mb.glow = 1f + BaseGlow(t) * 0.6f + lampL[i] * (t.style == TubeStyle.Road ? 0.25f : 0f);
                float fdy = t.style == TubeStyle.Road ? -0.06f : 0f;
                Vector3 fa0 = A[0] + new Vector3(0, fdy, 0), fa1 = A[K - 1] + new Vector3(0, fdy, 0), fb0 = B[0] + new Vector3(0, fdy, 0), fb1 = B[K - 1] + new Vector3(0, fdy, 0);
                TriUp(mb, fa0, fb0, fb1, fc); TriUp(mb, fa0, fb1, fa1, fc);
                TriUp(col, fa0, fb0, fb1, fc); TriUp(col, fa0, fb1, fa1, fc);

                // outer rock shell (seen through gaps in the hillside)
                Vector3[] OA = Ring(t, i, Profile(t, i, true)), OB = Ring(t, i + 1, Profile(t, i + 1, true));
                mb.exposure = 255; mb.glow = 0f;
                Color32 rock = t.style == TubeStyle.Ice ? C(214, 226, 238) : t.style == TubeStyle.Crystal || t.style == TubeStyle.Mine ? C(190, 112, 76) : C(128, 124, 118);
                for (int k = 0; k < OA.Length - 1; k++)
                {
                    Color32 rc = MathUtil.Jitter(rock, 0.1f, Noise.Hash(i, k, 77));
                    mb.TriOut(OA[k], OB[k], OB[k + 1], axis, rc, true);
                    mb.TriOut(OA[k], OB[k + 1], OA[k + 1], axis, rc, true);
                    col.TriOut(OA[k], OB[k], OB[k + 1], axis, rc, true);
                    col.TriOut(OA[k], OB[k + 1], OA[k + 1], axis, rc, true);
                }
            }
            mb.exposure = 255; mb.glow = 0f;

            if (t.openStart) Facade(st, t, 0, true, prof[0]); else Cap(st, t, 0, true, prof[0], expo[0]);
            if (t.openEnd) Facade(st, t, rings - 1, false, prof[rings - 1]); else Cap(st, t, rings - 1, false, prof[rings - 1], expo[rings - 1]);

            switch (t.style)
            {
                case TubeStyle.Road: DressRoad(st, t, prof); break;
                case TubeStyle.Crystal: DressCrystal(st, t, prof); break;
                case TubeStyle.Mine: DressMine(st, t, prof); break;
                case TubeStyle.Ice: DressIce(st, t, prof); break;
            }
            mb.exposure = 255; mb.glow = 0f;
            return st;
        }

        static float BaseGlow(Tube t)
        {
            switch (t.style)
            {
                case TubeStyle.Road: return 0.12f;
                case TubeStyle.Crystal: return 0.22f;
                case TubeStyle.Mine: return 0.06f;
                default: return 0.32f;
            }
        }

        static Color32 WallColor(Tube t, int i, int k, float vfrac)
        {
            float h = Noise.Hash(i, k, 31);
            switch (t.style)
            {
                case TubeStyle.Road:
                    if (vfrac < 0.16f) return C(92, 94, 98);
                    if (vfrac < 0.55f) return MathUtil.Jitter(C(214, 210, 198), 0.03f, h);
                    return MathUtil.Jitter(C(150, 150, 150), 0.04f, h);
                case TubeStyle.Crystal: return MathUtil.Jitter(MathUtil.Mix(C(112, 92, 120), C(150, 96, 84), Noise.Hash(i / 3, k, 2)), 0.12f, h);
                case TubeStyle.Mine: return MathUtil.Jitter(MathUtil.Mix(C(128, 96, 66), C(150, 110, 76), Noise.Hash(i / 2, k, 3)), 0.1f, h);
                default: return MathUtil.Jitter(MathUtil.Mix(C(150, 206, 240), C(214, 238, 250), Noise.Hash(i / 2, k, 4)), 0.06f, h);
            }
        }

        static Color32 FloorColor(Tube t, int i)
        {
            float h = Noise.Hash(i, 5, 9);
            switch (t.style)
            {
                case TubeStyle.Road: return C(70, 72, 76);
                case TubeStyle.Crystal: return MathUtil.Jitter(C(120, 104, 98), 0.1f, h);
                case TubeStyle.Mine: return MathUtil.Jitter(C(112, 88, 64), 0.1f, h);
                default: return MathUtil.Jitter(C(200, 230, 248), 0.05f, h);
            }
        }

        /// <summary>Cross-section points (lateral u, height v), from the right floor corner over the top to the left floor corner.</summary>
        public static Vector2[] Profile(Tube t, int i, bool outer)
        {
            float hw = t.halfW[i], c = t.ceil[i];
            float sh = outer ? t.shell : 0f;
            var pts = new List<Vector2>();
            switch (t.style)
            {
                case TubeStyle.Road:
                    {
                        float r = hw + sh, spring = Mathf.Max(1.2f, c - hw);
                        pts.Add(new Vector2(r, outer ? -2.5f : 0f));
                        pts.Add(new Vector2(r, spring));
                        int M = 10;
                        for (int j = 1; j < M; j++)
                        {
                            float a = j / (float)M * Mathf.PI;
                            pts.Add(new Vector2(Mathf.Cos(a) * r, spring + Mathf.Sin(a) * (c - spring + sh)));
                        }
                        pts.Add(new Vector2(-r, spring));
                        pts.Add(new Vector2(-r, outer ? -2.5f : 0f));
                        break;
                    }
                case TubeStyle.Mine:
                    {
                        float r = hw + sh, wallH = c * 0.62f;
                        pts.Add(new Vector2(r, outer ? -2.5f : 0f));
                        pts.Add(new Vector2(r * 1.02f, wallH));
                        for (int j = 1; j < 6; j++)
                        {
                            float a = j / 6f * Mathf.PI;
                            pts.Add(new Vector2(Mathf.Cos(a) * r, wallH + Mathf.Sin(a) * (c - wallH + sh)));
                        }
                        pts.Add(new Vector2(-r * 1.02f, wallH));
                        pts.Add(new Vector2(-r, outer ? -2.5f : 0f));
                        break;
                    }
                default:
                    {
                        int M = 12;
                        pts.Add(new Vector2(hw + sh, outer ? -2.5f : 0f));
                        for (int j = 1; j < M; j++)
                        {
                            float a = -0.05f + j / (float)M * (Mathf.PI + 0.1f);
                            float jit = 1f + (Noise.Hash(i / 2, j, t.name.Length) - 0.5f) * (outer ? 0.1f : 0.22f);
                            float u = Mathf.Cos(a) * (hw + sh) * jit;
                            float v = Mathf.Max(0.3f, Mathf.Sin(a) * (c + sh) * jit);
                            pts.Add(new Vector2(u, v));
                        }
                        pts.Add(new Vector2(-hw - sh, outer ? -2.5f : 0f));
                        break;
                    }
            }
            return pts.ToArray();
        }

        static Vector3 RightAt(Tube t, int i) { var d = t.dir[i]; return new Vector3(d.y, 0, -d.x); }

        static Vector3[] Ring(Tube t, int i, Vector2[] prof)
        {
            var o = new Vector3[prof.Length];
            Vector3 r = RightAt(t, i);
            for (int k = 0; k < prof.Length; k++) o[k] = t.path[i] + r * prof[k].x + new Vector3(0, prof[k].y, 0);
            return o;
        }

        static void TriIn(MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c, Vector3 axis, Color32 col)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (Vector3.Dot(n, axis - (a + b + c) / 3f) < 0f) mb.TriW(a, c, b, col); else mb.TriW(a, b, c, col);
        }

        static void TriUp(MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c, Color32 col)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (n.y < 0f) mb.TriW(a, c, b, col); else mb.TriW(a, b, c, col);
        }

        static void Cap(Structure st, Tube t, int i, bool start, Vector2[] prof, float expo)
        {
            Vector3[] R = Ring(t, i, prof);
            Vector3 center = t.path[i] + new Vector3(0, t.ceil[i] * 0.4f, 0);
            Vector3 inward = start ? new Vector3(t.dir[i].x, 0, t.dir[i].y) : -new Vector3(t.dir[i].x, 0, t.dir[i].y);
            Vector3 viewer = center + inward * 5f;
            st.mb.exposure = (byte)(expo * 255f);
            st.mb.glow = 1f + BaseGlow(t);
            for (int k = 0; k < R.Length - 1; k++)
            {
                Color32 c = WallColor(t, i, k, 0.5f);
                TriIn(st.mb, center, R[k], R[k + 1], viewer, c);
                TriIn(st.col, center, R[k], R[k + 1], viewer, c);
            }
            TriIn(st.mb, center, R[R.Length - 1], R[0], viewer, WallColor(t, i, 0, 0.1f));
            st.mb.exposure = 255; st.mb.glow = 0f;
        }

        /// <summary>Portal: a wall with an opening matching the tube profile; concrete for road tunnels, rock for caves.</summary>
        static void Facade(Structure st, Tube t, int i, bool start, Vector2[] prof)
        {
            var mb = st.mb;
            Vector3 P = t.path[i];
            Vector3 inward = start ? new Vector3(t.dir[i].x, 0, t.dir[i].y) : -new Vector3(t.dir[i].x, 0, t.dir[i].y);
            Vector3 right = RightAt(t, i);
            float W = Tubes.FacadeHalfWidth(t, i), H = Tubes.FacadeTop(t, i), vb = -2.5f;
            float lip = 0.7f, depth = 2.6f;
            bool rocky = t.style != TubeStyle.Road;
            Color32 face = t.style == TubeStyle.Road ? C(176, 172, 164) : t.style == TubeStyle.Ice ? C(206, 222, 236) : C(186, 110, 74);
            Color32 trim = t.style == TubeStyle.Road ? C(132, 128, 122) : MathUtil.Jitter(face, 0.15f, 0.2f);
            float cy = t.ceil[i] * 0.35f;
            Vector3 front = P - inward * lip;
            Vector3 W3(Vector2 uv, float s) { return P + right * uv.x + new Vector3(0, uv.y, 0) + inward * s; }
            float Jit(Vector2 uv) { return rocky ? (Noise.Hash(Mathf.RoundToInt(uv.x * 3f), Mathf.RoundToInt(uv.y * 3f), 8) - 0.5f) * 1.6f : 0f; }

            // outer boundary points via rays from the opening's center
            int K = prof.Length;
            var O = new Vector2[K];
            var edge = new int[K];
            for (int k = 0; k < K; k++)
            {
                Vector2 d = prof[k] - new Vector2(0, cy);
                float tt = float.MaxValue; int e = 0;
                if (d.x > 1e-4f) { float q = W / d.x; if (q < tt) { tt = q; e = 0; } }
                if (d.x < -1e-4f) { float q = -W / d.x; if (q < tt) { tt = q; e = 2; } }
                if (d.y > 1e-4f) { float q = (H - cy) / d.y; if (q < tt) { tt = q; e = 1; } }
                if (d.y < -1e-4f) { float q = (vb - cy) / d.y; if (q < tt) { tt = q; e = 3; } }
                O[k] = new Vector2(0, cy) + d * tt;
                edge[k] = e;
            }
            Vector2 Corner(int e0, int e1)
            {
                if ((e0 == 3 && e1 == 0) || (e0 == 0 && e1 == 3)) return new Vector2(W, vb);
                if ((e0 == 0 && e1 == 1) || (e0 == 1 && e1 == 0)) return new Vector2(W, H);
                if ((e0 == 1 && e1 == 2) || (e0 == 2 && e1 == 1)) return new Vector2(-W, H);
                return new Vector2(-W, vb);
            }
            Vector3 viewer = front - inward * 10f + new Vector3(0, H * 0.5f, 0);
            for (int k = 0; k < K - 1; k++)
            {
                Vector3 q0 = W3(prof[k], -lip), q1 = W3(prof[k + 1], -lip);
                Vector3 o0 = W3(O[k], -lip + Jit(O[k])), o1 = W3(O[k + 1], -lip + Jit(O[k + 1]));
                Color32 c = MathUtil.Jitter(face, rocky ? 0.12f : 0.03f, Noise.Hash(k, i, 3));
                FaceTo(mb, st.col, q0, o0, o1, viewer, c);
                FaceTo(mb, st.col, q0, o1, q1, viewer, c);
                if (edge[k] != edge[k + 1])
                {
                    Vector3 cc = W3(Corner(edge[k], edge[k + 1]), -lip);
                    FaceTo(mb, st.col, o0, cc, o1, viewer, c);
                }
                // opening lip (inside surface between facade front and tube start)
                Vector3 axis = P + new Vector3(0, t.ceil[i] * 0.45f, 0);
                TriIn(mb, q0, W3(prof[k], 0.02f), W3(prof[k + 1], 0.02f), axis, trim);
                TriIn(mb, q0, W3(prof[k + 1], 0.02f), q1, axis, trim);
            }
            // fill under-floor gap at the outer bottom corners
            FaceTo(mb, st.col, W3(prof[0], -lip), W3(O[0], -lip), W3(new Vector2(W, vb), -lip), viewer, face);
            FaceTo(mb, st.col, W3(prof[K - 1], -lip), W3(new Vector2(-W, vb), -lip), W3(O[K - 1], -lip), viewer, face);
            // top and sides with depth
            Vector3 tl = W3(new Vector2(-W, H), -lip), tr = W3(new Vector2(W, H), -lip);
            Vector3 tlb = W3(new Vector2(-W, H), depth), trb = W3(new Vector2(W, H), depth);
            Vector3 up = new Vector3(0, 1, 0);
            FaceToDir(mb, tl, tlb, trb, up, trim); FaceToDir(mb, tl, trb, tr, up, trim);
            Vector3 bl = W3(new Vector2(-W, vb), -lip), br = W3(new Vector2(W, vb), -lip), blb = W3(new Vector2(-W, vb), depth), brb = W3(new Vector2(W, vb), depth);
            FaceToDir(mb, br, brb, trb, right, trim); FaceToDir(mb, br, trb, tr, right, trim);
            FaceToDir(mb, bl, tl, tlb, -right, trim); FaceToDir(mb, bl, tlb, blb, -right, trim);

            if (!rocky)
            {
                // cornice band and a name plaque
                Vector3 cb = front + new Vector3(0, H - 0.5f, 0) - inward * 0.25f;
                var rot = Quaternion.LookRotation(inward);
                mb.BoxRot(cb, new Vector3(W * 2f + 0.6f, 1.0f, 0.8f), rot, C(150, 146, 140), true);
                mb.Panel(front + new Vector3(0, t.ceil[i] + 1.6f, 0) - inward * 0.05f, 6f, 1.1f, C(40, 70, 120), Quaternion.LookRotation(inward));
                // amber hazard stripes framing the opening
                mb.glow = 0.6f;
                mb.Panel(front + right * (t.halfW[i] + 0.6f) + new Vector3(0, 1.2f, 0) - inward * 0.04f, 0.5f, 2.4f, C(250, 196, 40), Quaternion.LookRotation(inward));
                mb.Panel(front - right * (t.halfW[i] + 0.6f) + new Vector3(0, 1.2f, 0) - inward * 0.04f, 0.5f, 2.4f, C(250, 196, 40), Quaternion.LookRotation(inward));
                mb.glow = 0f;
            }
            else
            {
                // boulders heaped around the cave mouth
                var rng = new Rng(i * 31 + t.name.Length * 7 + (start ? 1 : 2));
                Color32 rc = t.style == TubeStyle.Ice ? C(196, 214, 230) : C(176, 104, 72);
                for (int b = 0; b < 9; b++)
                {
                    float side = b % 2 == 0 ? 1f : -1f;
                    float u = side * (t.halfW[i] + 2f + rng.Value() * (W - t.halfW[i] - 1f));
                    float v = rng.Value() * H * 0.8f;
                    Vector3 c = W3(new Vector2(u, v), -lip - 0.5f - rng.Value() * 1.5f);
                    float s = 1.5f + rng.Value() * 2.5f;
                    mb.Blob(c, new Vector3(s * 1.2f, s, s), rc, rng, 0.35f, MathUtil.Jitter(rc, 0.2f, 0.8f));
                }
                if (t.style == TubeStyle.Mine)
                {
                    // timber portal frame
                    Color32 wood = C(110, 80, 52);
                    var rot = Quaternion.LookRotation(inward);
                    float hw = t.halfW[i], c = t.ceil[i];
                    mb.BoxRot(front + right * (hw - 0.2f) + new Vector3(0, c * 0.5f, 0), new Vector3(0.45f, c, 0.45f), rot, wood, true);
                    mb.BoxRot(front - right * (hw - 0.2f) + new Vector3(0, c * 0.5f, 0), new Vector3(0.45f, c, 0.45f), rot, wood, true);
                    mb.BoxRot(front + new Vector3(0, c - 0.1f, 0), new Vector3(hw * 2f + 0.8f, 0.5f, 0.5f), rot, wood, true);
                    mb.Panel(front + new Vector3(0, c + 0.7f, 0) - inward * 0.3f, 3.2f, 0.8f, C(150, 112, 70), rot);
                }
            }
        }

        static void FaceTo(MeshBuilder mb, MeshBuilder col, Vector3 a, Vector3 b, Vector3 c, Vector3 viewer, Color32 color)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (Vector3.Dot(n, viewer - (a + b + c) / 3f) < 0f) { mb.TriW(a, c, b, color); col.TriW(a, c, b, color); }
            else { mb.TriW(a, b, c, color); col.TriW(a, b, c, color); }
        }

        static void FaceToDir(MeshBuilder mb, Vector3 a, Vector3 b, Vector3 c, Vector3 dir, Color32 color)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (Vector3.Dot(n, dir) < 0f) mb.TriW(a, c, b, color); else mb.TriW(a, b, c, color);
        }

        // ------------------------------------------------------------------------------- interiors
        static void DressRoad(Structure st, Tube t, List<Vector2[]> prof)
        {
            var mb = st.mb;
            for (int i = 3; i < t.path.Count - 3; i += 7)
            {
                Vector3 r = RightAt(t, i);
                Vector3 f = new Vector3(t.dir[i].x, 0, t.dir[i].y);
                float hw = t.halfW[i], c = t.ceil[i];
                var rot = Quaternion.LookRotation(f);
                for (int side = -1; side <= 1; side += 2)
                {
                    float u = hw * 0.55f, spring = Mathf.Max(1.2f, c - hw);
                    float archY = spring + Mathf.Sqrt(Mathf.Max(0f, 1f - (u / hw) * (u / hw))) * (c - spring);
                    Vector3 lamp = t.path[i] + r * (side * u) + new Vector3(0, archY - 0.45f, 0);
                    mb.exposure = 30;
                    mb.BoxRot(lamp + new Vector3(0, 0.15f, 0), new Vector3(0.5f, 0.2f, 1.6f), rot, C(70, 72, 76), true);
                    mb.glow = 2.6f;
                    mb.BoxRot(lamp, new Vector3(0.36f, 0.08f, 1.4f), rot, C(255, 196, 120), true);
                    mb.glow = 0f; mb.exposure = 255;
                    if (i % 14 == 3) st.lights.Add(new LightSpot { pos = lamp - new Vector3(0, 0.15f, 0), color = C(255, 180, 110), haloSize = 2.4f, nightOnly = false });
                }
                // emergency recess markers on the walls
                if (i % 35 == 3)
                {
                    mb.exposure = 30; mb.glow = 1.8f;
                    mb.BoxRot(t.path[i] + r * (hw - 0.05f) + new Vector3(0, 1.4f, 0), new Vector3(0.1f, 0.5f, 0.5f), rot, C(40, 200, 90), true);
                    mb.glow = 0f; mb.exposure = 255;
                }
            }
            // sidewalks (raised curbs) that double as collision
            for (int i = 0; i < t.path.Count - 1; i++)
            {
                Vector3 r0 = RightAt(t, i), r1 = RightAt(t, i + 1);
                float w0 = t.halfW[i], w1 = t.halfW[i + 1];
                for (int side = -1; side <= 1; side += 2)
                {
                    Vector3 a0 = t.path[i] + r0 * (side * (w0 - 1.15f)), a1 = t.path[i + 1] + r1 * (side * (w1 - 1.15f));
                    Vector3 b0 = t.path[i] + r0 * (side * w0), b1 = t.path[i + 1] + r1 * (side * w1);
                    Vector3 up = new Vector3(0, 0.22f, 0);
                    mb.exposure = 40; mb.glow = 1.12f;
                    Color32 cc = C(150, 148, 142);
                    TriUp(mb, a0 + up, a1 + up, b1 + up, cc); TriUp(mb, a0 + up, b1 + up, b0 + up, cc);
                    Vector3 axis = t.path[i] + new Vector3(0, 0.1f, 0);
                    TriIn(mb, a0, a1, a1 + up, axis, C(120, 118, 114)); TriIn(mb, a0, a1 + up, a0 + up, axis, C(120, 118, 114));
                    TriIn(st.col, a0, a1, a1 + up * 3f, axis, cc); TriIn(st.col, a0, a1 + up * 3f, a0 + up * 3f, axis, cc);
                }
            }
            st.mb.exposure = 255; st.mb.glow = 0f;
        }

        static void DressCrystal(Structure st, Tube t, List<Vector2[]> prof)
        {
            var rng = new Rng(4242);
            var mb = st.mb;
            Color32[] cc = { C(196, 120, 255), C(110, 230, 255), C(255, 130, 220), C(150, 255, 210) };
            int lights = 0;
            for (int i = 2; i < t.path.Count - 2; i += 2)
            {
                if (!rng.Chance(0.6f)) continue;
                Vector3 r = RightAt(t, i);
                var pr = prof[i];
                int k = rng.Range(1, pr.Length - 1);
                Vector3 basePt = t.path[i] + r * pr[k].x * 0.96f + new Vector3(0, pr[k].y * 0.96f, 0);
                Vector3 axis = t.path[i] + new Vector3(0, t.ceil[i] * 0.4f, 0);
                Vector3 inward = (axis - basePt).normalized;
                Color32 col = rng.Pick(cc);
                int count = rng.Range(3, 7);
                mb.exposure = 20;
                for (int c = 0; c < count; c++)
                {
                    Vector3 d = (inward + new Vector3(rng.Range(-0.5f, 0.5f), rng.Range(-0.3f, 0.6f), rng.Range(-0.5f, 0.5f))).normalized;
                    float len = 0.8f + rng.Value() * 2.6f, rad = 0.18f + rng.Value() * 0.32f;
                    Vector3 b = basePt + new Vector3(rng.Range(-0.6f, 0.6f), rng.Range(-0.3f, 0.3f), rng.Range(-0.6f, 0.6f));
                    mb.glow = 1f + 1.1f + rng.Value() * 0.6f;
                    mb.Tube(b, b + d * len, rad, rad * 0.9f, 6, col, false);
                    mb.Tube(b + d * len, b + d * (len + rad * 2.2f), rad * 0.9f, 0f, 6, MathUtil.Mix(col, C(255, 255, 255), 0.4f), false);
                }
                mb.glow = 0f; mb.exposure = 255;
                if (lights < 6 && i % 12 == 2)
                {
                    st.lights.Add(new LightSpot { pos = basePt + inward * 1.5f, color = col, haloSize = 4f, nightOnly = false, range = lights < 4 ? 16f : 0f, intensity = 1.6f });
                    lights++;
                }
            }
            // floor crystals and rubble in the big chamber
            for (int i = 0; i < t.path.Count; i += 3)
            {
                if (!rng.Chance(0.5f)) continue;
                Vector3 r = RightAt(t, i);
                float u = (rng.Value() > 0.5f ? 1f : -1f) * (t.halfW[i] - 1.2f - rng.Value() * 1.5f);
                Vector3 b = t.path[i] + r * u;
                mb.exposure = 25;
                mb.Blob(b + new Vector3(0, 0.3f, 0), new Vector3(1f, 0.6f, 0.9f) * (0.6f + rng.Value()), C(120, 100, 110), rng, 0.3f);
                mb.exposure = 255;
            }
        }

        static void DressMine(Structure st, Tube t, List<Vector2[]> prof)
        {
            var mb = st.mb;
            Color32 wood = C(112, 80, 50), rail = C(110, 104, 100);
            mb.exposure = 30;
            for (int i = 1; i < t.path.Count - 1; i += 2)
            {
                Vector3 r = RightAt(t, i);
                Vector3 f = new Vector3(t.dir[i].x, 0, t.dir[i].y);
                var rot = Quaternion.LookRotation(f);
                float hw = t.halfW[i], wallH = t.ceil[i] * 0.62f;
                mb.glow = 1.04f;
                mb.BoxRot(t.path[i] + r * (hw - 0.3f) + new Vector3(0, wallH * 0.5f, 0), new Vector3(0.32f, wallH, 0.32f), rot, wood, true);
                mb.BoxRot(t.path[i] - r * (hw - 0.3f) + new Vector3(0, wallH * 0.5f, 0), new Vector3(0.32f, wallH, 0.32f), rot, wood, true);
                mb.BoxRot(t.path[i] + new Vector3(0, wallH + 0.1f, 0), new Vector3(hw * 2f - 0.2f, 0.34f, 0.34f), rot, wood, true);
                st.boxes.Add(new ColliderBox(t.path[i] + r * (hw - 0.3f) + new Vector3(0, wallH * 0.5f, 0), new Vector3(0.32f, wallH, 0.32f), rot));
                st.boxes.Add(new ColliderBox(t.path[i] - r * (hw - 0.3f) + new Vector3(0, wallH * 0.5f, 0), new Vector3(0.32f, wallH, 0.32f), rot));
                if (i % 6 == 1)
                {
                    Vector3 lan = t.path[i] + r * (hw - 0.55f) + new Vector3(0, wallH - 0.6f, 0);
                    mb.glow = 2.6f;
                    mb.BoxRot(lan, new Vector3(0.2f, 0.3f, 0.2f), rot, C(255, 190, 90), true);
                    mb.glow = 1.04f;
                    st.lights.Add(new LightSpot { pos = lan, color = C(255, 170, 80), haloSize = 1.6f, nightOnly = false, kind = LightKind.Flicker, range = i < 14 ? 9f : 0f, intensity = 1.2f, phase = i });
                }
            }
            // rails
            for (int i = 0; i < t.path.Count - 1; i++)
            {
                Vector3 r0 = RightAt(t, i), r1 = RightAt(t, i + 1);
                for (int side = -1; side <= 1; side += 2)
                {
                    Vector3 a = t.path[i] + r0 * (side * 0.55f) + new Vector3(0, 0.08f, 0), b = t.path[i + 1] + r1 * (side * 0.55f) + new Vector3(0, 0.08f, 0);
                    mb.Beam(a, b, 0.09f, rail);
                }
                if (i % 1 == 0) mb.BoxRot(t.path[i] + new Vector3(0, 0.03f, 0), new Vector3(1.6f, 0.07f, 0.3f), Quaternion.LookRotation(new Vector3(t.dir[i].x, 0, t.dir[i].y)), wood, true);
            }
            // mine cart full of silver ore at the end of the line
            int e = t.path.Count - 6;
            Vector3 cart = t.path[e] + new Vector3(0, 0.35f, 0);
            var cr = Quaternion.LookRotation(new Vector3(t.dir[e].x, 0, t.dir[e].y));
            mb.glow = 1.04f;
            mb.BoxRot(cart + new Vector3(0, 0.5f, 0), new Vector3(1.3f, 0.9f, 1.9f), cr, C(120, 70, 50), true);
            var rng = new Rng(11);
            mb.glow = 1.25f;
            for (int k = 0; k < 6; k++) mb.Blob(cart + new Vector3(rng.Range(-0.4f, 0.4f), 1.0f, rng.Range(-0.6f, 0.6f)), Vector3.one * 0.35f, C(220, 226, 236), rng, 0.3f);
            st.boxes.Add(new ColliderBox(cart + new Vector3(0, 0.5f, 0), new Vector3(1.3f, 1.2f, 1.9f), cr));
            mb.glow = 0f; mb.exposure = 255;
        }

        static void DressIce(Structure st, Tube t, List<Vector2[]> prof)
        {
            var mb = st.mb;
            var rng = new Rng(777);
            mb.exposure = 80;
            for (int i = 1; i < t.path.Count - 1; i++)
            {
                if (!rng.Chance(0.55f)) continue;
                Vector3 r = RightAt(t, i);
                int n = rng.Range(1, 4);
                for (int k = 0; k < n; k++)
                {
                    float u = rng.Range(-0.7f, 0.7f) * t.halfW[i];
                    float top = t.ceil[i] * Mathf.Sqrt(Mathf.Max(0.05f, 1f - (u / t.halfW[i]) * (u / t.halfW[i]))) * 0.92f;
                    Vector3 b = t.path[i] + r * u + new Vector3(0, top, 0);
                    float len = 0.6f + rng.Value() * 2.2f;
                    mb.glow = 1.5f;
                    mb.Cylinder(b - new Vector3(0, len, 0), 0f, 0.18f + rng.Value() * 0.2f, len, 5, C(220, 244, 255), false, false, rng.Value() * 3f);
                    // flip: build cone pointing down by making the base at the top
                }
            }
            // big glowing crystals in the chamber
            Color32[] cc = { C(120, 220, 255), C(170, 240, 255), C(90, 180, 255) };
            int start = t.path.Count / 2;
            for (int i = start; i < t.path.Count - 1; i += 2)
            {
                Vector3 r = RightAt(t, i);
                float side = rng.Value() > 0.5f ? 1f : -1f;
                Vector3 b = t.path[i] + r * side * (t.halfW[i] - 1.5f);
                for (int c = 0; c < 3; c++)
                {
                    Vector3 d = new Vector3(rng.Range(-0.4f, 0.4f) - side * 0.3f * r.x, 1f, rng.Range(-0.4f, 0.4f) - side * 0.3f * r.z).normalized;
                    float len = 1.5f + rng.Value() * 3f, rad = 0.3f + rng.Value() * 0.4f;
                    mb.glow = 2.2f;
                    mb.Tube(b, b + d * len, rad, rad * 0.8f, 6, rng.Pick(cc), false);
                    mb.Tube(b + d * len, b + d * (len + rad * 2f), rad * 0.8f, 0f, 6, C(230, 250, 255), false);
                }
                if ((i - start) % 8 == 0) st.lights.Add(new LightSpot { pos = b + new Vector3(0, 2f, 0), color = C(120, 210, 255), haloSize = 4f, nightOnly = false, range = 14f, intensity = 1.3f });
            }
            mb.glow = 0f; mb.exposure = 255;
        }
    }
}
