using UnityEngine;

namespace Backroads
{
    /// <summary>Deterministic gradient noise + helpers. Pure math so the world is identical on every device.</summary>
    public static class Noise
    {
        static readonly int[] P = new int[512];

        static Noise() { Seed(20261204); }

        public static void Seed(int seed)
        {
            var p = new int[256];
            for (int i = 0; i < 256; i++) p[i] = i;
            uint s = (uint)seed;
            for (int i = 255; i > 0; i--)
            {
                s ^= s << 13; s ^= s >> 17; s ^= s << 5;
                int j = (int)(s % (uint)(i + 1));
                int t = p[i]; p[i] = p[j]; p[j] = t;
            }
            for (int i = 0; i < 512; i++) P[i] = p[i & 255];
        }

        static float Fade(float t) { return t * t * t * (t * (t * 6f - 15f) + 10f); }

        static float Grad(int h, float x, float y)
        {
            switch (h & 7)
            {
                case 0: return x + y;
                case 1: return -x + y;
                case 2: return x - y;
                case 3: return -x - y;
                case 4: return x;
                case 5: return -x;
                case 6: return y;
                default: return -y;
            }
        }

        /// <summary>2D Perlin noise, roughly in [-1, 1].</summary>
        public static float Perlin(float x, float y)
        {
            int xi = Mathf.FloorToInt(x), yi = Mathf.FloorToInt(y);
            float xf = x - xi, yf = y - yi;
            xi &= 255; yi &= 255;
            float u = Fade(xf), v = Fade(yf);
            int aa = P[P[xi] + yi], ab = P[P[xi] + yi + 1], ba = P[P[xi + 1] + yi], bb = P[P[xi + 1] + yi + 1];
            float x1 = Mathf.LerpUnclamped(Grad(aa, xf, yf), Grad(ba, xf - 1f, yf), u);
            float x2 = Mathf.LerpUnclamped(Grad(ab, xf, yf - 1f), Grad(bb, xf - 1f, yf - 1f), u);
            return Mathf.LerpUnclamped(x1, x2, v) * 0.85f;
        }

        /// <summary>Fractal noise normalized to roughly [-1, 1].</summary>
        public static float Fbm(float x, float y, int octaves = 4, float lacunarity = 2.03f, float gain = 0.5f)
        {
            float sum = 0f, amp = 1f, norm = 0f;
            for (int i = 0; i < octaves; i++)
            {
                sum += Perlin(x + i * 17.31f, y - i * 9.73f) * amp;
                norm += amp;
                amp *= gain;
                x *= lacunarity; y *= lacunarity;
            }
            return sum / norm;
        }

        /// <summary>Ridged multifractal in [0, 1] — sharp mountain crests.</summary>
        public static float Ridged(float x, float y, int octaves = 5)
        {
            float sum = 0f, amp = 0.6f, weight = 1f, norm = 0f;
            for (int i = 0; i < octaves; i++)
            {
                float n = 1f - Mathf.Abs(Perlin(x + i * 31.7f, y + i * 11.1f) / 0.85f);
                n = n * n * weight;
                weight = Mathf.Clamp01(n * 1.6f);
                sum += n * amp;
                norm += amp;
                amp *= 0.5f;
                x *= 2.1f; y *= 2.1f;
            }
            return Mathf.Clamp01(sum / norm);
        }

        public static float Hash(int x, int y)
        {
            uint h = (uint)(x * 374761393 + y * 668265263);
            h = (h ^ (h >> 13)) * 1274126177u;
            h ^= h >> 16;
            return (h & 0xFFFFFF) / 16777216f;
        }

        public static float Hash(int x, int y, int z)
        {
            uint h = (uint)(x * 374761393 + y * 668265263 + z * 1440662683);
            h = (h ^ (h >> 13)) * 1274126177u;
            h ^= h >> 16;
            return (h & 0xFFFFFF) / 16777216f;
        }
    }

    /// <summary>Small deterministic RNG (xorshift) so props never depend on UnityEngine.Random state.</summary>
    public class Rng
    {
        uint s;
        public Rng(int seed) { s = (uint)seed * 2654435761u + 0x9E3779B9u; if (s == 0) s = 1; Next(); Next(); }
        public uint Next() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; }
        public float Value() { return (Next() & 0xFFFFFF) / 16777216f; }
        public float Range(float a, float b) { return a + (b - a) * Value(); }
        public int Range(int a, int bExclusive) { return a + (int)(Next() % (uint)Mathf.Max(1, bExclusive - a)); }
        public bool Chance(float p) { return Value() < p; }
        public Vector2 InCircle() { float a = Value() * 6.2831853f, r = Mathf.Sqrt(Value()); return new Vector2(Mathf.Cos(a) * r, Mathf.Sin(a) * r); }
        public T Pick<T>(T[] arr) { return arr[Range(0, arr.Length)]; }
    }

    public static class MathUtil
    {
        /// <summary>GLSL-style smoothstep(edge0, edge1, x).</summary>
        public static float Smoothstep(float e0, float e1, float x)
        {
            float t = Mathf.Clamp01((x - e0) / (e1 - e0));
            return t * t * (3f - 2f * t);
        }

        public static float Terrace(float h, float step, float sharp = 0.75f)
        {
            float k = h / step;
            float f = Mathf.Floor(k);
            float fr = k - f;
            return (f + Smoothstep(sharp, 1f, fr)) * step;
        }

        public static Vector2 XZ(Vector3 v) { return new Vector2(v.x, v.z); }
        public static Vector3 X0Z(Vector2 v, float y = 0f) { return new Vector3(v.x, y, v.y); }

        public static float DistToSegment(Vector2 p, Vector2 a, Vector2 b, out float t)
        {
            Vector2 ab = b - a;
            float l2 = Vector2.Dot(ab, ab);
            t = l2 > 1e-6f ? Mathf.Clamp01(Vector2.Dot(p - a, ab) / l2) : 0f;
            return Vector2.Distance(p, a + ab * t);
        }

        public static Color32 C(int r, int g, int b, int a = 255) { return new Color32((byte)r, (byte)g, (byte)b, (byte)a); }

        public static Color32 Jitter(Color32 c, float amount, float h)
        {
            float k = 1f + (h - 0.5f) * 2f * amount;
            return new Color32((byte)Mathf.Clamp(c.r * k, 0, 255), (byte)Mathf.Clamp(c.g * k, 0, 255), (byte)Mathf.Clamp(c.b * k, 0, 255), c.a);
        }

        public static Color32 Mix(Color32 a, Color32 b, float t)
        {
            t = Mathf.Clamp01(t);
            return new Color32((byte)(a.r + (b.r - a.r) * t), (byte)(a.g + (b.g - a.g) * t), (byte)(a.b + (b.b - a.b) * t), (byte)(a.a + (b.a - a.a) * t));
        }

        /// <summary>Centripetal-ish Catmull-Rom through points, resampled to roughly uniform spacing.</summary>
        public static System.Collections.Generic.List<Vector2> SplineXZ(System.Collections.Generic.IList<Vector2> ctrl, float spacing)
        {
            var dense = new System.Collections.Generic.List<Vector2>();
            int n = ctrl.Count;
            for (int i = 0; i < n - 1; i++)
            {
                Vector2 p0 = ctrl[Mathf.Max(0, i - 1)], p1 = ctrl[i], p2 = ctrl[i + 1], p3 = ctrl[Mathf.Min(n - 1, i + 2)];
                int steps = Mathf.Max(4, Mathf.CeilToInt(Vector2.Distance(p1, p2) / (spacing * 0.25f)));
                for (int s = 0; s < steps; s++)
                {
                    float t = s / (float)steps;
                    dense.Add(CatmullRom(p0, p1, p2, p3, t));
                }
            }
            dense.Add(ctrl[n - 1]);
            // resample
            var outPts = new System.Collections.Generic.List<Vector2> { dense[0] };
            float acc = 0f;
            for (int i = 1; i < dense.Count; i++)
            {
                Vector2 a = dense[i - 1], b = dense[i];
                float seg = Vector2.Distance(a, b);
                while (acc + seg >= spacing)
                {
                    float need = spacing - acc;
                    float t = need / seg;
                    a = a + (b - a) * t;
                    seg = Vector2.Distance(a, b);
                    outPts.Add(a);
                    acc = 0f;
                }
                acc += seg;
            }
            if (Vector2.Distance(outPts[outPts.Count - 1], ctrl[n - 1]) > spacing * 0.3f) outPts.Add(ctrl[n - 1]);
            else outPts[outPts.Count - 1] = ctrl[n - 1];
            return outPts;
        }

        public static Vector2 CatmullRom(Vector2 p0, Vector2 p1, Vector2 p2, Vector2 p3, float t)
        {
            float t2 = t * t, t3 = t2 * t;
            return 0.5f * ((2f * p1) + (-p0 + p2) * t + (2f * p0 - 5f * p1 + 4f * p2 - p3) * t2 + (-p0 + 3f * p1 - 3f * p2 + p3) * t3);
        }
    }
}
