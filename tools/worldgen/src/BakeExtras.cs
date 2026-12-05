// The car meshes, synthesized sounds and HUD icons, baked alongside the world.
using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using Backroads;

/// <summary>The low-poly 4x4 explorer (same geometry as the Unity CarBuilder).</summary>
static class CarMeshes
{
    static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
    static readonly Color32 Paint = C(234, 118, 50), Cream = C(244, 232, 204), Black = C(40, 40, 44), Trim = C(70, 72, 78), Chrome = C(196, 200, 206);
    public const float WheelRadius = 0.44f;
    public static readonly Vector3[] Mounts =
    {
        new Vector3(-0.86f, 0.86f, 1.36f), new Vector3(0.86f, 0.86f, 1.36f),
        new Vector3(-0.86f, 0.86f, -1.3f), new Vector3(0.86f, 0.86f, -1.3f),
    };

    static void Extrude(MeshBuilder mb, Vector2[] prof, float w, Color32 side, Color32 top, float topInset = 0f)
    {
        int n = prof.Length;
        float hw = w * 0.5f;
        Vector2 c = Vector2.zero;
        foreach (var p in prof) c += p;
        c /= n;
        for (int i = 0; i < n; i++)
        {
            Vector2 a = prof[i], b = prof[(i + 1) % n];
            mb.TriOut(new Vector3(-hw, c.y, c.x), new Vector3(-hw, a.y, a.x), new Vector3(-hw, b.y, b.x), new Vector3(0, c.y, c.x), side);
            mb.TriOut(new Vector3(hw, c.y, c.x), new Vector3(hw, b.y, b.x), new Vector3(hw, a.y, a.x), new Vector3(0, c.y, c.x), side);
        }
        for (int i = 0; i < n; i++)
        {
            Vector2 a = prof[i], b = prof[(i + 1) % n];
            Vector2 e = b - a;
            Vector2 nrm = new Vector2(e.y, -e.x).normalized;
            bool isTop = nrm.y > 0.6f;
            float inset = isTop ? topInset : 0f;
            Vector3 a0 = new Vector3(-hw + inset, a.y, a.x), a1 = new Vector3(hw - inset, a.y, a.x), b0 = new Vector3(-hw + inset, b.y, b.x), b1 = new Vector3(hw - inset, b.y, b.x);
            Color32 col = isTop ? top : MathUtil.Jitter(side, 0.06f, (i * 0.37f) % 1f);
            Vector3 inside = new Vector3(0, c.y, c.x);
            mb.TriOut(a0, b0, b1, inside, col);
            mb.TriOut(a0, b1, a1, inside, col);
        }
    }

    public static object Build()
    {
        var body = new MeshBuilder();
        var glass = new MeshBuilder();
        var head = new MeshBuilder();
        var tail = new MeshBuilder();

        var lower = new[] { new Vector2(-2.08f, 0.6f), new Vector2(2.08f, 0.6f), new Vector2(2.16f, 0.88f), new Vector2(2.0f, 1.18f), new Vector2(0.62f, 1.3f), new Vector2(-2.08f, 1.3f), new Vector2(-2.15f, 0.9f) };
        Extrude(body, lower, 1.88f, Paint, Paint, 0.04f);
        body.Box(new Vector3(0, 1.02f, 0), new Vector3(1.9f, 0.12f, 4.14f), Cream, Cream, Cream);
        var cabin = new[] { new Vector2(0.62f, 1.3f), new Vector2(-0.18f, 1.92f), new Vector2(-1.96f, 1.92f), new Vector2(-2.04f, 1.3f) };
        Extrude(glass, cabin, 1.7f, C(60, 84, 104), C(60, 84, 104));
        body.Box(new Vector3(0, 1.96f, -1.07f), new Vector3(1.78f, 0.1f, 1.95f), Cream, Cream, Cream);
        body.Beam(new Vector3(-0.84f, 1.3f, 0.6f), new Vector3(-0.84f, 1.92f, -0.17f), 0.1f, Cream);
        body.Beam(new Vector3(0.84f, 1.3f, 0.6f), new Vector3(0.84f, 1.92f, -0.17f), 0.1f, Cream);
        body.Beam(new Vector3(-0.84f, 1.3f, -0.85f), new Vector3(-0.84f, 1.92f, -0.85f), 0.1f, Cream);
        body.Beam(new Vector3(0.84f, 1.3f, -0.85f), new Vector3(0.84f, 1.92f, -0.85f), 0.1f, Cream);
        body.Beam(new Vector3(-0.84f, 1.3f, -2.0f), new Vector3(-0.84f, 1.92f, -1.95f), 0.12f, Cream);
        body.Beam(new Vector3(0.84f, 1.3f, -2.0f), new Vector3(0.84f, 1.92f, -1.95f), 0.12f, Cream);
        foreach (var m in Mounts)
        {
            float sx = Mathf.Sign(m.x);
            body.Box(new Vector3(sx * 0.98f, 0.98f, m.z), new Vector3(0.22f, 0.14f, 1.25f), Black, Black, Black);
            body.Box(new Vector3(sx * 0.98f, 0.82f, m.z + 0.62f), new Vector3(0.22f, 0.36f, 0.12f), Black, Black, Black);
            body.Box(new Vector3(sx * 0.98f, 0.82f, m.z - 0.62f), new Vector3(0.22f, 0.36f, 0.12f), Black, Black, Black);
        }
        body.Box(new Vector3(0, 0.66f, 2.2f), new Vector3(2.0f, 0.28f, 0.3f), Black, Black, Black);
        body.Box(new Vector3(0, 0.66f, -2.18f), new Vector3(2.0f, 0.28f, 0.3f), Black, Black, Black);
        body.Tube(new Vector3(-0.62f, 0.66f, 2.36f), new Vector3(-0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
        body.Tube(new Vector3(0.62f, 0.66f, 2.36f), new Vector3(0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
        body.Tube(new Vector3(-0.62f, 1.18f, 2.3f), new Vector3(0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
        body.Panel(new Vector3(0, 0.98f, 2.165f), 0.9f, 0.32f, Trim, Quaternion.Euler(0, 180, 0));
        for (int k = -2; k <= 2; k++) body.Panel(new Vector3(k * 0.16f, 0.98f, 2.17f), 0.05f, 0.3f, Chrome, Quaternion.Euler(0, 180, 0));
        for (int s = -1; s <= 1; s += 2)
        {
            var face = Quaternion.Euler(0, s > 0 ? -90 : 90, 0);
            body.Panel(new Vector3(s * 0.945f, 0.95f, 0.35f), 0.03f, 0.6f, Trim, face);
            body.Panel(new Vector3(s * 0.945f, 0.95f, -0.85f), 0.03f, 0.6f, Trim, face);
            body.Panel(new Vector3(s * 0.95f, 1.12f, 0.05f), 0.22f, 0.05f, Chrome, face);
            body.Box(new Vector3(s * 1.02f, 1.42f, 0.5f), new Vector3(0.18f, 0.16f, 0.12f), Black, Black, Black);
        }
        for (int s = -1; s <= 1; s += 2) body.Tube(new Vector3(s * 0.78f, 2.12f, -1.95f), new Vector3(s * 0.78f, 2.12f, -0.2f), 0.035f, 0.035f, 5, Trim);
        for (int k = 0; k < 4; k++) body.Tube(new Vector3(-0.78f, 2.12f, -1.95f + k * 0.58f), new Vector3(0.78f, 2.12f, -1.95f + k * 0.58f), 0.03f, 0.03f, 5, Trim);
        for (int s = -1; s <= 1; s += 2) for (int k = 0; k < 2; k++) body.Box(new Vector3(s * 0.78f, 2.05f, -1.8f + k * 1.4f), new Vector3(0.06f, 0.14f, 0.06f), Trim, Trim, Trim);
        body.Box(new Vector3(0.25f, 2.33f, -0.75f), new Vector3(0.8f, 0.4f, 0.6f), C(150, 112, 70), C(150, 112, 70), C(150, 112, 70));
        body.Cylinder(new Vector3(-0.3f, 2.14f, -1.45f), 0.42f, 0.42f, 0.24f, 10, Black, C(150, 154, 160), true, false, 0f);
        body.Box(new Vector3(0, 2.06f, -0.05f), new Vector3(1.5f, 0.1f, 0.12f), Trim, Trim, Trim);
        for (int k = 0; k < 4; k++) head.Cylinder(new Vector3(-0.54f + k * 0.36f, 2.06f, 0.0f), 0.11f, 0.11f, 0.06f, 8, C(250, 246, 226), true, false, 0f);
        body.Tube(new Vector3(0.93f, 0.95f, 0.75f), new Vector3(0.93f, 1.85f, 0.2f), 0.06f, 0.06f, 6, Black);
        for (int s = -1; s <= 1; s += 2)
        {
            head.Tube(new Vector3(s * 0.66f, 0.98f, 2.12f), new Vector3(s * 0.66f, 0.98f, 2.2f), 0.16f, 0.16f, 10, C(252, 248, 230), true);
            body.Tube(new Vector3(s * 0.66f, 0.98f, 2.08f), new Vector3(s * 0.66f, 0.98f, 2.16f), 0.2f, 0.2f, 10, Chrome, true);
            body.Box(new Vector3(s * 0.9f, 0.8f, 2.12f), new Vector3(0.12f, 0.08f, 0.06f), C(250, 160, 40), C(250, 160, 40), C(250, 160, 40));
            tail.Box(new Vector3(s * 0.78f, 1.0f, -2.1f), new Vector3(0.24f, 0.22f, 0.06f), C(220, 30, 30), C(220, 30, 30), C(220, 30, 30));
        }
        body.Panel(new Vector3(0, 0.66f, 2.36f), 0.42f, 0.13f, C(250, 230, 140), Quaternion.Euler(0, 180, 0));
        body.Panel(new Vector3(0, 0.98f, -2.115f), 0.42f, 0.13f, C(250, 230, 140), Quaternion.identity);
        body.Tube(new Vector3(0.5f, 0.55f, -1.9f), new Vector3(0.5f, 0.55f, -2.25f), 0.05f, 0.05f, 6, Chrome);
        for (int s = -1; s <= 1; s += 2) body.Box(new Vector3(s * 0.86f, 0.55f, -1.85f), new Vector3(0.3f, 0.3f, 0.04f), Black, Black, Black);

        // fake light shafts in front of the headlamps
        var beams = new MeshBuilder();
        for (int s = -1; s <= 1; s += 2)
        {
            Vector3 o = new Vector3(s * 0.66f, 0.98f, 2.25f);
            Vector3 e = o + new Vector3(s * 1.2f, -0.6f, 13f);
            for (int k = 0; k < 6; k++)
            {
                float a0 = k / 6f * Mathf.PI * 2f, a1 = (k + 1) / 6f * Mathf.PI * 2f;
                Vector3 r0 = new Vector3(Mathf.Cos(a0), Mathf.Sin(a0), 0), r1 = new Vector3(Mathf.Cos(a1), Mathf.Sin(a1), 0);
                beams.Quad(o + r0 * 0.12f, e + r0 * 2.6f, e + r1 * 2.6f, o + r1 * 0.12f, C(255, 240, 210));
            }
        }

        return new Dictionary<string, object>
        {
            ["body"] = Bake.Mesh("car_body", body), ["glass"] = Bake.Mesh("car_glass", glass),
            ["head"] = Bake.Mesh("car_head", head), ["tail"] = Bake.Mesh("car_tail", tail),
            ["wheel"] = Bake.Mesh("car_wheel", Wheel()), ["beams"] = Bake.Mesh("car_beams", beams),
        };
    }

    static MeshBuilder Wheel()
    {
        var mb = new MeshBuilder();
        float R = WheelRadius, w = 0.36f;
        int sides = 14;
        Color32 tire = C(42, 42, 46), tread = C(56, 56, 60), rim = C(236, 236, 230), hub = C(150, 154, 160);
        for (int k = 0; k < sides; k++)
        {
            float a0 = k / (float)sides * Mathf.PI * 2f, a1 = (k + 1) / (float)sides * Mathf.PI * 2f;
            Vector3 d0 = new Vector3(0, Mathf.Cos(a0), Mathf.Sin(a0)), d1 = new Vector3(0, Mathf.Cos(a1), Mathf.Sin(a1));
            float r = k % 2 == 0 ? R : R - 0.03f;
            Vector3 o0 = d0 * r, o1 = d1 * r;
            Vector3 L = new Vector3(-w * 0.5f, 0, 0), Rr = new Vector3(w * 0.5f, 0, 0);
            mb.TriOut(o0 + L, o1 + L, o1 + Rr, Vector3.zero, k % 2 == 0 ? tread : tire);
            mb.TriOut(o0 + L, o1 + Rr, o0 + Rr, Vector3.zero, k % 2 == 0 ? tread : tire);
            Vector3 i0 = d0 * (R * 0.62f), i1 = d1 * (R * 0.62f);
            mb.TriOut(o0 + L, i0 + L * 0.9f, i1 + L * 0.9f, new Vector3(1, 0, 0), tire);
            mb.TriOut(o0 + L, i1 + L * 0.9f, o1 + L, new Vector3(1, 0, 0), tire);
            mb.TriOut(o0 + Rr, i1 + Rr * 0.9f, i0 + Rr * 0.9f, new Vector3(-1, 0, 0), tire);
            mb.TriOut(o0 + Rr, o1 + Rr, i1 + Rr * 0.9f, new Vector3(-1, 0, 0), tire);
            Vector3 h = new Vector3(-w * 0.5f + 0.02f, 0, 0);
            mb.TriOut(h + d0 * 0.0f, h + i0, h + i1, new Vector3(1, 0, 0), k % 4 < 2 ? rim : hub);
        }
        mb.Tube(new Vector3(-w * 0.5f - 0.05f, 0, 0), new Vector3(-w * 0.5f + 0.02f, 0, 0), 0.09f, 0.09f, 6, hub, true);
        return mb;
    }
}

/// <summary>All sound is synthesized: engine layers, tires, wind, gravel, birds, crickets, surf, cave, chime, horn, thud, splash.
/// Written as raw mono 16-bit PCM: int rate, int loop(0/1), int samples, short[samples].</summary>
static class Synth
{
    const int SR = 22050;
    static System.Random rnd = new System.Random(7);

    static void Write(string dir, string name, float[] d, bool loop)
    {
        using (var w = new BinaryWriter(File.Create(Path.Combine(dir, name + ".pcm"))))
        {
            w.Write(SR); w.Write(loop ? 1 : 0); w.Write(d.Length);
            foreach (var f in d) w.Write((short)Math.Clamp((int)Math.Round(f * 32767f), -32768, 32767));
        }
    }

    static float[] Make(float seconds, Func<int, float, float> gen)
    {
        int n = Mathf.RoundToInt(seconds * SR);
        var d = new float[n];
        for (int i = 0; i < n; i++) d[i] = gen(i, i / (float)SR);
        return d;
    }

    static float[] Seamless(float[] data)
    {
        int fade = SR / 5;
        int n = data.Length - fade;
        var o = new float[n];
        for (int i = 0; i < n; i++)
        {
            float v = data[i];
            if (i < fade) { float t = i / (float)fade; v = data[i] * t + data[n + i] * (1f - t); }
            o[i] = v;
        }
        return o;
    }

    static float Saw(float ph) { return 2f * (ph - Mathf.Floor(ph + 0.5f)); }
    static float Rn() { return (float)(rnd.NextDouble() * 2 - 1); }

    public static void WriteAll(string dir)
    {
        Directory.CreateDirectory(dir);
        Write(dir, "engine_low", Make(1f, (i, t) =>
        {
            float f = 46f;
            float s = Saw(f * t) * 0.45f + Mathf.Sin(2f * Mathf.PI * f * 2f * t) * 0.3f + Mathf.Sin(2f * Mathf.PI * f * 0.5f * t) * 0.35f;
            float pulse = Mathf.Pow(Mathf.Abs(Mathf.Sin(Mathf.PI * f * 2f * t)), 8f) * 0.5f;
            s += pulse + Rn() * 0.05f;
            return (float)Math.Tanh(s * 1.4f) * 0.5f;
        }), true);
        Write(dir, "engine_high", Make(1f, (i, t) =>
        {
            float f = 104f;
            float s = Saw(f * t) * 0.4f + Saw(f * 2f * t) * 0.2f + Mathf.Sin(2f * Mathf.PI * f * 3f * t) * 0.12f;
            s += Rn() * 0.08f;
            return (float)Math.Tanh(s * 1.6f) * 0.42f;
        }), true);
        Write(dir, "tires", Make(1f, (i, t) =>
        {
            float vib = Mathf.Sin(2f * Mathf.PI * 7f * t) * 22f;
            float s = Mathf.Sin(2f * Mathf.PI * (820f * t) + vib * 0.1f) * 0.4f + Mathf.Sin(2f * Mathf.PI * 1230f * t) * 0.15f;
            s += Rn() * 0.35f;
            return s * 0.4f;
        }), true);
        Write(dir, "wind", Seamless(Noise(3f, 0.04f, 0.6f)), true);
        Write(dir, "rumble", Seamless(Rumble(2f)), true);
        Write(dir, "birds", Birds(8f), true);
        Write(dir, "crickets", Crickets(4f), true);
        Write(dir, "waves", Seamless(Waves(8f)), true);
        Write(dir, "cave", Seamless(Noise(4f, 0.015f, 0.4f)), true);
        Write(dir, "chime", Make(1.6f, (i, t) =>
        {
            float[] notes = { 523.25f, 659.25f, 783.99f, 1046.5f };
            float s = 0f;
            for (int k = 0; k < notes.Length; k++)
            {
                float st = k * 0.13f;
                if (t < st) continue;
                float u = t - st;
                s += (Mathf.Sin(2f * Mathf.PI * notes[k] * u) + 0.3f * Mathf.Sin(2f * Mathf.PI * notes[k] * 2f * u)) * Mathf.Exp(-u * 3.2f) * 0.22f;
            }
            return s;
        }), false);
        Write(dir, "horn", Make(0.5f, (i, t) =>
        {
            float env = Mathf.Clamp01(t * 30f) * Mathf.Clamp01((0.5f - t) * 20f);
            float s = Mathf.Sign(Mathf.Sin(2f * Mathf.PI * 330f * t)) * 0.3f + Mathf.Sign(Mathf.Sin(2f * Mathf.PI * 415f * t)) * 0.25f;
            return (float)Math.Tanh(s) * env * 0.5f;
        }), false);
        Write(dir, "thud", Make(0.5f, (i, t) =>
        {
            float s = Mathf.Sin(2f * Mathf.PI * 60f * t) * 0.8f + Rn() * 0.5f;
            return s * Mathf.Exp(-t * 12f) * 0.8f;
        }), false);
        Write(dir, "splash", Make(0.8f, (i, t) => Rn() * Mathf.Exp(-t * 5f) * 0.6f), false);
    }

    static float[] Noise(float seconds, float smooth, float gain)
    {
        int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
        var d = new float[n];
        float y = 0f, y2 = 0f;
        for (int i = 0; i < n; i++)
        {
            float x = Rn();
            y += (x - y) * smooth;
            y2 += (y - y2) * smooth * 2f;
            float gust = 0.6f + 0.4f * Mathf.Sin(i / (float)SR * 0.9f) * Mathf.Sin(i / (float)SR * 0.37f + 1f);
            d[i] = y2 * gain * 9f * gust;
        }
        return d;
    }

    static float[] Rumble(float seconds)
    {
        int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
        var d = new float[n];
        float y = 0f;
        for (int i = 0; i < n; i++)
        {
            float x = Rn();
            y += (x - y) * 0.08f;
            float crunch = rnd.NextDouble() < 0.004 ? Rn() * 0.6f : 0f;
            d[i] = y * 1.4f + crunch + Mathf.Sin(2f * Mathf.PI * 38f * i / SR) * 0.1f;
        }
        return d;
    }

    static float[] Waves(float seconds)
    {
        int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
        var d = new float[n];
        float y = 0f;
        for (int i = 0; i < n; i++)
        {
            float t = i / (float)SR;
            y += (Rn() - y) * 0.05f;
            float swell = Mathf.Pow(0.5f + 0.5f * Mathf.Sin(2f * Mathf.PI * t / 8f * 2f), 2f);
            d[i] = y * (0.3f + swell * 1.6f);
        }
        return d;
    }

    static float[] Birds(float seconds)
    {
        int n = Mathf.RoundToInt(seconds * SR);
        var d = new float[n];
        for (int c = 0; c < 9; c++)
        {
            float start = (float)rnd.NextDouble() * (seconds - 1f);
            float f0 = 2400f + (float)rnd.NextDouble() * 2200f;
            int notes = 2 + rnd.Next(4);
            for (int k = 0; k < notes; k++)
            {
                float ns = start + k * (0.09f + (float)rnd.NextDouble() * 0.06f);
                float len = 0.05f + (float)rnd.NextDouble() * 0.07f;
                float sweep = ((float)rnd.NextDouble() - 0.3f) * 1800f;
                int a = Mathf.RoundToInt(ns * SR), b = Mathf.Min(n, a + Mathf.RoundToInt(len * SR));
                float ph = 0f;
                for (int i = a; i < b; i++)
                {
                    float u = (i - a) / (float)(b - a);
                    ph += (f0 + sweep * u) / SR;
                    d[i] += Mathf.Sin(2f * Mathf.PI * ph) * Mathf.Sin(Mathf.PI * u) * 0.25f;
                }
            }
        }
        return d;
    }

    static float[] Crickets(float seconds)
    {
        int n = Mathf.RoundToInt(seconds * SR);
        var d = new float[n];
        for (int i = 0; i < n; i++)
        {
            float t = i / (float)SR;
            float chirp = Mathf.Repeat(t * 2.5f, 1f) < 0.3f ? 1f : 0f;
            float trill = Mathf.Sin(2f * Mathf.PI * 30f * t) > 0f ? 1f : 0.2f;
            float tone = Mathf.Sin(2f * Mathf.PI * 4400f * t) * 0.6f + Mathf.Sin(2f * Mathf.PI * 4650f * t) * 0.3f;
            float chirp2 = Mathf.Repeat(t * 1.75f + 0.37f, 1f) < 0.22f ? 0.6f : 0f;
            d[i] = tone * (chirp * trill + chirp2 * trill) * 0.12f;
        }
        return d;
    }
}

/// <summary>HUD icons painted from signed distance functions: 128x128 alpha masks (row 0 = top).</summary>
static class Icons
{
    delegate float Sdf(float x, float y);

    static float SdCircle(float x, float y, float cx, float cy, float r) { return Mathf.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) - r; }
    static float SdBox(float x, float y, float cx, float cy, float hx, float hy, float r)
    {
        float dx = Mathf.Abs(x - cx) - hx + r, dy = Mathf.Abs(y - cy) - hy + r;
        float ox = Mathf.Max(dx, 0f), oy = Mathf.Max(dy, 0f);
        return Mathf.Sqrt(ox * ox + oy * oy) + Mathf.Min(Mathf.Max(dx, dy), 0f) - r;
    }
    static float SdSeg(float x, float y, float ax, float ay, float bx, float by, float r)
    {
        float pax = x - ax, pay = y - ay, bax = bx - ax, bay = by - ay;
        float h = Mathf.Clamp01((pax * bax + pay * bay) / (bax * bax + bay * bay));
        float dx = pax - bax * h, dy = pay - bay * h;
        return Mathf.Sqrt(dx * dx + dy * dy) - r;
    }
    static float SdTri(float x, float y, float ax, float ay, float bx, float by, float cx, float cy)
    {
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
    static float U(float a, float b) { return Mathf.Min(a, b); }
    static float Sub(float a, float b) { return Mathf.Max(a, -b); }

    static void Paint(string dir, string name, Sdf f, int size = 128, float aa = 1.5f)
    {
        var px = new byte[size * size];
        float k = size * 0.5f / aa;
        for (int row = 0; row < size; row++)
            for (int x = 0; x < size; x++)
            {
                float u = (x + 0.5f) / size * 2f - 1f, v = 1f - (row + 0.5f) / size * 2f;
                float a = Mathf.Clamp01(0.5f - f(u, v) * k);
                px[row * size + x] = (byte)(a * 255f);
            }
        using (var w = new BinaryWriter(File.Create(Path.Combine(dir, name + ".a8"))))
        {
            w.Write(size); w.Write(px);
        }
    }

    public static void WriteAll(string dir)
    {
        Directory.CreateDirectory(dir);
        Paint(dir, "left", (x, y) => SdTri(x, y, -0.62f, 0f, 0.42f, 0.62f, 0.42f, -0.62f) - 0.06f);
        Paint(dir, "right", (x, y) => SdTri(x, y, 0.62f, 0f, -0.42f, -0.62f, -0.42f, 0.62f) - 0.06f);
        Paint(dir, "camera", (x, y) => Sub(U(SdBox(x, y, -0.08f, -0.05f, 0.62f, 0.42f, 0.12f), SdBox(x, y, -0.2f, 0.42f, 0.22f, 0.12f, 0.05f)), SdCircle(x, y, -0.08f, -0.05f, 0.26f)));
        Paint(dir, "lights", (x, y) => U(U(SdCircle(x, y, -0.25f, 0f, 0.42f), SdSeg(x, y, 0.3f, 0.35f, 0.82f, 0.48f, 0.07f)), U(SdSeg(x, y, 0.3f, 0f, 0.85f, 0f, 0.07f), SdSeg(x, y, 0.3f, -0.35f, 0.82f, -0.48f, 0.07f))));
        Paint(dir, "time", (x, y) => U(Sub(SdCircle(x, y, -0.05f, 0.05f, 0.6f), SdCircle(x, y, 0.28f, 0.3f, 0.5f)), SdCircle(x, y, 0.55f, -0.55f, 0.14f)));
        Paint(dir, "map", (x, y) => U(U(SdSeg(x, y, -0.7f, -0.55f, -0.7f, 0.55f, 0.08f), SdSeg(x, y, -0.7f, 0.55f, -0.22f, 0.7f, 0.08f)),
                                     U(U(SdSeg(x, y, -0.22f, 0.7f, 0.25f, 0.55f, 0.08f), SdSeg(x, y, 0.25f, 0.55f, 0.72f, 0.7f, 0.08f)),
                                       U(U(SdSeg(x, y, 0.72f, 0.7f, 0.72f, -0.4f, 0.08f), SdSeg(x, y, 0.72f, -0.4f, 0.25f, -0.55f, 0.08f)),
                                         U(SdSeg(x, y, 0.25f, -0.55f, -0.22f, -0.4f, 0.08f), U(SdSeg(x, y, -0.22f, -0.4f, -0.7f, -0.55f, 0.08f), U(SdSeg(x, y, -0.22f, 0.7f, -0.22f, -0.4f, 0.06f), SdSeg(x, y, 0.25f, 0.55f, 0.25f, -0.55f, 0.06f))))))));
        Paint(dir, "menu", (x, y) => U(SdSeg(x, y, -0.6f, 0.45f, 0.6f, 0.45f, 0.1f), U(SdSeg(x, y, -0.6f, 0f, 0.6f, 0f, 0.1f), SdSeg(x, y, -0.6f, -0.45f, 0.6f, -0.45f, 0.1f))));
        Paint(dir, "reset", (x, y) =>
        {
            float ring = Mathf.Abs(SdCircle(x, y, 0, 0, 0.55f)) - 0.1f;
            float cut = SdBox(x, y, 0.45f, 0.35f, 0.32f, 0.3f, 0f);
            return U(Sub(ring, cut), SdTri(x, y, 0.3f, 0.75f, 0.3f, 0.2f, 0.8f, 0.48f));
        });
        Paint(dir, "horn", (x, y) => U(SdTri(x, y, -0.6f, 0.2f, 0.5f, 0.65f, 0.5f, -0.65f), SdBox(x, y, -0.62f, 0f, 0.16f, 0.22f, 0.04f)));
        Paint(dir, "arrow", (x, y) => SdTri(x, y, 0f, 0.85f, 0.55f, -0.65f, -0.55f, -0.65f) - 0.02f);
        Paint(dir, "pin", (x, y) => Sub(U(SdCircle(x, y, 0, 0.25f, 0.5f), SdTri(x, y, -0.43f, 0.0f, 0.43f, 0.0f, 0f, -0.9f)), SdCircle(x, y, 0, 0.25f, 0.2f)));
        Paint(dir, "close", (x, y) => U(SdSeg(x, y, -0.55f, -0.55f, 0.55f, 0.55f, 0.11f), SdSeg(x, y, -0.55f, 0.55f, 0.55f, -0.55f, 0.11f)));
        Paint(dir, "circle", (x, y) => SdCircle(x, y, 0, 0, 0.96f));
        Paint(dir, "ring", (x, y) => Mathf.Abs(SdCircle(x, y, 0, 0, 0.9f)) - 0.07f);
        Paint(dir, "soft", (x, y) => SdCircle(x, y, 0, 0, 0.2f), 64, 24f);
    }
}
