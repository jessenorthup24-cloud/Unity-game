using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>
    /// Accumulates flat-shaded, vertex-colored triangles (the low-poly look).
    /// Vertex color alpha = sunlight exposure (255 outdoors, low inside caves).
    /// UV.x = wind sway weight, UV.y = glow (0..1 = glows at night, &gt;1 = always glows by (y-1)).
    /// Winding: clockwise seen from the front, normal = cross(b - a, c - a).
    /// </summary>
    public class MeshBuilder
    {
        public readonly List<Vector3> verts = new List<Vector3>();
        public readonly List<Vector3> norms = new List<Vector3>();
        public readonly List<Color32> cols = new List<Color32>();
        public readonly List<Vector2> uvs = new List<Vector2>();
        public readonly List<int> tris = new List<int>();

        // current transform
        Vector3 xp = Vector3.zero; Quaternion xr = Quaternion.identity; Vector3 xs = Vector3.one;
        bool hasX;
        public float sway, glow;
        public byte exposure = 255;

        public int VertexCount { get { return verts.Count; } }

        public void SetXform(Vector3 pos, Quaternion rot, Vector3 scale) { xp = pos; xr = rot; xs = scale; hasX = true; }
        public void SetXform(Vector3 pos, float yawDeg, float scale = 1f) { SetXform(pos, Quaternion.Euler(0f, yawDeg, 0f), new Vector3(scale, scale, scale)); }
        public void ResetXform() { xp = Vector3.zero; xr = Quaternion.identity; xs = Vector3.one; hasX = false; sway = 0f; glow = 0f; }
        public Vector3 X(Vector3 p) { return hasX ? xp + xr * new Vector3(p.x * xs.x, p.y * xs.y, p.z * xs.z) : p; }
        public Quaternion Rot { get { return xr; } }

        public void Clear() { verts.Clear(); norms.Clear(); cols.Clear(); uvs.Clear(); tris.Clear(); }

        /// <summary>Triangle in local coords (transformed).</summary>
        public void Tri(Vector3 a, Vector3 b, Vector3 c, Color32 col)
        {
            TriW(X(a), X(b), X(c), col);
        }

        /// <summary>Triangle in world coords (no transform).</summary>
        public void TriW(Vector3 a, Vector3 b, Vector3 c, Color32 col)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            float m = n.magnitude;
            if (m < 1e-9f) return;
            n /= m;
            int i = verts.Count;
            verts.Add(a); verts.Add(b); verts.Add(c);
            norms.Add(n); norms.Add(n); norms.Add(n);
            col.a = exposure;
            cols.Add(col); cols.Add(col); cols.Add(col);
            var uv = new Vector2(sway, glow);
            uvs.Add(uv); uvs.Add(uv); uvs.Add(uv);
            tris.Add(i); tris.Add(i + 1); tris.Add(i + 2);
        }

        /// <summary>Triangle with per-vertex sway (for foliage: base 0, tips 1).</summary>
        public void TriSway(Vector3 a, Vector3 b, Vector3 c, Color32 col, float sa, float sb, float sc)
        {
            int before = verts.Count;
            Tri(a, b, c, col);
            if (verts.Count == before) return;
            uvs[before] = new Vector2(sa, glow); uvs[before + 1] = new Vector2(sb, glow); uvs[before + 2] = new Vector2(sc, glow);
        }

        /// <summary>Triangle that is flipped if needed so its normal points away from 'inside'.</summary>
        public void TriOut(Vector3 a, Vector3 b, Vector3 c, Vector3 inside, Color32 col)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (Vector3.Dot(n, (a + b + c) / 3f - inside) < 0f) Tri(a, c, b, col); else Tri(a, b, c, col);
        }

        public void Quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Color32 col)
        {
            Tri(a, b, c, col);
            Tri(a, c, d, col);
        }

        public void QuadW(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Color32 col)
        {
            TriW(a, b, c, col);
            TriW(a, c, d, col);
        }

        public void Box(Vector3 c, Vector3 size, Color32 col) { Box(c, size, col, col, col); }

        public void Box(Vector3 c, Vector3 size, Color32 top, Color32 side, Color32 bottom, bool skipBottom = true)
        {
            float x = size.x * 0.5f, y = size.y * 0.5f, z = size.z * 0.5f;
            Vector3 P(float sx, float sy, float sz) { return new Vector3(c.x + sx * x, c.y + sy * y, c.z + sz * z); }
            Quad(P(-1, 1, -1), P(-1, 1, 1), P(1, 1, 1), P(1, 1, -1), top);
            if (!skipBottom) Quad(P(-1, -1, -1), P(1, -1, -1), P(1, -1, 1), P(-1, -1, 1), bottom);
            Quad(P(-1, -1, -1), P(-1, 1, -1), P(1, 1, -1), P(1, -1, -1), side);
            Quad(P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1), P(-1, -1, 1), side);
            Quad(P(1, -1, -1), P(1, 1, -1), P(1, 1, 1), P(1, -1, 1), side);
            Quad(P(-1, -1, 1), P(-1, 1, 1), P(-1, 1, -1), P(-1, -1, -1), side);
        }

        /// <summary>Box rotated around its own center by a local rotation (on top of the builder transform).</summary>
        public void BoxRot(Vector3 c, Vector3 size, Quaternion r, Color32 col, bool bottom = false)
        {
            float x = size.x * 0.5f, y = size.y * 0.5f, z = size.z * 0.5f;
            Vector3 P(float sx, float sy, float sz) { return c + r * new Vector3(sx * x, sy * y, sz * z); }
            Quad(P(-1, 1, -1), P(-1, 1, 1), P(1, 1, 1), P(1, 1, -1), col);
            if (bottom) Quad(P(-1, -1, -1), P(1, -1, -1), P(1, -1, 1), P(-1, -1, 1), col);
            Quad(P(-1, -1, -1), P(-1, 1, -1), P(1, 1, -1), P(1, -1, -1), col);
            Quad(P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1), P(-1, -1, 1), col);
            Quad(P(1, -1, -1), P(1, 1, -1), P(1, 1, 1), P(1, -1, 1), col);
            Quad(P(-1, -1, 1), P(-1, 1, 1), P(-1, 1, -1), P(-1, -1, -1), col);
        }

        /// <summary>A beam between two points with a square cross-section.</summary>
        public void Beam(Vector3 a, Vector3 b, float thick, Color32 col)
        {
            Vector3 d = b - a;
            float len = d.magnitude;
            if (len < 1e-4f) return;
            Quaternion r = Quaternion.LookRotation(d / len, Mathf.Abs(d.y / len) > 0.95f ? Vector3.forward : Vector3.up);
            BoxRot((a + b) * 0.5f, new Vector3(thick, thick, len), r, col, true);
        }

        public void Cylinder(Vector3 b, float r0, float r1, float h, int sides, Color32 col, bool capTop = true, bool capBottom = false, float phase = 0f)
        {
            Cylinder(b, r0, r1, h, sides, col, col, capTop, capBottom, phase);
        }

        public void Cylinder(Vector3 b, float r0, float r1, float h, int sides, Color32 side, Color32 cap, bool capTop, bool capBottom, float phase)
        {
            for (int k = 0; k < sides; k++)
            {
                float a0 = phase + k / (float)sides * Mathf.PI * 2f, a1 = phase + (k + 1) / (float)sides * Mathf.PI * 2f;
                float c0 = Mathf.Cos(a0), s0 = Mathf.Sin(a0), c1 = Mathf.Cos(a1), s1 = Mathf.Sin(a1);
                Vector3 b0 = b + new Vector3(c0 * r0, 0, s0 * r0), b1 = b + new Vector3(c1 * r0, 0, s1 * r0);
                Vector3 t0 = b + new Vector3(c0 * r1, h, s0 * r1), t1 = b + new Vector3(c1 * r1, h, s1 * r1);
                if (r1 > 1e-4f) Quad(b0, t0, t1, b1, side); else Tri(b0, t0, b1, side);
                if (capTop && r1 > 1e-4f) Tri(b + new Vector3(0, h, 0), t1, t0, cap);
                if (capBottom) Tri(b, b0, b1, cap);
            }
        }

        /// <summary>Cylinder between two arbitrary points.</summary>
        public void Tube(Vector3 a, Vector3 b, float r0, float r1, int sides, Color32 col, bool caps = true)
        {
            Vector3 d = b - a;
            float len = d.magnitude;
            if (len < 1e-4f) return;
            Vector3 up = d / len;
            Vector3 side = Vector3.Cross(up, Mathf.Abs(up.y) < 0.95f ? Vector3.up : Vector3.right).normalized;
            Vector3 fwd = Vector3.Cross(side, up);
            for (int k = 0; k < sides; k++)
            {
                float a0 = k / (float)sides * Mathf.PI * 2f, a1 = (k + 1) / (float)sides * Mathf.PI * 2f;
                Vector3 o0 = side * Mathf.Cos(a0) + fwd * Mathf.Sin(a0), o1 = side * Mathf.Cos(a1) + fwd * Mathf.Sin(a1);
                Vector3 b0 = a + o0 * r0, b1 = a + o1 * r0, t0 = b + o0 * r1, t1 = b + o1 * r1;
                Vector3 mid = (a + b) * 0.5f;
                if (r1 > 1e-4f) { TriOut(b0, t0, t1, mid, col); TriOut(b0, t1, b1, mid, col); }
                else TriOut(b0, t0, b1, mid, col);
                if (caps) { if (r1 > 1e-4f) TriOut(b, t0, t1, a, col); TriOut(a, b0, b1, b, col); }
            }
        }

        static readonly Vector3[] IcoV;
        static readonly int[] IcoF =
        {
            0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
            3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1
        };

        static MeshBuilder()
        {
            float t = (1f + Mathf.Sqrt(5f)) / 2f;
            IcoV = new[]
            {
                new Vector3(-1, t, 0), new Vector3(1, t, 0), new Vector3(-1, -t, 0), new Vector3(1, -t, 0),
                new Vector3(0, -1, t), new Vector3(0, 1, t), new Vector3(0, -1, -t), new Vector3(0, 1, -t),
                new Vector3(t, 0, -1), new Vector3(t, 0, 1), new Vector3(-t, 0, -1), new Vector3(-t, 0, 1),
            };
            for (int i = 0; i < IcoV.Length; i++) IcoV[i] = IcoV[i].normalized;
        }

        /// <summary>Jittered icosahedron — rocks, bushes, tree canopies, clouds.</summary>
        public void Blob(Vector3 c, Vector3 radius, Color32 col, Rng rng, float jitter, Color32? col2 = null, float swayTop = -1f)
        {
            var p = new Vector3[12];
            for (int i = 0; i < 12; i++)
            {
                float j = 1f + (rng.Value() - 0.5f) * 2f * jitter;
                p[i] = c + new Vector3(IcoV[i].x * radius.x * j, IcoV[i].y * radius.y * j, IcoV[i].z * radius.z * j);
            }
            for (int f = 0; f < 20; f++)
            {
                Vector3 a = p[IcoF[f * 3]], b = p[IcoF[f * 3 + 1]], d = p[IcoF[f * 3 + 2]];
                Color32 cc = col;
                if (col2.HasValue) cc = MathUtil.Mix(col, col2.Value, rng.Value());
                Vector3 n = Vector3.Cross(b - a, d - a);
                bool flip = Vector3.Dot(n, (a + b + d) / 3f - c) < 0f;
                if (swayTop >= 0f)
                {
                    float sa = SwayH(a, c, radius.y, swayTop), sb = SwayH(b, c, radius.y, swayTop), sd = SwayH(d, c, radius.y, swayTop);
                    if (flip) TriSway(a, d, b, cc, sa, sd, sb); else TriSway(a, b, d, cc, sa, sb, sd);
                }
                else if (flip) Tri(a, d, b, cc); else Tri(a, b, d, cc);
            }
        }

        static float SwayH(Vector3 p, Vector3 c, float ry, float top) { return Mathf.Clamp01(0.4f + (p.y - c.y) / (ry * 2f + 0.01f)) * top; }

        /// <summary>Gable roof (triangular prism) over a w x d footprint centered at c (c.y = eave height).</summary>
        public void Gable(Vector3 c, float w, float d, float h, float overhang, Color32 roof, Color32 gableCol)
        {
            float x = w * 0.5f + overhang, z = d * 0.5f + overhang, gx = w * 0.5f;
            Vector3 l0 = c + new Vector3(-x, 0, -z), l1 = c + new Vector3(-x, 0, z), r0 = c + new Vector3(x, 0, -z), r1 = c + new Vector3(x, 0, z);
            Vector3 t0 = c + new Vector3(0, h, -z), t1 = c + new Vector3(0, h, z);
            Quad(l0, l1, t1, t0, roof);   // left slope (normal -x,+y)
            Quad(r1, r0, t0, t1, roof);   // right slope
            // undersides so overhang reads from below
            Quad(l0, t0, t1, l1, MathUtil.Jitter(roof, 0.3f, 0.1f));
            Quad(r1, t1, t0, r0, MathUtil.Jitter(roof, 0.3f, 0.1f));
            // gable ends (pentagons that meet the roof line)
            float hb = h * (1f - gx / x);
            for (int s = -1; s <= 1; s += 2)
            {
                float zz = d * 0.5f * s;
                Vector3 A = c + new Vector3(-gx, 0, zz), B = c + new Vector3(-gx, hb, zz), C = c + new Vector3(0, h, zz), D = c + new Vector3(gx, hb, zz), E = c + new Vector3(gx, 0, zz);
                Vector3 inside = c + new Vector3(0, h * 0.3f, 0);
                TriOut(X(A), X(B), X(C), X(inside), gableCol, true);
                TriOut(X(A), X(C), X(D), X(inside), gableCol, true);
                TriOut(X(A), X(D), X(E), X(inside), gableCol, true);
            }
        }

        /// <summary>World-space variant of TriOut (points already transformed).</summary>
        public void TriOut(Vector3 a, Vector3 b, Vector3 c, Vector3 inside, Color32 col, bool world)
        {
            Vector3 n = Vector3.Cross(b - a, c - a);
            if (Vector3.Dot(n, (a + b + c) / 3f - inside) < 0f) TriW(a, c, b, col); else TriW(a, b, c, col);
        }

        /// <summary>Flat panel facing -Z (local), e.g. windows/doors on a wall. Offset slightly out from the wall.</summary>
        public void Panel(Vector3 center, float w, float h, Color32 col, Quaternion facing)
        {
            Vector3 r = facing * new Vector3(w * 0.5f, 0, 0), u = facing * new Vector3(0, h * 0.5f, 0);
            Quad(center - r - u, center - r + u, center + r + u, center + r - u, col);
        }

        public void Append(MeshBuilder o)
        {
            int baseIdx = verts.Count;
            verts.AddRange(o.verts); norms.AddRange(o.norms); cols.AddRange(o.cols); uvs.AddRange(o.uvs);
            for (int i = 0; i < o.tris.Count; i++) tris.Add(o.tris[i] + baseIdx);
        }

        /// <summary>Append another builder transformed by pos/rot/scale.</summary>
        public void AppendXform(MeshBuilder o, Vector3 pos, Quaternion rot, float scale, Color32? tint = null, float tintAmt = 0f)
        {
            int baseIdx = verts.Count;
            for (int i = 0; i < o.verts.Count; i++)
            {
                verts.Add(pos + rot * (o.verts[i] * scale));
                norms.Add(rot * o.norms[i]);
                var c = o.cols[i];
                if (tint.HasValue) { byte a = c.a; c = MathUtil.Mix(c, tint.Value, tintAmt); c.a = a; }
                cols.Add(c);
                uvs.Add(o.uvs[i]);
            }
            for (int i = 0; i < o.tris.Count; i++) tris.Add(o.tris[i] + baseIdx);
        }
    }
}
