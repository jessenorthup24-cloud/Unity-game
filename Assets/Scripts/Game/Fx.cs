using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads
{
    /// <summary>Particle factories.</summary>
    public static class Fx
    {
        public static ParticleSystem NewSystem(string name, Transform parent, Material mat, int max)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            var ps = go.AddComponent<ParticleSystem>();
            ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);
            var main = ps.main;
            main.playOnAwake = false;
            main.loop = true;
            main.maxParticles = max;
            main.simulationSpace = ParticleSystemSimulationSpace.World;
            main.scalingMode = ParticleSystemScalingMode.Hierarchy;
            var r = go.GetComponent<ParticleSystemRenderer>();
            r.sharedMaterial = mat;
            r.renderMode = ParticleSystemRenderMode.Billboard;
            r.shadowCastingMode = ShadowCastingMode.Off;
            r.receiveShadows = false;
            r.sortingFudge = 0f;
            return ps;
        }

        static Gradient Fade(Color c0, Color c1, float a0, float a1)
        {
            var g = new Gradient();
            g.SetKeys(new[] { new GradientColorKey(c0, 0f), new GradientColorKey(c1, 1f) },
                      new[] { new GradientAlphaKey(0f, 0f), new GradientAlphaKey(a0, 0.12f), new GradientAlphaKey(a1, 0.6f), new GradientAlphaKey(0f, 1f) });
            return g;
        }

        public static ParticleSystem MakeEmitter(Emitter e, Transform parent)
        {
            ParticleSystem ps;
            switch (e.kind)
            {
                case EmitterKind.Fire:
                    {
                        ps = NewSystem("Fire", parent, Mats.Spark, 60);
                        var main = ps.main;
                        main.startLifetime = new ParticleSystem.MinMaxCurve(0.5f, 1.1f);
                        main.startSpeed = new ParticleSystem.MinMaxCurve(0.6f, 1.6f);
                        main.startSize = new ParticleSystem.MinMaxCurve(0.35f, 0.8f);
                        main.startColor = new ParticleSystem.MinMaxGradient(new Color(1f, 0.6f, 0.2f, 0.9f), new Color(1f, 0.85f, 0.4f, 0.9f));
                        var em = ps.emission; em.rateOverTime = 28f;
                        var sh = ps.shape; sh.shapeType = ParticleSystemShapeType.Cone; sh.angle = 10f; sh.radius = 0.3f;
                        sh.rotation = new Vector3(-90f, 0, 0);
                        var col = ps.colorOverLifetime; col.enabled = true; col.color = Fade(new Color(1f, 0.8f, 0.4f), new Color(0.9f, 0.2f, 0.05f), 1f, 0.6f);
                        var sz = ps.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0, 1f, 1, 0.2f));
                        // embers
                        var smoke = NewSystem("FireSmoke", ps.transform, Mats.Smoke, 30);
                        var m2 = smoke.main; m2.startLifetime = 4f; m2.startSpeed = 0.8f; m2.startSize = new ParticleSystem.MinMaxCurve(0.6f, 1.4f); m2.startColor = new Color(0.5f, 0.5f, 0.5f, 0.35f);
                        var e2 = smoke.emission; e2.rateOverTime = 4f;
                        var s2 = smoke.shape; s2.shapeType = ParticleSystemShapeType.Cone; s2.angle = 6f; s2.radius = 0.2f; s2.rotation = new Vector3(-90f, 0, 0);
                        smoke.transform.localPosition = new Vector3(0, 1.2f, 0);
                        var c2 = smoke.colorOverLifetime; c2.enabled = true; c2.color = Fade(Color.white, Color.gray, 0.5f, 0.3f);
                        var z2 = smoke.sizeOverLifetime; z2.enabled = true; z2.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0, 0.6f, 1, 2.2f));
                        break;
                    }
                case EmitterKind.Mist:
                    {
                        ps = NewSystem("Mist", parent, Mats.Smoke, 40);
                        var main = ps.main; main.startLifetime = 3f; main.startSpeed = 1.5f; main.startSize = new ParticleSystem.MinMaxCurve(2f, 4f); main.startColor = new Color(1f, 1f, 1f, 0.25f);
                        var em = ps.emission; em.rateOverTime = 8f;
                        var sh = ps.shape; sh.shapeType = ParticleSystemShapeType.Sphere; sh.radius = 2f;
                        break;
                    }
                default:
                    {
                        ps = NewSystem("Smoke", parent, Mats.Smoke, 40);
                        var main = ps.main;
                        main.startLifetime = new ParticleSystem.MinMaxCurve(5f, 8f);
                        main.startSpeed = new ParticleSystem.MinMaxCurve(0.6f, 1.1f);
                        main.startSize = new ParticleSystem.MinMaxCurve(0.8f * e.scale, 1.6f * e.scale);
                        main.startColor = new Color(0.86f, 0.86f, 0.88f, 0.4f);
                        main.startRotation = new ParticleSystem.MinMaxCurve(0f, 6.28f);
                        var em = ps.emission; em.rateOverTime = 2.5f;
                        var sh = ps.shape; sh.shapeType = ParticleSystemShapeType.Cone; sh.angle = 5f; sh.radius = 0.15f;
                        sh.rotation = new Vector3(-90f, 0, 0);
                        var vel = ps.velocityOverLifetime; vel.enabled = true; vel.space = ParticleSystemSimulationSpace.World;
                        vel.x = new ParticleSystem.MinMaxCurve(0.6f, 1.2f); vel.y = new ParticleSystem.MinMaxCurve(0f, 0f); vel.z = new ParticleSystem.MinMaxCurve(0.2f, 0.5f);
                        var col = ps.colorOverLifetime; col.enabled = true; col.color = Fade(Color.white, new Color(0.7f, 0.7f, 0.72f), 0.55f, 0.35f);
                        var sz = ps.sizeOverLifetime; sz.enabled = true; sz.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0, 0.5f, 1, 3f));
                        break;
                    }
            }
            ps.transform.position = e.pos;
            return ps;
        }
    }

    /// <summary>Dust, snow spray, splashes, exhaust and tire marks around the car.</summary>
    public class CarFx : MonoBehaviour
    {
        public CarController car;
        ParticleSystem dust, splash, exhaust;
        Skidmarks marks;
        float exhaustTimer;
        readonly int[] lastMark = { -1, -1, -1, -1 };

        public static CarFx Attach(CarController car)
        {
            var fx = car.gameObject.AddComponent<CarFx>();
            fx.car = car;
            var root = new GameObject("CarFx").transform;
            fx.dust = Fx.NewSystem("Dust", root, Mats.Dust, 500);
            var dm = fx.dust.main; dm.startLifetime = 1.6f; dm.gravityModifier = -0.02f; dm.startRotation = new ParticleSystem.MinMaxCurve(0, 6.28f);
            var de = fx.dust.emission; de.rateOverTime = 0f;
            var dsz = fx.dust.sizeOverLifetime; dsz.enabled = true; dsz.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0, 0.6f, 1, 2.4f));
            var dc = fx.dust.colorOverLifetime; dc.enabled = true;
            var g = new Gradient();
            g.SetKeys(new[] { new GradientColorKey(Color.white, 0), new GradientColorKey(Color.white, 1) }, new[] { new GradientAlphaKey(0.9f, 0), new GradientAlphaKey(0.5f, 0.4f), new GradientAlphaKey(0, 1) });
            dc.color = g;
            fx.dust.Play();

            fx.splash = Fx.NewSystem("Splash", root, Mats.Dust, 300);
            var sm = fx.splash.main; sm.startLifetime = 0.9f; sm.gravityModifier = 1.4f;
            var se = fx.splash.emission; se.rateOverTime = 0f;
            fx.splash.Play();

            fx.exhaust = Fx.NewSystem("Exhaust", root, Mats.Smoke, 80);
            var xm = fx.exhaust.main; xm.startLifetime = 1.2f; xm.gravityModifier = -0.05f;
            var xe = fx.exhaust.emission; xe.rateOverTime = 0f;
            var xs = fx.exhaust.sizeOverLifetime; xs.enabled = true; xs.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0, 0.4f, 1, 2f));
            fx.exhaust.Play();

            fx.marks = new GameObject("Skidmarks").AddComponent<Skidmarks>();
            car.Landed += fx.OnLanded;
            return fx;
        }

        static Color DustColor(Surface s, out float amount)
        {
            switch (s)
            {
                case Surface.Sand: amount = 1f; return new Color(0.9f, 0.76f, 0.56f, 0.55f);
                case Surface.Dirt: amount = 0.8f; return new Color(0.62f, 0.48f, 0.34f, 0.5f);
                case Surface.Gravel: amount = 0.7f; return new Color(0.72f, 0.66f, 0.56f, 0.45f);
                case Surface.Snow: amount = 1f; return new Color(0.96f, 0.98f, 1f, 0.75f);
                case Surface.Grass: amount = 0.3f; return new Color(0.56f, 0.62f, 0.4f, 0.35f);
                case Surface.Ice: amount = 0.25f; return new Color(0.9f, 0.96f, 1f, 0.5f);
                default: amount = 0f; return new Color(0.6f, 0.6f, 0.62f, 0.4f);
            }
        }

        void OnLanded(float airTime)
        {
            if (airTime < 0.5f) return;
            for (int i = 0; i < 4; i++)
            {
                if (!car.grounded[i]) continue;
                var c = DustColor(car.surface[i], out float amt);
                if (amt <= 0f) c = new Color(0.7f, 0.7f, 0.7f, 0.35f);
                for (int k = 0; k < 10; k++)
                {
                    var ep = new ParticleSystem.EmitParams { position = car.contact[i] + Random.insideUnitSphere * 0.4f, velocity = (Random.insideUnitSphere + Vector3.up) * 2.5f, startSize = Random.Range(0.8f, 1.6f), startColor = c, startLifetime = 1.4f };
                    dust.Emit(ep, 1);
                }
            }
        }

        void Update()
        {
            float spd = Mathf.Abs(car.Speed);
            float dt = Time.deltaTime;
            for (int i = 0; i < 4; i++)
            {
                bool rear = i >= 2;
                if (!car.grounded[i]) { lastMark[i] = -1; marks.Break(i); continue; }
                var s = car.surface[i];
                var col = DustColor(s, out float amount);
                float slip = car.wheelSlip[i];
                float rate = amount * Mathf.Clamp01(spd / 22f) * (rear ? 1f : 0.45f) * 26f + slip * 50f * (amount > 0f ? 1f : 0.6f);
                if (s == Surface.Asphalt || s == Surface.Concrete) rate = slip > 0.35f ? slip * 40f : 0f;
                if (car.InTunnel && amount < 0.5f) rate *= 0.4f;
                int n = Mathf.FloorToInt(rate * dt + Random.value);
                Vector3 back = -car.transform.forward * 0.4f;
                for (int k = 0; k < n; k++)
                {
                    var ep = new ParticleSystem.EmitParams
                    {
                        position = car.contact[i] + back + Random.insideUnitSphere * 0.3f + Vector3.up * 0.2f,
                        velocity = -car.rb.linearVelocity * 0.15f + Random.insideUnitSphere * 1.2f + Vector3.up * (0.6f + slip),
                        startSize = Random.Range(0.6f, 1.2f) * (s == Surface.Snow ? 1.2f : 1f),
                        startColor = (s == Surface.Asphalt || s == Surface.Concrete) ? new Color(0.85f, 0.85f, 0.88f, 0.45f) : col,
                        startLifetime = Random.Range(1f, 1.9f)
                    };
                    dust.Emit(ep, 1);
                }
                // tracks: slip marks on hard ground, ruts in snow/sand/dirt
                bool soft = s == Surface.Snow || s == Surface.Sand || s == Surface.Dirt || s == Surface.Grass;
                float markAlpha = soft ? 0.35f : slip > 0.3f ? Mathf.Clamp01(slip) * 0.6f : 0f;
                if (markAlpha > 0.02f && spd > 1f)
                {
                    Color mc = s == Surface.Snow ? new Color(0.55f, 0.62f, 0.75f, markAlpha) : s == Surface.Sand ? new Color(0.58f, 0.44f, 0.3f, markAlpha) : soft ? new Color(0.3f, 0.24f, 0.16f, markAlpha) : new Color(0.08f, 0.08f, 0.09f, markAlpha);
                    marks.Add(i, car.contact[i] + car.contactNormal[i] * 0.04f, car.contactNormal[i], car.transform.right, mc);
                }
                else marks.Break(i);
            }
            // splashes
            if (car.InWater && spd > 1.5f)
            {
                int n = Mathf.FloorToInt(spd * 4f * dt + Random.value);
                for (int k = 0; k < n; k++)
                {
                    Vector3 p = car.transform.position + car.transform.right * Random.Range(-1.2f, 1.2f) + car.transform.forward * Random.Range(-1.8f, 2f);
                    p.y = World.WaterLevelAt(p.x, p.z) + 0.1f;
                    var ep = new ParticleSystem.EmitParams { position = p, velocity = Vector3.up * Random.Range(2f, 5f) + Random.insideUnitSphere * 2f, startSize = Random.Range(0.3f, 0.8f), startColor = new Color(0.85f, 0.94f, 1f, 0.7f), startLifetime = 0.9f };
                    splash.Emit(ep, 1);
                }
            }
            // exhaust puffs when revving
            exhaustTimer -= dt;
            if (exhaustTimer <= 0f && (car.throttleIn > 0.5f || spd < 1f))
            {
                exhaustTimer = car.throttleIn > 0.5f ? 0.05f : 0.35f;
                var ep = new ParticleSystem.EmitParams
                {
                    position = car.transform.TransformPoint(new Vector3(0.5f, 0.55f, -2.3f)),
                    velocity = -car.transform.forward * 1.5f + Vector3.up * 0.3f + car.rb.linearVelocity * 0.6f,
                    startSize = 0.35f, startColor = new Color(0.7f, 0.7f, 0.72f, car.throttleIn > 0.5f ? 0.35f : 0.18f), startLifetime = 1f
                };
                exhaust.Emit(ep, 1);
            }
        }
    }

    /// <summary>Ring-buffer mesh of tire marks.</summary>
    public class Skidmarks : MonoBehaviour
    {
        const int Max = 1400;
        Mesh mesh;
        Vector3[] v = new Vector3[Max * 4];
        Color32[] c = new Color32[Max * 4];
        Vector2[] uv = new Vector2[Max * 4];
        int[] tri = new int[Max * 6];
        int next;
        bool dirty;
        readonly Vector3[] lastL = new Vector3[4], lastR = new Vector3[4];
        readonly bool[] has = new bool[4];
        readonly Vector3[] lastPos = new Vector3[4];

        void Awake()
        {
            mesh = new Mesh { name = "skidmarks" };
            mesh.MarkDynamic();
            for (int i = 0; i < Max; i++)
            {
                tri[i * 6] = i * 4; tri[i * 6 + 1] = i * 4 + 1; tri[i * 6 + 2] = i * 4 + 2;
                tri[i * 6 + 3] = i * 4; tri[i * 6 + 4] = i * 4 + 2; tri[i * 6 + 5] = i * 4 + 3;
            }
            for (int i = 0; i < uv.Length; i++) uv[i] = new Vector2(0.5f, 0.5f);
            mesh.vertices = v; mesh.colors32 = c; mesh.uv = uv; mesh.triangles = tri;
            mesh.bounds = new Bounds(Vector3.zero, Vector3.one * 5000f);
            var mf = gameObject.AddComponent<MeshFilter>(); mf.sharedMesh = mesh;
            var mr = gameObject.AddComponent<MeshRenderer>();
            mr.sharedMaterial = Mats.Smoke;
            mr.shadowCastingMode = ShadowCastingMode.Off;
            mr.receiveShadows = false;
        }

        public void Break(int w) { has[w] = false; }

        public void Add(int w, Vector3 p, Vector3 n, Vector3 right, Color col)
        {
            if (has[w] && (p - lastPos[w]).sqrMagnitude < 0.35f * 0.35f) return;
            Vector3 r = Vector3.ProjectOnPlane(right, n).normalized * 0.17f;
            Vector3 L = p - r, R = p + r;
            if (has[w] && (p - lastPos[w]).sqrMagnitude < 4f)
            {
                int b = next * 4;
                v[b] = lastL[w]; v[b + 1] = L; v[b + 2] = R; v[b + 3] = lastR[w];
                Color32 cc = col;
                c[b] = cc; c[b + 1] = cc; c[b + 2] = cc; c[b + 3] = cc;
                next = (next + 1) % Max;
                dirty = true;
            }
            lastL[w] = L; lastR[w] = R; lastPos[w] = p; has[w] = true;
        }

        void LateUpdate()
        {
            if (!dirty) return;
            dirty = false;
            mesh.vertices = v;
            mesh.colors32 = c;
        }
    }
}
