using System;
using UnityEngine;

namespace Backroads
{
    /// <summary>All sound is synthesized at startup: engine layers, tires, wind, gravel, birds, crickets, surf, horn, chimes.</summary>
    public class GameAudio : MonoBehaviour
    {
        public CarController car;
        const int SR = 22050;
        AudioSource engLow, engHigh, tire, wind, rumble, birds, crickets, waves, cave, oneShot;
        AudioClip chime, horn, thud, splash;
        System.Random rnd = new System.Random(7);
        float hornHold;

        void Start()
        {
            engLow = Src("EngineLow", Loop(1f, EngineLow), 0f);
            engHigh = Src("EngineHigh", Loop(1f, EngineHigh), 0f);
            tire = Src("Tires", Loop(1f, Screech), 0f);
            wind = Src("Wind", Seamless(Noise(3f, 0.04f, 0.6f)), 0f);
            rumble = Src("Rumble", Seamless(Rumble(2f)), 0f);
            birds = Src("Birds", Birds(8f), 0f);
            crickets = Src("Crickets", Crickets(4f), 0f);
            waves = Src("Waves", Seamless(Waves(8f)), 0f);
            cave = Src("Cave", Seamless(Noise(4f, 0.015f, 0.4f)), 0f);
            oneShot = gameObject.AddComponent<AudioSource>();
            oneShot.playOnAwake = false;
            chime = Make("Chime", 1.6f, ChimeGen);
            horn = Make("Horn", 0.5f, HornGen);
            thud = Make("Thud", 0.5f, ThudGen);
            splash = Make("Splash", 0.8f, (i, t) => (float)(rnd.NextDouble() * 2 - 1) * Mathf.Exp(-t * 5f) * 0.6f);
            if (car != null)
            {
                car.Impact += i => { oneShot.PlayOneShot(thud, Mathf.Clamp01(i / 12f)); };
                car.Landed += a => { if (a > 0.4f) oneShot.PlayOneShot(thud, Mathf.Clamp01(a * 0.5f)); };
            }
        }

        AudioSource Src(string name, AudioClip clip, float vol)
        {
            var s = gameObject.AddComponent<AudioSource>();
            s.clip = clip; s.loop = true; s.volume = vol; s.playOnAwake = false; s.spatialBlend = 0f;
            s.Play();
            return s;
        }

        AudioClip Make(string name, float seconds, Func<int, float, float> gen)
        {
            int n = Mathf.RoundToInt(seconds * SR);
            var data = new float[n];
            for (int i = 0; i < n; i++) data[i] = gen(i, i / (float)SR);
            var c = AudioClip.Create(name, n, 1, SR, false);
            c.SetData(data, 0);
            return c;
        }

        AudioClip Loop(float seconds, Func<int, float, float> gen) { return Make("loop", seconds, gen); }

        /// <summary>Crossfade the tail into the head so filtered noise loops without clicks.</summary>
        AudioClip Seamless(float[] data)
        {
            int fade = SR / 5;
            int n = data.Length - fade;
            var outD = new float[n];
            for (int i = 0; i < n; i++)
            {
                float v = data[i];
                if (i < fade) { float t = i / (float)fade; v = data[i] * t + data[n + i] * (1f - t); }
                outD[i] = v;
            }
            var c = AudioClip.Create("seamless", n, 1, SR, false);
            c.SetData(outD, 0);
            return c;
        }

        static float Saw(float ph) { return 2f * (ph - Mathf.Floor(ph + 0.5f)); }

        float EngineLow(int i, float t)
        {
            float f = 46f;
            float s = Saw(f * t) * 0.45f + Mathf.Sin(2f * Mathf.PI * f * 2f * t) * 0.3f + Mathf.Sin(2f * Mathf.PI * f * 0.5f * t) * 0.35f;
            float pulse = Mathf.Pow(Mathf.Abs(Mathf.Sin(Mathf.PI * f * 2f * t)), 8f) * 0.5f;
            s += pulse + (float)(rnd.NextDouble() * 2 - 1) * 0.05f;
            return (float)Math.Tanh(s * 1.4f) * 0.5f;
        }

        float EngineHigh(int i, float t)
        {
            float f = 104f;
            float s = Saw(f * t) * 0.4f + Saw(f * 2f * t) * 0.2f + Mathf.Sin(2f * Mathf.PI * f * 3f * t) * 0.12f;
            s += (float)(rnd.NextDouble() * 2 - 1) * 0.08f;
            return (float)Math.Tanh(s * 1.6f) * 0.42f;
        }

        float Screech(int i, float t)
        {
            float vib = Mathf.Sin(2f * Mathf.PI * 7f * t) * 22f;
            float s = Mathf.Sin(2f * Mathf.PI * (820f * t) + vib * 0.1f) * 0.4f + Mathf.Sin(2f * Mathf.PI * 1230f * t) * 0.15f;
            s += (float)(rnd.NextDouble() * 2 - 1) * 0.35f;
            return s * 0.4f;
        }

        float[] Noise(float seconds, float smooth, float gain)
        {
            int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
            var d = new float[n];
            float y = 0f, y2 = 0f;
            for (int i = 0; i < n; i++)
            {
                float x = (float)(rnd.NextDouble() * 2 - 1);
                y += (x - y) * smooth;
                y2 += (y - y2) * smooth * 2f;
                float gust = 0.6f + 0.4f * Mathf.Sin(i / (float)SR * 0.9f) * Mathf.Sin(i / (float)SR * 0.37f + 1f);
                d[i] = y2 * gain * 9f * gust;
            }
            return d;
        }

        float[] Rumble(float seconds)
        {
            int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
            var d = new float[n];
            float y = 0f;
            for (int i = 0; i < n; i++)
            {
                float x = (float)(rnd.NextDouble() * 2 - 1);
                y += (x - y) * 0.08f;
                float crunch = rnd.NextDouble() < 0.004 ? (float)(rnd.NextDouble() * 2 - 1) * 0.6f : 0f;
                d[i] = y * 1.4f + crunch + Mathf.Sin(2f * Mathf.PI * 38f * i / SR) * 0.1f;
            }
            return d;
        }

        float[] Waves(float seconds)
        {
            int n = Mathf.RoundToInt((seconds + 0.2f) * SR);
            var d = new float[n];
            float y = 0f;
            for (int i = 0; i < n; i++)
            {
                float t = i / (float)SR;
                float x = (float)(rnd.NextDouble() * 2 - 1);
                y += (x - y) * 0.05f;
                float swell = Mathf.Pow(0.5f + 0.5f * Mathf.Sin(2f * Mathf.PI * t / 8f * 2f), 2f);
                d[i] = y * (0.3f + swell * 1.6f);
            }
            return d;
        }

        AudioClip Birds(float seconds)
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
            var clip = AudioClip.Create("birds", n, 1, SR, false);
            clip.SetData(d, 0);
            return clip;
        }

        AudioClip Crickets(float seconds)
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
            var clip = AudioClip.Create("crickets", n, 1, SR, false);
            clip.SetData(d, 0);
            return clip;
        }

        float ChimeGen(int i, float t)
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
        }

        float HornGen(int i, float t)
        {
            float env = Mathf.Clamp01(t * 30f) * Mathf.Clamp01((0.5f - t) * 20f);
            float s = Mathf.Sign(Mathf.Sin(2f * Mathf.PI * 330f * t)) * 0.3f + Mathf.Sign(Mathf.Sin(2f * Mathf.PI * 415f * t)) * 0.25f;
            return (float)Math.Tanh(s) * env * 0.5f;
        }

        float ThudGen(int i, float t)
        {
            float s = Mathf.Sin(2f * Mathf.PI * 60f * t) * 0.8f + (float)(rnd.NextDouble() * 2 - 1) * 0.5f;
            return s * Mathf.Exp(-t * 12f) * 0.8f;
        }

        public void Chime() { if (oneShot != null) oneShot.PlayOneShot(chime, 0.9f); }
        public void Horn() { if (oneShot != null && hornHold <= 0f) { oneShot.PlayOneShot(horn, 0.9f); hornHold = 0.45f; } }
        public void Splash() { if (oneShot != null) oneShot.PlayOneShot(splash, 0.6f); }

        void Update()
        {
            AudioListener.volume = Settings.Sound ? 1f : 0f;
            hornHold -= Time.deltaTime;
            if (car == null) return;
            float dt = Time.deltaTime;
            float rpm = car.Rpm;
            float thr = Mathf.Max(car.throttleIn, car.brakeIn * (car.Reversing ? 1f : 0f));
            float hiMix = Mathf.InverseLerp(2600f, 4800f, rpm);
            engLow.pitch = Mathf.Clamp(rpm / 1350f, 0.5f, 2.9f);
            engHigh.pitch = Mathf.Clamp(rpm / 3100f, 0.6f, 2.6f);
            float load = 0.55f + thr * 0.45f;
            engLow.volume = Mathf.Lerp(engLow.volume, (1f - hiMix * 0.7f) * 0.55f * load, dt * 8f);
            engHigh.volume = Mathf.Lerp(engHigh.volume, hiMix * 0.42f * load, dt * 8f);

            bool hard = car.MainSurface == Surface.Asphalt || car.MainSurface == Surface.Concrete;
            float spd = Mathf.Abs(car.Speed);
            float squeal = car.WheelsDown > 0 && hard ? car.Slip : 0f;
            tire.volume = Mathf.Lerp(tire.volume, squeal * 0.5f, dt * 10f);
            tire.pitch = 0.9f + Mathf.Clamp01(spd / 30f) * 0.25f;
            wind.volume = Mathf.Lerp(wind.volume, Mathf.Clamp01(spd / 40f) * 0.5f + 0.05f, dt * 3f);
            wind.pitch = 0.8f + Mathf.Clamp01(spd / 40f) * 0.6f;
            float rough = car.WheelsDown > 0 && !hard ? Mathf.Clamp01(spd / 18f) : 0f;
            rumble.volume = Mathf.Lerp(rumble.volume, rough * 0.45f + (car.InWater ? 0.3f : 0f), dt * 6f);
            rumble.pitch = 0.7f + Mathf.Clamp01(spd / 25f) * 0.6f;

            // ambience by place and time
            float night = Game.I != null && Game.I.sky != null ? Game.I.sky.Night : 0f;
            Vector3 p = car.transform.position;
            var w = World.Weights(p.x, p.z);
            bool inside = car.InTunnel;
            float green = Mathf.Clamp01(w.forest + w.meadow + w.farm + w.alpine * 0.6f);
            birds.volume = Mathf.Lerp(birds.volume, inside ? 0f : (1f - night) * green * 0.32f, dt);
            crickets.volume = Mathf.Lerp(crickets.volume, inside ? 0f : night * Mathf.Clamp01(green + w.desert * 0.5f) * 0.28f, dt);
            float coast = Mathf.Clamp01(1f - (World.CoastRadius(p.x, p.z) - new Vector2(p.x, p.z).magnitude) / 120f);
            waves.volume = Mathf.Lerp(waves.volume, inside ? 0f : coast * 0.5f, dt);
            cave.volume = Mathf.Lerp(cave.volume, inside ? 0.35f : 0f, dt * 2f);
        }
    }
}
