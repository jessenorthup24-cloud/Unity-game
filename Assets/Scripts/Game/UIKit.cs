using System;
using UnityEngine;
using UnityEngine.UI;

namespace Backroads
{
    /// <summary>uGUI helpers with procedurally painted sprites (no texture assets needed).</summary>
    public static class UIKit
    {
        static Font font;
        static Sprite sCircle, sRounded, sRect, sRing, sSoft;
        public static Font Font { get { if (font == null) font = Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf"); return font; } }

        public static Canvas MakeCanvas(GameObject go, int order)
        {
            var c = go.AddComponent<Canvas>();
            c.renderMode = RenderMode.ScreenSpaceOverlay;
            c.sortingOrder = order;
            c.pixelPerfect = false;
            var sc = go.AddComponent<CanvasScaler>();
            sc.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            sc.referenceResolution = new Vector2(1920, 1080);
            sc.screenMatchMode = CanvasScaler.ScreenMatchMode.MatchWidthOrHeight;
            sc.matchWidthOrHeight = 1f;
            return c;
        }

        // ---------------------------------------------------------------- painting
        public delegate float Sdf(float x, float y);   // coordinates in [-1, 1], negative inside

        public static Texture2D Paint(int size, Sdf sdf, float aa = 1.5f)
        {
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false);
            tex.wrapMode = TextureWrapMode.Clamp;
            tex.filterMode = FilterMode.Bilinear;
            var px = new Color32[size * size];
            float k = size * 0.5f / aa;
            for (int y = 0; y < size; y++)
                for (int x = 0; x < size; x++)
                {
                    float u = (x + 0.5f) / size * 2f - 1f, v = (y + 0.5f) / size * 2f - 1f;
                    float d = sdf(u, v);
                    float a = Mathf.Clamp01(0.5f - d * k);
                    px[y * size + x] = new Color32(255, 255, 255, (byte)(a * 255f));
                }
            tex.SetPixels32(px);
            tex.Apply(false, true);
            return tex;
        }

        public static Sprite ToSprite(Texture2D t, float border = 0f)
        {
            return Sprite.Create(t, new Rect(0, 0, t.width, t.height), new Vector2(0.5f, 0.5f), 100f, 0, SpriteMeshType.FullRect, new Vector4(border, border, border, border));
        }

        public static float SdCircle(float x, float y, float cx, float cy, float r) { return Mathf.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) - r; }
        public static float SdBox(float x, float y, float cx, float cy, float hx, float hy, float r)
        {
            float dx = Mathf.Abs(x - cx) - hx + r, dy = Mathf.Abs(y - cy) - hy + r;
            float ox = Mathf.Max(dx, 0f), oy = Mathf.Max(dy, 0f);
            return Mathf.Sqrt(ox * ox + oy * oy) + Mathf.Min(Mathf.Max(dx, dy), 0f) - r;
        }
        public static float SdSeg(float x, float y, float ax, float ay, float bx, float by, float r)
        {
            float pax = x - ax, pay = y - ay, bax = bx - ax, bay = by - ay;
            float h = Mathf.Clamp01((pax * bax + pay * bay) / (bax * bax + bay * bay));
            float dx = pax - bax * h, dy = pay - bay * h;
            return Mathf.Sqrt(dx * dx + dy * dy) - r;
        }
        public static float SdTri(float x, float y, float ax, float ay, float bx, float by, float cx, float cy)
        {
            // signed distance to a triangle (approximate: max of edge half-planes)
            float e0 = Edge(x, y, ax, ay, bx, by), e1 = Edge(x, y, bx, by, cx, cy), e2 = Edge(x, y, cx, cy, ax, ay);
            float cross = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
            if (cross < 0f) { e0 = -e0; e1 = -e1; e2 = -e2; }
            return Mathf.Max(e0, Mathf.Max(e1, e2));
        }
        static float Edge(float x, float y, float ax, float ay, float bx, float by)
        {
            float nx = by - ay, ny = -(bx - ax);
            float l = Mathf.Sqrt(nx * nx + ny * ny);
            return ((x - ax) * nx + (y - ay) * ny) / l;
        }
        public static float Union(float a, float b) { return Mathf.Min(a, b); }
        public static float Sub(float a, float b) { return Mathf.Max(a, -b); }

        public static Sprite Circle() { if (sCircle == null) sCircle = ToSprite(Paint(128, (x, y) => SdCircle(x, y, 0, 0, 0.96f))); return sCircle; }
        public static Sprite Ring() { if (sRing == null) sRing = ToSprite(Paint(128, (x, y) => Mathf.Abs(SdCircle(x, y, 0, 0, 0.9f)) - 0.07f)); return sRing; }
        public static Sprite Rounded() { if (sRounded == null) sRounded = ToSprite(Paint(64, (x, y) => SdBox(x, y, 0, 0, 0.97f, 0.97f, 0.7f)), 22f); return sRounded; }
        public static Sprite Rect()
        {
            if (sRect == null)
            {
                var t = new Texture2D(4, 4, TextureFormat.RGBA32, false);
                var px = new Color32[16];
                for (int i = 0; i < 16; i++) px[i] = new Color32(255, 255, 255, 255);
                t.SetPixels32(px); t.Apply(false, true);
                sRect = ToSprite(t);
            }
            return sRect;
        }
        public static Sprite Soft() { if (sSoft == null) sSoft = ToSprite(Paint(128, (x, y) => SdCircle(x, y, 0, 0, 0.2f), 60f)); return sSoft; }

        public static Sprite Icon(string kind)
        {
            Sdf f;
            switch (kind)
            {
                case "left": f = (x, y) => SdTri(x, y, -0.62f, 0f, 0.42f, 0.62f, 0.42f, -0.62f) - 0.06f; break;
                case "right": f = (x, y) => SdTri(x, y, 0.62f, 0f, -0.42f, -0.62f, -0.42f, 0.62f) - 0.06f; break;
                case "camera":
                    f = (x, y) => Sub(Union(SdBox(x, y, -0.08f, -0.05f, 0.62f, 0.42f, 0.12f), SdBox(x, y, -0.2f, 0.42f, 0.22f, 0.12f, 0.05f)), SdCircle(x, y, -0.08f, -0.05f, 0.26f));
                    break;
                case "lights":
                    f = (x, y) => Union(Union(SdCircle(x, y, -0.25f, 0f, 0.42f), SdSeg(x, y, 0.3f, 0.35f, 0.82f, 0.48f, 0.07f)), Union(SdSeg(x, y, 0.3f, 0f, 0.85f, 0f, 0.07f), SdSeg(x, y, 0.3f, -0.35f, 0.82f, -0.48f, 0.07f)));
                    break;
                case "time":
                    f = (x, y) => Union(Sub(SdCircle(x, y, -0.05f, 0.05f, 0.6f), SdCircle(x, y, 0.28f, 0.3f, 0.5f)), SdCircle(x, y, 0.55f, -0.55f, 0.14f));
                    break;
                case "map":
                    f = (x, y) => Union(Union(SdSeg(x, y, -0.7f, -0.55f, -0.7f, 0.55f, 0.08f), SdSeg(x, y, -0.7f, 0.55f, -0.22f, 0.7f, 0.08f)),
                                        Union(Union(SdSeg(x, y, -0.22f, 0.7f, 0.25f, 0.55f, 0.08f), SdSeg(x, y, 0.25f, 0.55f, 0.72f, 0.7f, 0.08f)),
                                              Union(Union(SdSeg(x, y, 0.72f, 0.7f, 0.72f, -0.4f, 0.08f), SdSeg(x, y, 0.72f, -0.4f, 0.25f, -0.55f, 0.08f)),
                                                    Union(SdSeg(x, y, 0.25f, -0.55f, -0.22f, -0.4f, 0.08f), Union(SdSeg(x, y, -0.22f, -0.4f, -0.7f, -0.55f, 0.08f), Union(SdSeg(x, y, -0.22f, 0.7f, -0.22f, -0.4f, 0.06f), SdSeg(x, y, 0.25f, 0.55f, 0.25f, -0.55f, 0.06f)))))));
                    break;
                case "menu":
                    f = (x, y) => Union(SdSeg(x, y, -0.6f, 0.45f, 0.6f, 0.45f, 0.1f), Union(SdSeg(x, y, -0.6f, 0f, 0.6f, 0f, 0.1f), SdSeg(x, y, -0.6f, -0.45f, 0.6f, -0.45f, 0.1f)));
                    break;
                case "reset":
                    f = (x, y) =>
                    {
                        float ring = Mathf.Abs(SdCircle(x, y, 0, 0, 0.55f)) - 0.1f;
                        float cut = SdBox(x, y, 0.45f, 0.35f, 0.32f, 0.3f, 0f);
                        return Union(Sub(ring, cut), SdTri(x, y, 0.3f, 0.75f, 0.3f, 0.2f, 0.8f, 0.48f));
                    };
                    break;
                case "horn":
                    f = (x, y) => Union(SdTri(x, y, -0.6f, 0.2f, 0.5f, 0.65f, 0.5f, -0.65f), SdBox(x, y, -0.62f, 0f, 0.16f, 0.22f, 0.04f));
                    break;
                case "arrow":
                    f = (x, y) => SdTri(x, y, 0f, 0.85f, 0.55f, -0.65f, -0.55f, -0.65f) - 0.02f;
                    break;
                case "pin":
                    f = (x, y) => Sub(Union(SdCircle(x, y, 0, 0.25f, 0.5f), SdTri(x, y, -0.43f, 0.0f, 0.43f, 0.0f, 0f, -0.9f)), SdCircle(x, y, 0, 0.25f, 0.2f));
                    break;
                case "close":
                    f = (x, y) => Union(SdSeg(x, y, -0.55f, -0.55f, 0.55f, 0.55f, 0.11f), SdSeg(x, y, -0.55f, 0.55f, 0.55f, -0.55f, 0.11f));
                    break;
                default: f = (x, y) => SdCircle(x, y, 0, 0, 0.8f); break;
            }
            return ToSprite(Paint(128, f));
        }

        // ---------------------------------------------------------------- widgets
        public static Image Img(Transform parent, string name, Sprite s, Color c)
        {
            var go = new GameObject(name, typeof(RectTransform));
            go.transform.SetParent(parent, false);
            var img = go.AddComponent<Image>();
            img.sprite = s;
            img.color = c;
            img.raycastTarget = false;
            if (s != null && s.border.sqrMagnitude > 0f) img.type = Image.Type.Sliced;
            return img;
        }

        public static Text Label(Transform parent, string text, int size, TextAnchor anchor, Color c)
        {
            var go = new GameObject("Text", typeof(RectTransform));
            go.transform.SetParent(parent, false);
            var t = go.AddComponent<Text>();
            t.font = Font;
            t.text = text;
            t.fontSize = size;
            t.alignment = anchor;
            t.color = c;
            t.raycastTarget = false;
            t.horizontalOverflow = HorizontalWrapMode.Wrap;
            t.verticalOverflow = VerticalWrapMode.Overflow;
            var sh = go.AddComponent<Shadow>();
            sh.effectColor = new Color(0, 0, 0, 0.45f);
            sh.effectDistance = new Vector2(2, -2);
            return t;
        }

        public static void Place(RectTransform rt, Vector2 anchor, Vector2 pos, Vector2 size)
        {
            rt.anchorMin = anchor; rt.anchorMax = anchor; rt.pivot = new Vector2(0.5f, 0.5f);
            rt.anchoredPosition = pos; rt.sizeDelta = size;
        }

        public static void Stretch(RectTransform rt)
        {
            rt.anchorMin = Vector2.zero; rt.anchorMax = Vector2.one; rt.pivot = new Vector2(0.5f, 0.5f);
            rt.offsetMin = Vector2.zero; rt.offsetMax = Vector2.zero;
        }

        public static RectTransform Panel(Transform parent, string name)
        {
            var go = new GameObject(name, typeof(RectTransform));
            go.transform.SetParent(parent, false);
            return (RectTransform)go.transform;
        }
    }
}
