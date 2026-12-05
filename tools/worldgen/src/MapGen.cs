using UnityEngine;

namespace Backroads
{
    /// <summary>Paints the island map (minimap + full map) from the generated world. Pure math, runs off the main thread.</summary>
    public static class MapGen
    {
        public static Color32[] Paint(int size)
        {
            var px = new Color32[size * size];
            Vector3 sun = new Vector3(-0.5f, 0.75f, 0.45f).normalized;
            float span = World.Half * 2f;
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++)
                {
                    float wx = -World.Half + (x + 0.5f) / size * span;
                    float wz = -World.Half + (y + 0.5f) / size * span;
                    float h = World.GroundHeight(wx, wz);
                    Color32 c;
                    float wl = World.WaterLevelAt(wx, wz);
                    var lake = World.LakeAt(wx, wz, 8f);
                    if (h < wl - 0.2f)
                    {
                        float depth = Mathf.Clamp01((wl - h) / 14f);
                        c = lake != null && lake.frozen ? MathUtil.C(206, 230, 244) : MathUtil.Mix(MathUtil.C(96, 176, 206), MathUtil.C(40, 104, 150), depth);
                    }
                    else
                    {
                        Vector3 n = World.GroundNormal(wx, wz);
                        c = World.TerrainColor(wx, wz, h, n.y, 0.5f);
                        float shade = 0.62f + 0.55f * Mathf.Max(0f, Vector3.Dot(n, sun));
                        c = new Color32((byte)Mathf.Clamp(c.r * shade, 0, 255), (byte)Mathf.Clamp(c.g * shade, 0, 255), (byte)Mathf.Clamp(c.b * shade, 0, 255), 255);
                    }
                    c.a = 255;
                    px[y * size + x] = c;
                }
            // roads
            foreach (var r in Roads.All)
            {
                Color32 rc = r.kind == RoadKind.Rail ? MathUtil.C(92, 78, 70) : r.kind == RoadKind.Highway ? MathUtil.C(250, 246, 236) : r.kind == RoadKind.Gravel ? MathUtil.C(236, 214, 170) : MathUtil.C(196, 150, 104);
                float rad = r.kind == RoadKind.Highway ? 1.6f : 1.1f;
                for (int i = 0; i < r.p.Count; i++)
                {
                    if (r.span[i] == Span.Tunnel && (i / 3) % 2 == 0) continue;
                    float fx = (r.p[i].x + World.Half) / span * size, fy = (r.p[i].z + World.Half) / span * size;
                    for (int dy = -2; dy <= 2; dy++)
                        for (int dx = -2; dx <= 2; dx++)
                        {
                            if (dx * dx + dy * dy > rad * rad) continue;
                            int ix = Mathf.RoundToInt(fx) + dx, iy = Mathf.RoundToInt(fy) + dy;
                            if (ix < 0 || iy < 0 || ix >= size || iy >= size) continue;
                            px[iy * size + ix] = rc;
                        }
                }
            }
            return px;
        }

        public static Vector2 WorldToUV(Vector3 p)
        {
            float span = World.Half * 2f;
            return new Vector2((p.x + World.Half) / span, (p.z + World.Half) / span);
        }
    }
}
