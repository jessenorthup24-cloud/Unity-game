using UnityEngine;

namespace Backroads
{
    /// <summary>Procedural low-poly props. Each writes a detailed version (lod0), a cheap far version (lod1)
    /// and simple collision geometry (col) — any of them may be null.</summary>
    public static class Props
    {
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
        static readonly Color32 Bark = C(108, 78, 54), BarkDark = C(84, 62, 46), BarkGray = C(130, 120, 108);
        static readonly Color32[] Leaves = { C(86, 150, 60), C(104, 164, 66), C(72, 132, 54), C(120, 170, 70), C(94, 156, 76) };
        static readonly Color32[] Autumn = { C(226, 130, 46), C(232, 178, 58), C(204, 84, 44), C(214, 150, 50) };
        static readonly Color32[] Needles = { C(46, 104, 66), C(54, 116, 70), C(40, 94, 62), C(60, 120, 76) };
        static readonly Color32 Snow = C(240, 246, 252);

        public static void TrunkCollider(MeshBuilder col, Vector3 p, float w, float h)
        {
            if (col == null) return;
            col.Box(p + new Vector3(0, h * 0.5f, 0), new Vector3(w, h, w), C(0, 0, 0));
        }

        public static void Pine(MeshBuilder mb, MeshBuilder lod, MeshBuilder col, Vector3 p, float s, Rng rng, bool snowy)
        {
            Color32 g = rng.Pick(Needles);
            if (mb != null)
            {
                mb.Cylinder(p + new Vector3(0, -0.3f, 0), 0.34f * s, 0.22f * s, 2.4f * s, 5, Bark, false, false, 0f);
                int tiers = 3 + (rng.Chance(0.25f) ? 1 : 0);
                for (int k = 0; k < tiers; k++)
                {
                    float by = (1.5f + k * 2.1f) * s, r = (2.7f - 0.62f * k) * s, h = (3.3f - 0.35f * k) * s;
                    Color32 gc = MathUtil.Jitter(g, 0.12f, rng.Value());
                    ConeSway(mb, p + new Vector3(0, by, 0), r, h, k == 0 ? 7 : 6, gc, 0.12f + 0.18f * k, 0.45f + 0.18f * k, rng.Value() * 6f, k == 0);
                    if (snowy) ConeSway(mb, p + new Vector3(0, by + h * 0.42f, 0), r * 0.66f, h * 0.6f, 5, Snow, 0.2f + 0.18f * k, 0.5f + 0.18f * k, rng.Value() * 6f, false);
                }
            }
            if (lod != null)
            {
                lod.Cylinder(p + new Vector3(0, 1.0f * s, 0), 2.5f * s, 0f, 8.2f * s, 5, snowy ? MathUtil.Mix(g, Snow, 0.45f) : g, false, false, rng.Value() * 6f);
            }
            TrunkCollider(col, p, 0.7f * s, 4f);
        }

        static void ConeSway(MeshBuilder mb, Vector3 b, float r, float h, int sides, Color32 col, float swayBase, float swayTip, float phase, bool bottom)
        {
            Vector3 apex = b + new Vector3(0, h, 0);
            for (int k = 0; k < sides; k++)
            {
                float a0 = phase + k / (float)sides * Mathf.PI * 2f, a1 = phase + (k + 1) / (float)sides * Mathf.PI * 2f;
                Vector3 b0 = b + new Vector3(Mathf.Cos(a0) * r, 0, Mathf.Sin(a0) * r), b1 = b + new Vector3(Mathf.Cos(a1) * r, 0, Mathf.Sin(a1) * r);
                Color32 c = MathUtil.Jitter(col, 0.07f, (k * 0.37f) % 1f);
                mb.TriSway(b0, apex, b1, c, swayBase, swayTip, swayBase);
                if (bottom) mb.TriSway(b, b0, b1, MathUtil.Jitter(col, 0.25f, 0.1f), swayBase, swayBase, swayBase);
            }
        }

        public static void Oak(MeshBuilder mb, MeshBuilder lod, MeshBuilder col, Vector3 p, float s, Rng rng, bool autumn)
        {
            Color32 g = autumn ? rng.Pick(Autumn) : rng.Pick(Leaves);
            Color32 g2 = MathUtil.Jitter(g, 0.18f, rng.Value());
            float ch = (4.4f + rng.Value() * 1.2f) * s;
            if (mb != null)
            {
                mb.Cylinder(p + new Vector3(0, -0.3f, 0), 0.42f * s, 0.28f * s, ch * 0.75f, 5, Bark, false, false, 0f);
                mb.Tube(p + new Vector3(0, ch * 0.55f, 0), p + new Vector3(1.2f * s, ch * 0.85f, 0.3f * s), 0.16f * s, 0.08f * s, 4, Bark, false);
                mb.Blob(p + new Vector3(0, ch, 0), new Vector3(2.9f, 2.4f, 2.9f) * s, g, rng, 0.18f, g2, 0.7f);
                Bipyramid(mb, p + new Vector3(1.4f * s, ch - 0.5f * s, 0.7f * s), new Vector3(1.9f, 1.6f, 1.9f) * s, g2, rng, 0.6f);
            }
            if (lod != null)
            {
                lod.Cylinder(p, 0.4f * s, 0.3f * s, ch * 0.6f, 4, Bark, false, false, 0f);
                Octa(lod, p + new Vector3(0, ch, 0), new Vector3(3.3f, 2.8f, 3.3f) * s, g);
            }
            TrunkCollider(col, p, 0.8f * s, 4f);
        }

        public static void Birch(MeshBuilder mb, MeshBuilder lod, MeshBuilder col, Vector3 p, float s, Rng rng)
        {
            Color32 g = MathUtil.Mix(rng.Pick(Leaves), C(170, 200, 90), 0.4f);
            float h = (6.5f + rng.Value() * 2f) * s;
            if (mb != null)
            {
                mb.Cylinder(p + new Vector3(0, -0.3f, 0), 0.24f * s, 0.16f * s, h, 5, C(232, 228, 218), false, false, 0f);
                mb.Blob(p + new Vector3(0, h * 0.86f, 0), new Vector3(1.7f, 2.6f, 1.7f) * s, g, rng, 0.22f, MathUtil.Jitter(g, 0.2f, 0.8f), 0.8f);
                Bipyramid(mb, p + new Vector3(0.5f * s, h * 0.6f, 0.2f * s), new Vector3(1.3f, 1.6f, 1.3f) * s, g, rng, 0.6f);
            }
            if (lod != null) Octa(lod, p + new Vector3(0, h * 0.78f, 0), new Vector3(1.8f, 3f, 1.8f) * s, g);
            TrunkCollider(col, p, 0.5f * s, 4f);
        }

        public static void DeadTree(MeshBuilder mb, MeshBuilder col, Vector3 p, float s, Rng rng, Color32 bark)
        {
            if (mb != null)
            {
                float h = (4f + rng.Value() * 2f) * s;
                mb.Tube(p + new Vector3(0, -0.3f, 0), p + new Vector3(0.2f * s, h, 0), 0.32f * s, 0.1f * s, 5, bark, false);
                for (int k = 0; k < 4; k++)
                {
                    float y = h * (0.35f + k * 0.15f);
                    float a = rng.Value() * Mathf.PI * 2f;
                    Vector3 o = p + new Vector3(0.05f * s, y, 0);
                    mb.Tube(o, o + new Vector3(Mathf.Cos(a) * 1.4f * s, 1.1f * s, Mathf.Sin(a) * 1.4f * s), 0.12f * s, 0.04f * s, 4, bark, false);
                }
            }
            TrunkCollider(col, p, 0.6f * s, 3f);
        }

        public static void Saguaro(MeshBuilder mb, MeshBuilder lod, MeshBuilder col, Vector3 p, float s, Rng rng)
        {
            Color32 g = MathUtil.Jitter(C(92, 140, 84), 0.1f, rng.Value());
            float h = (5f + rng.Value() * 2.5f) * s;
            if (mb != null)
            {
                mb.Cylinder(p + new Vector3(0, -0.4f, 0), 0.46f * s, 0.42f * s, h, 7, g);
                mb.Cylinder(p + new Vector3(0, h - 0.4f, 0), 0.42f * s, 0.12f * s, 0.5f * s, 7, MathUtil.Jitter(g, 0.1f, 0.8f));
                int arms = rng.Range(0, 4);
                for (int k = 0; k < arms; k++)
                {
                    float a = rng.Value() * Mathf.PI * 2f, y = h * (0.35f + rng.Value() * 0.25f);
                    Vector3 d = new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a));
                    Vector3 a0 = p + new Vector3(0, y, 0) + d * 0.3f * s, a1 = a0 + d * 1.0f * s + new Vector3(0, 0.25f * s, 0);
                    mb.Tube(a0, a1, 0.3f * s, 0.3f * s, 6, g, false);
                    float up = (1.4f + rng.Value() * 1.4f) * s;
                    mb.Tube(a1 - new Vector3(0, 0.3f * s, 0), a1 + new Vector3(0, up, 0), 0.3f * s, 0.28f * s, 6, g, false);
                    mb.Cylinder(a1 + new Vector3(0, up, 0), 0.28f * s, 0.08f * s, 0.35f * s, 6, g);
                }
                // a white flower crown now and then
                if (rng.Chance(0.3f)) mb.Blob(p + new Vector3(0, h + 0.1f, 0), new Vector3(0.3f, 0.15f, 0.3f) * s, C(250, 246, 226), rng, 0.2f);
            }
            if (lod != null) lod.Cylinder(p, 0.5f * s, 0.3f * s, h, 4, g, false, false, 0f);
            TrunkCollider(col, p, 0.9f * s, h);
        }

        public static void PricklyPear(MeshBuilder mb, Vector3 p, float s, Rng rng)
        {
            Color32 g = MathUtil.Jitter(C(110, 156, 82), 0.1f, rng.Value());
            int pads = rng.Range(4, 8);
            for (int k = 0; k < pads; k++)
            {
                float a = rng.Value() * Mathf.PI * 2f, r = rng.Value() * 0.6f * s;
                Vector3 c = p + new Vector3(Mathf.Cos(a) * r, (0.35f + rng.Value() * 0.6f) * s, Mathf.Sin(a) * r);
                var q = Quaternion.Euler(0, rng.Value() * 180f, 0);
                var sz = q * new Vector3(0.55f, 0.5f, 0.14f);
                Octa(mb, c, new Vector3(Mathf.Abs(sz.x) + 0.14f, 0.5f, Mathf.Abs(sz.z) + 0.14f) * s, MathUtil.Jitter(g, 0.1f, rng.Value()));
                if (rng.Chance(0.4f)) Octa(mb, c + new Vector3(0, 0.5f * s, 0), new Vector3(0.1f, 0.12f, 0.1f) * s, rng.Chance(0.5f) ? C(226, 70, 120) : C(240, 200, 60));
            }
        }

        public static void BarrelCactus(MeshBuilder mb, Vector3 p, float s, Rng rng)
        {
            Color32 g = MathUtil.Jitter(C(96, 146, 80), 0.1f, rng.Value());
            mb.Cylinder(p + new Vector3(0, -0.1f, 0), 0.45f * s, 0.38f * s, 0.75f * s, 8, g);
            mb.Cylinder(p + new Vector3(0, 0.65f * s, 0), 0.38f * s, 0.05f * s, 0.2f * s, 8, g);
            for (int k = 0; k < 5; k++)
            {
                float a = k / 5f * Mathf.PI * 2f;
                Vector3 c = p + new Vector3(Mathf.Cos(a) * 0.16f * s, 0.82f * s, Mathf.Sin(a) * 0.16f * s);
                mb.Tri(c, c + new Vector3(Mathf.Cos(a + 0.5f) * 0.25f * s, 0.12f * s, Mathf.Sin(a + 0.5f) * 0.25f * s), c + new Vector3(Mathf.Cos(a - 0.5f) * 0.25f * s, 0.12f * s, Mathf.Sin(a - 0.5f) * 0.25f * s), C(236, 90, 70));
            }
        }

        public static void Shrub(MeshBuilder mb, Vector3 p, float s, Rng rng, Color32 c)
        {
            mb.Blob(p + new Vector3(0, 0.35f * s, 0), new Vector3(0.9f, 0.6f, 0.9f) * s, c, rng, 0.3f, MathUtil.Jitter(c, 0.15f, 0.2f), 0.5f);
            Bipyramid(mb, p + new Vector3(0.5f * s, 0.25f * s, 0.3f * s), new Vector3(0.6f, 0.45f, 0.6f) * s, MathUtil.Jitter(c, 0.1f, 0.7f), rng, 0.4f);
        }

        public static void Rock(MeshBuilder mb, MeshBuilder lod, MeshBuilder col, Vector3 p, Vector3 size, Rng rng, Color32 c, bool snowCap)
        {
            Color32 c2 = MathUtil.Jitter(c, 0.18f, rng.Value());
            var center = p + new Vector3(0, size.y * 0.35f, 0);
            if (mb != null)
            {
                mb.Blob(center, size, c, rng, 0.32f, c2);
                if (snowCap) Octa(mb, center + new Vector3(0, size.y * 0.55f, 0), new Vector3(size.x * 0.7f, size.y * 0.35f, size.z * 0.7f), Snow);
            }
            if (lod != null && size.x > 1.6f) Octa(lod, center, size, c);
            if (col != null && size.x > 0.9f) Octa(col, center, size * 0.92f, c);
        }

        public static void Flowers(MeshBuilder mb, Vector3 p, Rng rng, Color32 c)
        {
            for (int k = 0; k < 5; k++)
            {
                Vector2 o = rng.InCircle() * 0.9f;
                Vector3 b = p + new Vector3(o.x, 0, o.y);
                float h = 0.25f + rng.Value() * 0.25f;
                mb.TriSway(b + new Vector3(-0.03f, 0, 0), b + new Vector3(0, h, 0), b + new Vector3(0.03f, 0, 0), C(80, 140, 60), 0, 1, 0);
                Vector3 t = b + new Vector3(0, h, 0);
                mb.TriSway(t + new Vector3(-0.12f, 0, -0.07f), t + new Vector3(0, 0.03f, 0.13f), t + new Vector3(0.12f, 0, -0.07f), c, 1, 1, 1);
                mb.TriSway(t + new Vector3(0.12f, 0, -0.07f), t + new Vector3(0, 0.03f, 0.13f), t + new Vector3(-0.12f, 0, -0.07f), c, 1, 1, 1);
            }
        }

        public static void Grass(MeshBuilder mb, Vector3 p, Rng rng, Color32 c, float h = 0.7f)
        {
            for (int k = 0; k < 4; k++)
            {
                float a = rng.Value() * Mathf.PI * 2f;
                Vector3 d = new Vector3(Mathf.Cos(a), 0, Mathf.Sin(a)) * 0.12f;
                Vector3 b = p + new Vector3(rng.Range(-0.3f, 0.3f), -0.05f, rng.Range(-0.3f, 0.3f));
                Vector3 tip = b + new Vector3(d.z * 2.5f, h * (0.6f + rng.Value() * 0.6f), -d.x * 2.5f);
                Color32 cc = MathUtil.Jitter(c, 0.15f, rng.Value());
                mb.TriSway(b - d, tip, b + d, cc, 0, 1, 0);
                mb.TriSway(b + d, tip, b - d, cc, 0, 1, 0);
            }
        }

        public static void Reeds(MeshBuilder mb, Vector3 p, Rng rng)
        {
            for (int k = 0; k < 6; k++)
            {
                Vector2 o = rng.InCircle() * 0.8f;
                Vector3 b = p + new Vector3(o.x, -0.2f, o.y);
                float h = 1.2f + rng.Value() * 0.8f;
                Color32 c = rng.Chance(0.5f) ? C(110, 140, 70) : C(150, 150, 90);
                mb.TriSway(b + new Vector3(-0.04f, 0, 0), b + new Vector3(0, h, 0), b + new Vector3(0.04f, 0, 0), c, 0, 1, 0);
                mb.TriSway(b + new Vector3(0.04f, 0, 0), b + new Vector3(0, h, 0), b + new Vector3(-0.04f, 0, 0), c, 0, 1, 0);
                if (rng.Chance(0.4f)) mb.Cylinder(b + new Vector3(0, h * 0.8f, 0), 0.06f, 0.06f, 0.3f, 4, C(110, 70, 40));
            }
        }

        public static void Log(MeshBuilder mb, Vector3 p, float yaw, float len, Rng rng)
        {
            Vector3 d = Quaternion.Euler(0, yaw, 0) * new Vector3(len * 0.5f, 0, 0);
            mb.Tube(p - d + new Vector3(0, 0.3f, 0), p + d + new Vector3(0, 0.3f, 0), 0.32f, 0.3f, 6, Bark, true);
        }

        public static void Mushrooms(MeshBuilder mb, Vector3 p, Rng rng)
        {
            for (int k = 0; k < 2; k++)
            {
                Vector2 o = rng.InCircle() * 0.5f;
                Vector3 b = p + new Vector3(o.x, 0, o.y);
                float s = 0.6f + rng.Value() * 0.6f;
                mb.Cylinder(b, 0.06f * s, 0.05f * s, 0.25f * s, 4, C(240, 232, 214), false, false, 0f);
                mb.Cylinder(b + new Vector3(0, 0.22f * s, 0), 0.2f * s, 0.02f * s, 0.16f * s, 6, rng.Chance(0.6f) ? C(214, 52, 46) : C(190, 140, 90), true, true, 0f);
            }
        }

        public static void Tumbleweed(MeshBuilder mb, Vector3 p, float s, Rng rng)
        {
            mb.Blob(p + new Vector3(0, 0.45f * s, 0), new Vector3(0.55f, 0.5f, 0.55f) * s, C(176, 144, 96), rng, 0.45f, C(150, 120, 80));
        }

        /// <summary>Five-sided bipyramid with a jittered waist — a cheap secondary canopy blob.</summary>
        public static void Bipyramid(MeshBuilder mb, Vector3 c, Vector3 r, Color32 col, Rng rng, float sway)
        {
            Vector3 top = c + new Vector3(0, r.y, 0), bot = c - new Vector3(0, r.y * 0.8f, 0);
            var ring = new Vector3[5];
            float ph = rng.Value() * 6f;
            for (int k = 0; k < 5; k++)
            {
                float a = ph + k / 5f * Mathf.PI * 2f, j = 0.85f + rng.Value() * 0.3f;
                ring[k] = c + new Vector3(Mathf.Cos(a) * r.x * j, (rng.Value() - 0.5f) * r.y * 0.3f, Mathf.Sin(a) * r.z * j);
            }
            Color32 dk = MathUtil.Jitter(col, 0.25f, 0.15f);
            for (int k = 0; k < 5; k++)
            {
                Vector3 a = ring[k], b = ring[(k + 1) % 5];
                Color32 cc = MathUtil.Jitter(col, 0.08f, rng.Value());
                Vector3 n = Vector3.Cross(top - a, b - a);
                if (Vector3.Dot(n, (a + b + top) / 3f - c) < 0) mb.TriSway(a, b, top, cc, sway * 0.6f, sway * 0.6f, sway); else mb.TriSway(a, top, b, cc, sway * 0.6f, sway, sway * 0.6f);
                n = Vector3.Cross(b - a, bot - a);
                if (Vector3.Dot(n, (a + b + bot) / 3f - c) < 0) mb.TriSway(a, bot, b, dk, sway * 0.6f, sway * 0.3f, sway * 0.6f); else mb.TriSway(a, b, bot, dk, sway * 0.6f, sway * 0.6f, sway * 0.3f);
            }
        }

        /// <summary>Octahedron — the cheapest blob, used for far LODs and colliders.</summary>
        public static void Octa(MeshBuilder mb, Vector3 c, Vector3 r, Color32 col)
        {
            Vector3 px = c + new Vector3(r.x, 0, 0), nx = c - new Vector3(r.x, 0, 0), py = c + new Vector3(0, r.y, 0), ny = c - new Vector3(0, r.y, 0), pz = c + new Vector3(0, 0, r.z), nz = c - new Vector3(0, 0, r.z);
            Color32 dk = MathUtil.Jitter(col, 0.2f, 0.15f);
            mb.TriOut(py, px, pz, c, col); mb.TriOut(py, pz, nx, c, col); mb.TriOut(py, nx, nz, c, col); mb.TriOut(py, nz, px, c, col);
            mb.TriOut(ny, pz, px, c, dk); mb.TriOut(ny, nx, pz, c, dk); mb.TriOut(ny, nz, nx, c, dk); mb.TriOut(ny, px, nz, c, dk);
        }
    }
}
