using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>Things that make the island feel alive: birds, deer, rolling tumbleweeds, snowfall, fireflies, blowing sand and leaves.</summary>
    public class AmbientLife : MonoBehaviour
    {
        public CarController car;

        class Bird { public Transform t, wl, wr; public float phase, speed; }
        class Flock { public List<Bird> birds = new List<Bird>(); public Vector3 center; public float radius, height, ang, angSpeed; public bool gulls; }
        class Deer { public Transform t; public Transform[] legs; public Transform head; public Vector3 home; public float heading, speed, timer, phase; public int state; }
        class Weed { public Rigidbody rb; public Transform t; }

        readonly List<Flock> flocks = new List<Flock>();
        readonly List<Deer> deer = new List<Deer>();
        readonly List<Weed> weeds = new List<Weed>();
        ParticleSystem snow, fireflies, sand, leaves;
        float relocateTimer;
        Mesh birdBody, birdWing;
        Vector2 wind = new Vector2(0.86f, 0.5f);

        void Start()
        {
            MakeBirdMeshes();
            for (int i = 0; i < 4; i++) flocks.Add(MakeFlock(i >= 3));
            for (int i = 0; i < 6; i++) deer.Add(MakeDeer(i));
            for (int i = 0; i < 7; i++) weeds.Add(MakeWeed(i));

            snow = Weather("Snow", Mats.Dust, 900, new Color(1f, 1f, 1f, 0.9f), 0.12f, 0.22f, 7f, new Vector3(70f, 2f, 70f));
            var sv = snow.velocityOverLifetime; sv.enabled = true; sv.space = ParticleSystemSimulationSpace.World;
            sv.x = new ParticleSystem.MinMaxCurve(0.4f, 1.6f); sv.y = new ParticleSystem.MinMaxCurve(-2.6f, -1.6f); sv.z = new ParticleSystem.MinMaxCurve(-0.6f, 0.8f);
            var sn = snow.noise; sn.enabled = true; sn.strength = 0.6f; sn.frequency = 0.4f;

            fireflies = Weather("Fireflies", Mats.Spark, 120, new Color(0.75f, 1f, 0.35f, 1f), 0.12f, 0.2f, 6f, new Vector3(60f, 6f, 60f));
            var fv = fireflies.velocityOverLifetime; fv.enabled = true; fv.space = ParticleSystemSimulationSpace.World;
            fv.x = new ParticleSystem.MinMaxCurve(-0.3f, 0.3f); fv.y = new ParticleSystem.MinMaxCurve(-0.1f, 0.25f); fv.z = new ParticleSystem.MinMaxCurve(-0.3f, 0.3f);
            var fc = fireflies.colorOverLifetime; fc.enabled = true;
            var g = new Gradient();
            g.SetKeys(new[] { new GradientColorKey(Color.white, 0), new GradientColorKey(Color.white, 1) },
                new[] { new GradientAlphaKey(0, 0), new GradientAlphaKey(1, 0.2f), new GradientAlphaKey(0.1f, 0.45f), new GradientAlphaKey(1, 0.7f), new GradientAlphaKey(0, 1) });
            fc.color = g;

            sand = Weather("BlowingSand", Mats.Dust, 220, new Color(0.92f, 0.8f, 0.6f, 0.28f), 0.6f, 1.6f, 4f, new Vector3(80f, 1f, 80f));
            var dv = sand.velocityOverLifetime; dv.enabled = true; dv.space = ParticleSystemSimulationSpace.World;
            dv.x = new ParticleSystem.MinMaxCurve(5f, 9f); dv.y = new ParticleSystem.MinMaxCurve(-0.2f, 0.4f); dv.z = new ParticleSystem.MinMaxCurve(2f, 4f);

            leaves = Weather("Leaves", Mats.Dust, 160, new Color(0.9f, 0.6f, 0.2f, 0.9f), 0.12f, 0.22f, 8f, new Vector3(60f, 4f, 60f));
            var lv = leaves.velocityOverLifetime; lv.enabled = true; lv.space = ParticleSystemSimulationSpace.World;
            lv.x = new ParticleSystem.MinMaxCurve(0.5f, 1.8f); lv.y = new ParticleSystem.MinMaxCurve(-1.2f, -0.5f); lv.z = new ParticleSystem.MinMaxCurve(-0.4f, 0.8f);
            var ln = leaves.noise; ln.enabled = true; ln.strength = 1.2f; ln.frequency = 0.6f;
            var lm = leaves.main; lm.startColor = new ParticleSystem.MinMaxGradient(new Color(0.95f, 0.6f, 0.2f, 0.9f), new Color(0.85f, 0.3f, 0.15f, 0.9f));
        }

        ParticleSystem Weather(string name, Material mat, int max, Color c, float s0, float s1, float life, Vector3 box)
        {
            var ps = Fx.NewSystem(name, transform, mat, max);
            var m = ps.main;
            m.startLifetime = life;
            m.startSpeed = 0f;
            m.startSize = new ParticleSystem.MinMaxCurve(s0, s1);
            m.startColor = c;
            var e = ps.emission; e.rateOverTime = 0f;
            var sh = ps.shape; sh.shapeType = ParticleSystemShapeType.Box; sh.scale = box;
            ps.Play();
            return ps;
        }

        // ------------------------------------------------------------------ birds
        void MakeBirdMeshes()
        {
            var b = new MeshBuilder();
            Props.Octa(b, Vector3.zero, new Vector3(0.12f, 0.1f, 0.32f), MathUtil.C(60, 60, 66));
            birdBody = b.ToMesh("birdBody");
            var w = new MeshBuilder();
            w.Tri(new Vector3(0, 0, 0.12f), new Vector3(0.7f, 0.02f, -0.05f), new Vector3(0, 0, -0.12f), MathUtil.C(70, 70, 76));
            w.Tri(new Vector3(0, 0, 0.12f), new Vector3(0, 0, -0.12f), new Vector3(0.7f, 0.02f, -0.05f), MathUtil.C(60, 60, 66));
            birdWing = w.ToMesh("birdWing");
        }

        Flock MakeFlock(bool gulls)
        {
            var f = new Flock { gulls = gulls, radius = Random.Range(40f, 90f), height = Random.Range(25f, 55f), angSpeed = Random.Range(0.12f, 0.22f) * (Random.value > 0.5f ? 1 : -1), ang = Random.value * 6.28f };
            var mat = Mats.World;
            int n = Random.Range(5, 9);
            for (int i = 0; i < n; i++)
            {
                var go = new GameObject("Bird");
                go.transform.SetParent(transform, false);
                var body = MeshUnity.MakeRenderer("Body", birdBody, mat, go.transform, false, false);
                var wl = MeshUnity.MakeRenderer("WingL", birdWing, mat, go.transform, false, false);
                var wr = MeshUnity.MakeRenderer("WingR", birdWing, mat, go.transform, false, false);
                wr.transform.localScale = new Vector3(-1, 1, 1);
                if (gulls)
                {
                    foreach (var r in go.GetComponentsInChildren<MeshRenderer>()) { var m2 = new Material(Mats.World); m2.SetColor("_Tint", new Color(3.8f, 3.8f, 3.6f)); r.sharedMaterial = m2; }
                }
                float s = gulls ? 1.5f : 1f;
                go.transform.localScale = Vector3.one * s;
                f.birds.Add(new Bird { t = go.transform, wl = wl.transform, wr = wr.transform, phase = Random.value * 6f, speed = Random.Range(8f, 11f) });
            }
            return f;
        }

        // ------------------------------------------------------------------ deer
        Deer MakeDeer(int i)
        {
            var root = new GameObject("Deer").transform;
            root.SetParent(transform, false);
            var mb = new MeshBuilder();
            Color32 fur = MathUtil.C(150, 104, 66), belly = MathUtil.C(226, 206, 176);
            mb.Box(new Vector3(0, 1.05f, 0), new Vector3(0.5f, 0.55f, 1.3f), fur, fur, belly);
            mb.Box(new Vector3(0, 1.0f, -0.68f), new Vector3(0.22f, 0.25f, 0.12f), belly, belly, belly);
            var body = MeshUnity.MakeRenderer("Body", mb.ToMesh("deer"), Mats.World, root, true, true);
            var neck = new GameObject("Neck").transform; neck.SetParent(root, false); neck.localPosition = new Vector3(0, 1.25f, 0.55f);
            var nb = new MeshBuilder();
            nb.BoxRot(new Vector3(0, 0.3f, 0.1f), new Vector3(0.2f, 0.65f, 0.22f), Quaternion.Euler(-25f, 0, 0), fur, true);
            nb.Box(new Vector3(0, 0.62f, 0.32f), new Vector3(0.22f, 0.24f, 0.42f), fur, fur, fur);
            nb.Box(new Vector3(0, 0.62f, 0.55f), new Vector3(0.12f, 0.12f, 0.08f), MathUtil.C(40, 34, 30), MathUtil.C(40, 34, 30), MathUtil.C(40, 34, 30));
            nb.Box(new Vector3(-0.14f, 0.8f, 0.2f), new Vector3(0.18f, 0.06f, 0.06f), fur, fur, fur);
            nb.Box(new Vector3(0.14f, 0.8f, 0.2f), new Vector3(0.18f, 0.06f, 0.06f), fur, fur, fur);
            if (i % 2 == 0)
            {
                Color32 antler = MathUtil.C(220, 200, 170);
                nb.Beam(new Vector3(-0.08f, 0.74f, 0.25f), new Vector3(-0.28f, 1.15f, 0.2f), 0.04f, antler);
                nb.Beam(new Vector3(0.08f, 0.74f, 0.25f), new Vector3(0.28f, 1.15f, 0.2f), 0.04f, antler);
                nb.Beam(new Vector3(-0.2f, 0.98f, 0.22f), new Vector3(-0.2f, 1.12f, 0.42f), 0.03f, antler);
                nb.Beam(new Vector3(0.2f, 0.98f, 0.22f), new Vector3(0.2f, 1.12f, 0.42f), 0.03f, antler);
            }
            MeshUnity.MakeRenderer("Head", nb.ToMesh("deerHead"), Mats.World, neck, true, true);
            var legs = new Transform[4];
            var lm = new MeshBuilder();
            lm.Box(new Vector3(0, -0.4f, 0), new Vector3(0.1f, 0.8f, 0.1f), fur, fur, fur);
            lm.Box(new Vector3(0, -0.78f, 0.02f), new Vector3(0.11f, 0.06f, 0.13f), MathUtil.C(40, 34, 30), MathUtil.C(40, 34, 30), MathUtil.C(40, 34, 30));
            var legMesh = lm.ToMesh("leg");
            for (int k = 0; k < 4; k++)
            {
                var l = new GameObject("Leg").transform; l.SetParent(root, false);
                l.localPosition = new Vector3(k % 2 == 0 ? -0.18f : 0.18f, 0.82f, k < 2 ? 0.5f : -0.5f);
                MeshUnity.MakeRenderer("L", legMesh, Mats.World, l, true, true);
                legs[k] = l;
            }
            var d = new Deer { t = root, legs = legs, head = neck, heading = Random.value * 360f, timer = Random.Range(2f, 6f), phase = Random.value * 6f };
            root.gameObject.SetActive(false);
            return d;
        }

        // ------------------------------------------------------------------ tumbleweeds
        Weed MakeWeed(int i)
        {
            var mb = new MeshBuilder();
            var rng = new Rng(500 + i);
            Props.Tumbleweed(mb, new Vector3(0, -0.45f, 0), 1f, rng);
            var go = MeshUnity.MakeRenderer("Tumbleweed", mb.ToMesh("weed"), Mats.World, transform, true, true);
            var sc = go.AddComponent<SphereCollider>(); sc.radius = 0.5f;
            var rb = go.AddComponent<Rigidbody>(); rb.mass = 2f; rb.linearDamping = 0.2f; rb.angularDamping = 0.2f;
            go.SetActive(false);
            return new Weed { rb = rb, t = go.transform };
        }

        // ------------------------------------------------------------------ public
        public void Startle(Vector3 pos, float radius)
        {
            foreach (var d in deer)
                if (d.t.gameObject.activeSelf && (d.t.position - pos).sqrMagnitude < radius * radius) Flee(d, pos);
        }

        void Flee(Deer d, Vector3 from)
        {
            Vector3 away = d.t.position - from; away.y = 0;
            d.heading = Mathf.Atan2(away.x, away.z) * Mathf.Rad2Deg + Random.Range(-25f, 25f);
            d.state = 2; d.timer = Random.Range(3f, 5f);
        }

        // ------------------------------------------------------------------ update
        void Update()
        {
            if (car == null) return;
            float dt = Time.deltaTime, t = Time.time;
            Vector3 cp = car.transform.position;
            var w = World.Weights(cp.x, cp.z);
            float night = Game.I != null && Game.I.sky != null ? Game.I.sky.Night : 0f;
            bool inside = car.InTunnel;

            relocateTimer -= dt;
            if (relocateTimer <= 0f) { relocateTimer = 1f; Relocate(cp); }

            // birds
            foreach (var f in flocks)
            {
                bool show = night < 0.6f && !inside;
                f.ang += f.angSpeed * dt;
                for (int i = 0; i < f.birds.Count; i++)
                {
                    var b = f.birds[i];
                    if (b.t.gameObject.activeSelf != show) b.t.gameObject.SetActive(show);
                    if (!show) continue;
                    float a = f.ang + i * 0.18f;
                    float r = f.radius + Mathf.Sin(t * 0.5f + i) * 6f;
                    Vector3 p = f.center + new Vector3(Mathf.Cos(a) * r, f.height + Mathf.Sin(t * 0.8f + i * 1.3f) * 3f, Mathf.Sin(a) * r);
                    Vector3 tangent = new Vector3(-Mathf.Sin(a), 0, Mathf.Cos(a)) * Mathf.Sign(f.angSpeed);
                    b.t.position = p;
                    b.t.rotation = Quaternion.LookRotation(tangent) * Quaternion.Euler(0, 0, -Mathf.Sign(f.angSpeed) * 18f);
                    float flap = Mathf.Sin(t * (f.gulls ? 6f : 11f) + b.phase) * (f.gulls ? 25f : 40f);
                    if (f.gulls && Mathf.Sin(t * 0.7f + b.phase) > 0.3f) flap = 8f;   // gliding
                    b.wl.localRotation = Quaternion.Euler(0, 0, flap);
                    b.wr.localRotation = Quaternion.Euler(0, 0, -flap);
                }
            }

            // deer
            foreach (var d in deer)
            {
                if (!d.t.gameObject.activeSelf) continue;
                Vector3 toCar = cp - d.t.position;
                float dist = toCar.magnitude;
                if (d.state != 2 && dist < 28f + Mathf.Abs(car.Speed) * 1.2f) Flee(d, cp);
                d.timer -= dt;
                float targetSpeed = d.state == 2 ? 10f : d.state == 1 ? 1.4f : 0f;
                if (d.timer <= 0f)
                {
                    if (d.state == 2) { d.state = 0; d.timer = Random.Range(3f, 7f); }
                    else { d.state = d.state == 0 ? 1 : 0; d.timer = Random.Range(2f, 6f); d.heading += Random.Range(-70f, 70f); }
                }
                // stay near home
                Vector3 toHome = d.home - d.t.position; toHome.y = 0;
                if (toHome.magnitude > 60f && d.state != 2) d.heading = Mathf.Atan2(toHome.x, toHome.z) * Mathf.Rad2Deg;
                d.speed = Mathf.MoveTowards(d.speed, targetSpeed, dt * 12f);
                Vector3 fwd = Quaternion.Euler(0, d.heading, 0) * Vector3.forward;
                Vector3 np = d.t.position + fwd * d.speed * dt;
                if (Roads.RoadDistAt(np.x, np.z) < 0f && d.state != 2) d.heading += 120f * dt;
                np.y = World.GroundHeight(np.x, np.z);
                if (np.y < World.WaterLevelAt(np.x, np.z)) { d.heading += 180f; np = d.t.position; }
                d.t.position = np;
                d.t.rotation = Quaternion.Slerp(d.t.rotation, Quaternion.Euler(0, d.heading, 0), dt * 6f);
                float gait = d.state == 2 ? 14f : 6f;
                float swing = d.speed > 0.2f ? Mathf.Sin(t * gait + d.phase) * (d.state == 2 ? 45f : 22f) : 0f;
                for (int k = 0; k < 4; k++) d.legs[k].localRotation = Quaternion.Euler((k == 0 || k == 3 ? swing : -swing), 0, 0);
                float headDown = d.state == 0 ? 55f + Mathf.Sin(t * 1.5f + d.phase) * 6f : d.state == 2 ? -10f : 0f;
                d.head.localRotation = Quaternion.Slerp(d.head.localRotation, Quaternion.Euler(headDown, 0, 0), dt * 3f);
                if (d.state == 2) d.t.position += Vector3.up * Mathf.Abs(Mathf.Sin(t * gait * 0.5f + d.phase)) * 0.25f;
            }

            // tumbleweeds roll downwind and bounce
            foreach (var wd in weeds)
            {
                if (!wd.t.gameObject.activeSelf) continue;
                wd.rb.AddForce(new Vector3(wind.x, 0, wind.y) * 9f + Vector3.up * (Random.value < 0.01f ? 60f : 0f), ForceMode.Force);
                if ((wd.t.position - cp).sqrMagnitude > 150f * 150f || wd.t.position.y < -5f) wd.t.gameObject.SetActive(false);
            }

            // weather & particles near the camera
            Vector3 cam = Camera.main != null ? Camera.main.transform.position : cp;
            float snowy = Mathf.Clamp01(Mathf.Max(MathUtil.Smoothstep(300f, 420f, cp.z) * w.snow * 2f, MathUtil.Smoothstep(World.SnowLine(cp.z) - 10f, World.SnowLine(cp.z) + 10f, cp.y)));
            SetRate(snow, inside ? 0f : snowy * 160f, cam + new Vector3(0, 16f, 0));
            float forest = Mathf.Clamp01(w.forest + w.meadow * 0.5f + w.alpine * 0.4f);
            SetRate(fireflies, inside ? 0f : night * forest * 18f, cam + new Vector3(0, 1.5f, 0) + car.transform.forward * 18f);
            SetRate(sand, inside || night > 0.6f ? 0f : MathUtil.Smoothstep(0.55f, 0.85f, w.desert) * 30f, cam + new Vector3(-25f, 0.8f, -15f) + car.transform.forward * 20f);
            SetRate(leaves, inside || night > 0.7f ? 0f : w.forest * 10f, cam + new Vector3(0, 10f, 0) + car.transform.forward * 10f);
        }

        static void SetRate(ParticleSystem ps, float rate, Vector3 pos)
        {
            var e = ps.emission;
            e.rateOverTime = rate;
            ps.transform.position = pos;
        }

        void Relocate(Vector3 cp)
        {
            var w = World.Weights(cp.x, cp.z);
            // flocks circle within view of the player
            for (int i = 0; i < flocks.Count; i++)
            {
                var f = flocks[i];
                if ((f.center - cp).sqrMagnitude < 260f * 260f) continue;
                Vector2 o = Random.insideUnitCircle.normalized * Random.Range(80f, 200f);
                Vector3 c = cp + new Vector3(o.x, 0, o.y);
                if (f.gulls)
                {
                    // gulls prefer the coast
                    Vector2 dir = new Vector2(c.x, c.z).normalized;
                    float cr = World.CoastRadius(c.x, c.z);
                    Vector2 cc = dir * (cr - 20f);
                    if (Vector2.Distance(cc, new Vector2(cp.x, cp.z)) < 400f) c = new Vector3(cc.x, 0, cc.y);
                }
                c.y = Mathf.Max(World.GroundHeight(c.x, c.z), 0f);
                f.center = c;
            }
            // deer graze in forests and pine hills
            foreach (var d in deer)
            {
                bool active = d.t.gameObject.activeSelf;
                if (active && (d.t.position - cp).sqrMagnitude < 240f * 240f) continue;
                if (active) d.t.gameObject.SetActive(false);
                for (int tries = 0; tries < 6; tries++)
                {
                    Vector2 o = Random.insideUnitCircle.normalized * Random.Range(70f, 180f);
                    float x = cp.x + o.x, z = cp.z + o.y;
                    if (!World.InWorld(x, z, 20f)) continue;
                    var ww = World.Weights(x, z);
                    float h = World.GroundHeight(x, z);
                    if (ww.forest + ww.alpine + ww.meadow * 0.5f < 0.5f || h < World.WaterLevelAt(x, z) + 1f || Roads.RoadDistAt(x, z) < 8f || World.GroundNormal(x, z).y < 0.8f) continue;
                    d.home = new Vector3(x, h, z);
                    d.t.position = d.home;
                    d.state = 0; d.timer = Random.Range(2f, 6f);
                    d.t.gameObject.SetActive(true);
                    break;
                }
            }
            // tumbleweeds spawn upwind in the desert
            if (w.desert > 0.6f)
            {
                foreach (var wd in weeds)
                {
                    if (wd.t.gameObject.activeSelf) continue;
                    Vector2 o = -wind * Random.Range(40f, 90f) + Random.insideUnitCircle * 50f;
                    float x = cp.x + o.x, z = cp.z + o.y;
                    if (World.Weights(x, z).desert < 0.6f) continue;
                    wd.t.position = new Vector3(x, World.GroundHeight(x, z) + 1f, z);
                    wd.rb.linearVelocity = new Vector3(wind.x, 0, wind.y) * 4f;
                    wd.t.gameObject.SetActive(true);
                    break;
                }
            }
        }
    }
}
