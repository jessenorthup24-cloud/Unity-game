using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public enum TubeStyle { Road, Crystal, Mine, Ice }

    /// <summary>A tunnel or cave: a sealed rock pipe with its own floor, cut through the heightfield.</summary>
    public class Tube
    {
        public string name;
        public TubeStyle style;
        public List<Vector3> path = new List<Vector3>();   // floor centerline (y = floor surface)
        public List<Vector2> dir = new List<Vector2>();    // xz tangent
        public List<float> halfW = new List<float>();
        public List<float> ceil = new List<float>();       // ceiling height above floor at the center
        public bool openStart = true, openEnd = true;
        public float shell = 2.4f;
        public Vector2 min, max;
        public float[] along;
        public float length;

        public void Finish()
        {
            min = new Vector2(float.MaxValue, float.MaxValue); max = new Vector2(float.MinValue, float.MinValue);
            dir.Clear();
            along = new float[path.Count];
            for (int i = 0; i < path.Count; i++)
            {
                Vector3 a = path[Mathf.Max(0, i - 1)], b = path[Mathf.Min(path.Count - 1, i + 1)];
                dir.Add(new Vector2(b.x - a.x, b.z - a.z).normalized);
                float pad = halfW[i] + shell + 6f;
                min = Vector2.Min(min, new Vector2(path[i].x - pad, path[i].z - pad));
                max = Vector2.Max(max, new Vector2(path[i].x + pad, path[i].z + pad));
                if (i > 0) along[i] = along[i - 1] + Vector2.Distance(new Vector2(path[i].x, path[i].z), new Vector2(path[i - 1].x, path[i - 1].z));
            }
            length = along[path.Count - 1];
        }

        public float SpringFrac { get { return style == TubeStyle.Road ? 0.36f : style == TubeStyle.Mine ? 0.55f : 0.25f; } }

        /// <summary>Projects xz onto the centerline. Returns lateral distance, fills along-distance and interpolated profile.</summary>
        public float Project(Vector2 p, out float s, out float floorY, out float hw, out float c, out int seg)
        {
            float best = float.MaxValue; s = 0; floorY = 0; hw = 0; c = 0; seg = 0;
            for (int i = 0; i < path.Count - 1; i++)
            {
                Vector2 a = new Vector2(path[i].x, path[i].z), b = new Vector2(path[i + 1].x, path[i + 1].z);
                float d = MathUtil.DistToSegment(p, a, b, out float t);
                if (d < best)
                {
                    best = d; seg = i;
                    s = along[i] + (along[i + 1] - along[i]) * t;
                    floorY = Mathf.LerpUnclamped(path[i].y, path[i + 1].y, t);
                    hw = Mathf.LerpUnclamped(halfW[i], halfW[i + 1], t);
                    c = Mathf.LerpUnclamped(ceil[i], ceil[i + 1], t);
                }
            }
            // beyond the ends: distance from the end point counts along the axis
            return best;
        }

        public bool InsideVolume(Vector3 p, float lateralPad, float topPad)
        {
            if (p.x < min.x || p.x > max.x || p.z < min.y || p.z > max.y) return false;
            float lat = Project(new Vector2(p.x, p.z), out float s, out float fy, out float hw, out float c, out int seg);
            float sMin = openStart ? 0.4f : -hw - 2f;
            float sMax = openEnd ? length - 0.4f : length + hw + 2f;
            if (s < sMin || s > sMax) return false;
            if (lat > hw + shell + lateralPad) return false;
            return p.y > fy - 2.5f && p.y < fy + c + shell + topPad;
        }

        /// <summary>True when a point (e.g. the car) is inside the open interior.</summary>
        public bool InsideInterior(Vector3 p)
        {
            if (p.x < min.x || p.x > max.x || p.z < min.y || p.z > max.y) return false;
            float lat = Project(new Vector2(p.x, p.z), out float s, out float fy, out float hw, out float c, out int seg);
            if (s < 0.5f || s > length - 0.5f) return false;
            return lat < hw + 0.5f && p.y > fy - 1.5f && p.y < fy + c;
        }

        public float Depth01(Vector3 p)
        {
            Project(new Vector2(p.x, p.z), out float s, out float fy, out float hw, out float c, out int seg);
            float fromStart = openStart ? s : 999f, fromEnd = openEnd ? length - s : 999f;
            return Mathf.Clamp01(Mathf.Min(fromStart, fromEnd) / 25f);
        }
    }

    public static class Tubes
    {
        public static readonly List<Tube> All = new List<Tube>();

        public static void Clear() { All.Clear(); }

        public static Tube At(Vector3 p)
        {
            for (int i = 0; i < All.Count; i++) if (All[i].InsideInterior(p)) return All[i];
            return null;
        }

        public static void ApplyToTerrain()
        {
            foreach (var t in All)
            {
                // 1. raise ground behind each open portal so the facade sits in a hillside
                if (t.openStart) RaiseBehind(t, 0, true);
                if (t.openEnd) RaiseBehind(t, t.path.Count - 1, false);
            }
            // 2. punch holes where terrain triangles intersect a tube
            foreach (var t in All)
            {
                int i0 = Mathf.Clamp(Mathf.FloorToInt((t.min.x + World.Half) / World.Cell) - 1, 0, World.N - 1);
                int i1 = Mathf.Clamp(Mathf.CeilToInt((t.max.x + World.Half) / World.Cell) + 1, 0, World.N - 1);
                int j0 = Mathf.Clamp(Mathf.FloorToInt((t.min.y + World.Half) / World.Cell) - 1, 0, World.N - 1);
                int j1 = Mathf.Clamp(Mathf.CeilToInt((t.max.y + World.Half) / World.Cell) + 1, 0, World.N - 1);
                var tri = new Vector3[3];
                for (int j = j0; j <= j1; j++)
                    for (int i = i0; i <= i1; i++)
                        for (int k = 0; k < 2; k++)
                        {
                            World.TriangleVerts(i, j, k, tri);
                            if (!TriInside(t, tri)) continue;
                            int ti = (j * World.N + i) * 2 + k;
                            // a steep cliff triangle that dips into the cave but towers over it keeps its upper
                            // part; removing it whole leaves a window in the cliff above the rock shell
                            float yc = float.MinValue, top = Mathf.Max(tri[0].y, Mathf.Max(tri[1].y, tri[2].y));
                            for (int v = 0; v <= 3; v++)
                            {
                                Vector3 q = v < 3 ? tri[v] : (tri[0] + tri[1] + tri[2]) / 3f;
                                t.Project(new Vector2(q.x, q.z), out float s, out float fy, out float hw, out float c, out int seg);
                                yc = Mathf.Max(yc, fy + c + t.shell * 0.55f);
                            }
                            if (top > yc + 1.2f && !World.Hole[ti])
                            {
                                World.HoleClip[ti] = World.HoleClip.TryGetValue(ti, out float old) ? Mathf.Max(old, yc) : yc;
                            }
                            else
                            {
                                World.Hole[ti] = true;
                                World.HoleClip.Remove(ti);
                            }
                        }
            }
        }

        static bool TriInside(Tube t, Vector3[] tri)
        {
            Vector3 c = (tri[0] + tri[1] + tri[2]) / 3f;
            if (t.InsideVolume(c, 1.0f, 1.0f)) return true;
            for (int a = 0; a < 3; a++)
            {
                if (t.InsideVolume(tri[a], 0.5f, 0.8f)) return true;
                Vector3 m = (tri[a] + tri[(a + 1) % 3]) * 0.5f;
                if (t.InsideVolume(m, 0.8f, 0.8f)) return true;
                Vector3 q = (tri[a] + c) * 0.5f;
                if (t.InsideVolume(q, 0.8f, 0.8f)) return true;
            }
            return false;
        }

        public static float FacadeHalfWidth(Tube t, int idx) { return t.halfW[idx] + (t.style == TubeStyle.Road ? 9f : 6.5f); }
        public static float FacadeTop(Tube t, int idx) { return t.ceil[idx] + (t.style == TubeStyle.Road ? 5.5f : 4.5f); }

        static void RaiseBehind(Tube t, int idx, bool start)
        {
            Vector3 P = t.path[idx];
            Vector2 D = start ? t.dir[idx] : -t.dir[idx];
            Vector2 L = new Vector2(-D.y, D.x);
            float fw = FacadeHalfWidth(t, idx) + 2f;
            float top = P.y + FacadeTop(t, idx) - 0.8f;
            for (int j = 0; j < World.V; j++)
            {
                float z = World.GZ(j);
                if (Mathf.Abs(z - P.z) > 40f) continue;
                for (int i = 0; i < World.V; i++)
                {
                    float x = World.GX(i);
                    if (Mathf.Abs(x - P.x) > 40f) continue;
                    Vector2 rel = new Vector2(x - P.x, z - P.z);
                    float a = Vector2.Dot(rel, D), l = Mathf.Abs(Vector2.Dot(rel, L));
                    if (a < 0.6f || a > World.Cell * 2.6f || l > fw) continue;
                    int vi = World.Vi(i, j);
                    float target = top - Mathf.Max(0f, l - fw + 6f) * 0.4f;
                    World.Height[vi] = Mathf.Max(World.Height[vi], target);
                }
            }
        }
    }

    /// <summary>Hand-placed caves: Crystal Cave (through Table Mesa), Lucky Strike Mine, Blue Ice Cave.</summary>
    public static class Caves
    {
        public static Tube Crystal, Mine, Ice;

        public static void Define()
        {
            Crystal = Make("Crystal Cave", TubeStyle.Crystal, true,
                new Vector2(-552f, -490f), new Vector2(-540f, -480f), new Vector2(-505f, -458f), new Vector2(-470f, -450f),
                new Vector2(-440f, -422f), new Vector2(-418f, -402f), new Vector2(-405f, -392f), new Vector2(-394f, -384f));
            Mine = Make("Lucky Strike Mine", TubeStyle.Mine, false,
                new Vector2(-528f, -293f), new Vector2(-540f, -292f), new Vector2(-566f, -293f), new Vector2(-596f, -289f));
            Ice = Make("Blue Ice Cave", TubeStyle.Ice, false,
                new Vector2(299f, 455f), new Vector2(298f, 466f), new Vector2(294f, 496f), new Vector2(302f, 530f));
        }

        /// <summary>pts[0] is a point just outside the entrance; pts[1] is the entrance. For through-caves the last point is outside the exit.</summary>
        static Tube Make(string name, TubeStyle style, bool through, params Vector2[] pts)
        {
            var t = new Tube { name = name, style = style, openStart = true, openEnd = through };
            var ctrl = new List<Vector2>();
            int last = through ? pts.Length - 2 : pts.Length - 1;
            for (int i = 1; i <= last; i++) ctrl.Add(pts[i]);
            var samples = MathUtil.SplineXZ(ctrl, 2f);
            float y0 = World.NaturalHeight(pts[0].x, pts[0].y);
            float y1 = through ? World.NaturalHeight(pts[pts.Length - 1].x, pts[pts.Length - 1].y) : y0 - 1.0f;
            float total = 0f;
            for (int i = 1; i < samples.Count; i++) total += Vector2.Distance(samples[i], samples[i - 1]);
            float acc = 0f;
            var rng = new Rng(name.Length * 977);
            for (int i = 0; i < samples.Count; i++)
            {
                if (i > 0) acc += Vector2.Distance(samples[i], samples[i - 1]);
                float u = total > 0 ? acc / total : 0f;
                float y = Mathf.Lerp(y0, y1, u);
                float hw, c;
                switch (style)
                {
                    case TubeStyle.Crystal:
                        {
                            float chamber = Mathf.Exp(-Mathf.Pow((u - 0.5f) / 0.13f, 2f));
                            hw = 6.2f + Noise.Fbm(u * 9f, 3.3f, 2) * 1.6f + chamber * 7f;
                            c = 7.2f + Noise.Fbm(u * 7f, 8.1f, 2) * 1.2f + chamber * 5f;
                            break;
                        }
                    case TubeStyle.Mine:
                        {
                            float chamber = MathUtil.Smoothstep(0.72f, 0.95f, u);
                            hw = 3.8f + chamber * 3.2f;
                            c = 4.8f + chamber * 1.6f;
                            break;
                        }
                    default:
                        {
                            float chamber = MathUtil.Smoothstep(0.45f, 0.9f, u);
                            hw = 6.4f + Noise.Fbm(u * 8f, 1.7f, 2) * 1.2f + chamber * 7.5f;
                            c = 7.5f + chamber * 5.5f;
                            break;
                        }
                }
                t.path.Add(new Vector3(samples[i].x, y, samples[i].y));
                t.halfW.Add(hw);
                t.ceil.Add(c);
            }
            t.Finish();
            Tubes.All.Add(t);
            return t;
        }
    }
}
