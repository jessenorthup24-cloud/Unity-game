using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads
{
    /// <summary>Builds the low-poly 4x4 explorer: chunky body, roof rack, light bar, big tires.</summary>
    public static class CarBuilder
    {
        static Color32 C(int r, int g, int b) { return MathUtil.C(r, g, b); }
        static readonly Color32 Paint = C(234, 118, 50), Cream = C(244, 232, 204), Black = C(40, 40, 44), Trim = C(70, 72, 78), Chrome = C(196, 200, 206);

        public const float WheelRadius = 0.44f;
        public static readonly Vector3[] Mounts =
        {
            new Vector3(-0.86f, 0.86f, 1.36f), new Vector3(0.86f, 0.86f, 1.36f),
            new Vector3(-0.86f, 0.86f, -1.3f), new Vector3(0.86f, 0.86f, -1.3f),
        };

        /// <summary>Extrude a convex side profile (z, y) along x between -w/2 and w/2.</summary>
        static void Extrude(MeshBuilder mb, Vector2[] prof, float w, Color32 side, Color32 top, float topInset = 0f)
        {
            int n = prof.Length;
            float hw = w * 0.5f;
            Vector2 c = Vector2.zero;
            foreach (var p in prof) c += p;
            c /= n;
            // side caps
            for (int i = 0; i < n; i++)
            {
                Vector2 a = prof[i], b = prof[(i + 1) % n];
                mb.TriOut(new Vector3(-hw, c.y, c.x), new Vector3(-hw, a.y, a.x), new Vector3(-hw, b.y, b.x), new Vector3(0, c.y, c.x), side);
                mb.TriOut(new Vector3(hw, c.y, c.x), new Vector3(hw, b.y, b.x), new Vector3(hw, a.y, a.x), new Vector3(0, c.y, c.x), side);
            }
            // perimeter strips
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

        public static CarController Build()
        {
            var root = new GameObject("Car");
            root.layer = 2; // Ignore Raycast: wheels and camera rays skip the car itself
            var body = new MeshBuilder();
            var glass = new MeshBuilder();
            var head = new MeshBuilder();
            var tail = new MeshBuilder();

            // lower body
            var lower = new[] { new Vector2(-2.08f, 0.6f), new Vector2(2.08f, 0.6f), new Vector2(2.16f, 0.88f), new Vector2(2.0f, 1.18f), new Vector2(0.62f, 1.3f), new Vector2(-2.08f, 1.3f), new Vector2(-2.15f, 0.9f) };
            Extrude(body, lower, 1.88f, Paint, Paint, 0.04f);
            // cream belt stripe
            body.Box(new Vector3(0, 1.02f, 0), new Vector3(1.9f, 0.12f, 4.14f), Cream, Cream, Cream);
            // cabin glass + roof
            var cabin = new[] { new Vector2(0.62f, 1.3f), new Vector2(-0.18f, 1.92f), new Vector2(-1.96f, 1.92f), new Vector2(-2.04f, 1.3f) };
            Extrude(glass, cabin, 1.7f, C(60, 84, 104), C(60, 84, 104));
            body.Box(new Vector3(0, 1.96f, -1.07f), new Vector3(1.78f, 0.1f, 1.95f), Cream, Cream, Cream);
            // pillars
            body.Beam(new Vector3(-0.84f, 1.3f, 0.6f), new Vector3(-0.84f, 1.92f, -0.17f), 0.1f, Cream);
            body.Beam(new Vector3(0.84f, 1.3f, 0.6f), new Vector3(0.84f, 1.92f, -0.17f), 0.1f, Cream);
            body.Beam(new Vector3(-0.84f, 1.3f, -0.85f), new Vector3(-0.84f, 1.92f, -0.85f), 0.1f, Cream);
            body.Beam(new Vector3(0.84f, 1.3f, -0.85f), new Vector3(0.84f, 1.92f, -0.85f), 0.1f, Cream);
            body.Beam(new Vector3(-0.84f, 1.3f, -2.0f), new Vector3(-0.84f, 1.92f, -1.95f), 0.12f, Cream);
            body.Beam(new Vector3(0.84f, 1.3f, -2.0f), new Vector3(0.84f, 1.92f, -1.95f), 0.12f, Cream);
            // fender flares
            foreach (var m in Mounts)
            {
                float sx = Mathf.Sign(m.x);
                body.Box(new Vector3(sx * 0.98f, 0.98f, m.z), new Vector3(0.22f, 0.14f, 1.25f), Black, Black, Black);
                body.Box(new Vector3(sx * 0.98f, 0.82f, m.z + 0.62f), new Vector3(0.22f, 0.36f, 0.12f), Black, Black, Black);
                body.Box(new Vector3(sx * 0.98f, 0.82f, m.z - 0.62f), new Vector3(0.22f, 0.36f, 0.12f), Black, Black, Black);
            }
            // bumpers, bull bar, grille
            body.Box(new Vector3(0, 0.66f, 2.2f), new Vector3(2.0f, 0.28f, 0.3f), Black, Black, Black);
            body.Box(new Vector3(0, 0.66f, -2.18f), new Vector3(2.0f, 0.28f, 0.3f), Black, Black, Black);
            body.Tube(new Vector3(-0.62f, 0.66f, 2.36f), new Vector3(-0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
            body.Tube(new Vector3(0.62f, 0.66f, 2.36f), new Vector3(0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
            body.Tube(new Vector3(-0.62f, 1.18f, 2.3f), new Vector3(0.62f, 1.18f, 2.3f), 0.05f, 0.05f, 6, Chrome);
            body.Panel(new Vector3(0, 0.98f, 2.165f), 0.9f, 0.32f, Trim, Quaternion.Euler(0, 180, 0));
            for (int k = -2; k <= 2; k++) body.Panel(new Vector3(k * 0.16f, 0.98f, 2.17f), 0.05f, 0.3f, Chrome, Quaternion.Euler(0, 180, 0));
            // door seams + handles
            for (int s = -1; s <= 1; s += 2)
            {
                var face = Quaternion.Euler(0, s > 0 ? -90 : 90, 0);
                body.Panel(new Vector3(s * 0.945f, 0.95f, 0.35f), 0.03f, 0.6f, Trim, face);
                body.Panel(new Vector3(s * 0.945f, 0.95f, -0.85f), 0.03f, 0.6f, Trim, face);
                body.Panel(new Vector3(s * 0.95f, 1.12f, 0.05f), 0.22f, 0.05f, Chrome, face);
                // mirrors
                body.Box(new Vector3(s * 1.02f, 1.42f, 0.5f), new Vector3(0.18f, 0.16f, 0.12f), Black, Black, Black);
            }
            // roof rack with spare tire and a crate
            for (int s = -1; s <= 1; s += 2) body.Tube(new Vector3(s * 0.78f, 2.12f, -1.95f), new Vector3(s * 0.78f, 2.12f, -0.2f), 0.035f, 0.035f, 5, Trim);
            for (int k = 0; k < 4; k++) body.Tube(new Vector3(-0.78f, 2.12f, -1.95f + k * 0.58f), new Vector3(0.78f, 2.12f, -1.95f + k * 0.58f), 0.03f, 0.03f, 5, Trim);
            for (int s = -1; s <= 1; s += 2) for (int k = 0; k < 2; k++) body.Box(new Vector3(s * 0.78f, 2.05f, -1.8f + k * 1.4f), new Vector3(0.06f, 0.14f, 0.06f), Trim, Trim, Trim);
            body.Box(new Vector3(0.25f, 2.33f, -0.75f), new Vector3(0.8f, 0.4f, 0.6f), C(150, 112, 70), C(150, 112, 70), C(150, 112, 70));
            body.Cylinder(new Vector3(-0.3f, 2.14f, -1.45f), 0.42f, 0.42f, 0.24f, 10, Black, C(150, 154, 160), true, false, 0f);
            // light bar
            body.Box(new Vector3(0, 2.06f, -0.05f), new Vector3(1.5f, 0.1f, 0.12f), Trim, Trim, Trim);
            for (int k = 0; k < 4; k++) head.Cylinder(new Vector3(-0.54f + k * 0.36f, 2.06f, 0.0f), 0.11f, 0.11f, 0.06f, 8, C(250, 246, 226), true, false, 0f);
            // snorkel
            body.Tube(new Vector3(0.93f, 0.95f, 0.75f), new Vector3(0.93f, 1.85f, 0.2f), 0.06f, 0.06f, 6, Black);
            // headlamps (round), indicators, tail lamps
            for (int s = -1; s <= 1; s += 2)
            {
                head.Tube(new Vector3(s * 0.66f, 0.98f, 2.12f), new Vector3(s * 0.66f, 0.98f, 2.2f), 0.16f, 0.16f, 10, C(252, 248, 230), true);
                body.Tube(new Vector3(s * 0.66f, 0.98f, 2.08f), new Vector3(s * 0.66f, 0.98f, 2.16f), 0.2f, 0.2f, 10, Chrome, true);
                body.Box(new Vector3(s * 0.9f, 0.8f, 2.12f), new Vector3(0.12f, 0.08f, 0.06f), C(250, 160, 40), C(250, 160, 40), C(250, 160, 40));
                tail.Box(new Vector3(s * 0.78f, 1.0f, -2.1f), new Vector3(0.24f, 0.22f, 0.06f), C(220, 30, 30), C(220, 30, 30), C(220, 30, 30));
            }
            // plates, exhaust, mud flaps
            body.Panel(new Vector3(0, 0.66f, 2.36f), 0.42f, 0.13f, C(250, 230, 140), Quaternion.Euler(0, 180, 0));
            body.Panel(new Vector3(0, 0.98f, -2.115f), 0.42f, 0.13f, C(250, 230, 140), Quaternion.identity);
            body.Tube(new Vector3(0.5f, 0.55f, -1.9f), new Vector3(0.5f, 0.55f, -2.25f), 0.05f, 0.05f, 6, Chrome);
            for (int s = -1; s <= 1; s += 2) body.Box(new Vector3(s * 0.86f, 0.55f, -1.85f), new Vector3(0.3f, 0.3f, 0.04f), Black, Black, Black);

            var car = root.AddComponent<CarController>();
            car.paintR = AddPart(root.transform, "Body", body, Mats.Car);
            car.glassR = AddPart(root.transform, "Glass", glass, Mats.CarGlass);
            var headMat = new Material(Mats.CarLights) { name = "HeadLamps" };
            var tailMat = new Material(Mats.CarLights) { name = "TailLamps" };
            car.headMat = headMat; car.tailMat = tailMat;
            AddPart(root.transform, "HeadLamps", head, headMat);
            AddPart(root.transform, "TailLamps", tail, tailMat);

            // wheels
            var wheelMesh = WheelMesh().ToMesh("wheel");
            for (int i = 0; i < 4; i++)
            {
                var w = new GameObject(i < 2 ? "WheelF" : "WheelR");
                w.transform.SetParent(root.transform, false);
                w.transform.localPosition = Mounts[i] - new Vector3(0, 0.42f, 0);
                var spin = MeshUnity.MakeRenderer("Tire", wheelMesh, Mats.World, w.transform, true, true);
                if (Mounts[i].x > 0) spin.transform.localRotation = Quaternion.Euler(0, 180, 0);
                spin.layer = 2;
                car.wheelVis[i] = w.transform;
                car.wheelSpin[i] = spin.transform;
            }

            // colliders (layer 2)
            var bc = root.AddComponent<BoxCollider>();
            bc.center = new Vector3(0, 0.98f, 0);
            bc.size = new Vector3(1.9f, 0.72f, 4.3f);
            var cab = new GameObject("CabinCol");
            cab.layer = 2;
            cab.transform.SetParent(root.transform, false);
            var cc = cab.AddComponent<BoxCollider>();
            cc.center = new Vector3(0, 1.62f, -0.75f);
            cc.size = new Vector3(1.7f, 0.66f, 2.5f);
            var pm = new PhysicsMaterial("CarBody") { dynamicFriction = 0.25f, staticFriction = 0.3f, bounciness = 0.05f, frictionCombine = PhysicsMaterialCombine.Minimum };
            bc.sharedMaterial = pm; cc.sharedMaterial = pm;

            // headlights
            var hl = new GameObject("Headlight");
            hl.transform.SetParent(root.transform, false);
            hl.transform.localPosition = new Vector3(0, 1.05f, 2.3f);
            hl.transform.localRotation = Quaternion.Euler(7f, 0, 0);
            var light = hl.AddComponent<Light>();
            light.type = LightType.Spot;
            light.range = 60f;
            light.spotAngle = 78f;
            light.innerSpotAngle = 30f;
            light.intensity = 2.6f;
            light.color = new Color(1f, 0.94f, 0.82f);
            light.shadows = LightShadows.None;
            light.renderMode = LightRenderMode.ForcePixel;
            light.enabled = false;
            car.headLight = light;
            // fake light shafts (night/tunnel atmosphere)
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
            var beamMat = new Material(Mats.Beam) { name = "HeadBeams" };
            beamMat.SetFloat("_Length", 15f);
            var beamGo = MeshUnity.MakeRenderer("Beams", beams.ToMesh("beams"), beamMat, root.transform, false, false);
            beamGo.layer = 2;
            car.beamR = beamGo.GetComponent<MeshRenderer>();
            car.beamMat = beamMat;
            car.beamR.enabled = false;

            var rb = root.AddComponent<Rigidbody>();
            rb.mass = 1350f;
            rb.linearDamping = 0.02f;
            rb.angularDamping = 0.6f;
            rb.interpolation = RigidbodyInterpolation.Interpolate;
            rb.collisionDetectionMode = CollisionDetectionMode.ContinuousSpeculative;
            rb.maxAngularVelocity = 8f;
            car.rb = rb;
            car.Init();
            return car;
        }

        static MeshRenderer AddPart(Transform root, string name, MeshBuilder mb, Material mat)
        {
            var go = MeshUnity.MakeRenderer(name, mb.ToMesh(name), mat, root, true, true);
            go.layer = 2;
            return go.GetComponent<MeshRenderer>();
        }

        static MeshBuilder WheelMesh()
        {
            var mb = new MeshBuilder();
            float R = WheelRadius, w = 0.36f;
            int sides = 14;
            Color32 tire = C(42, 42, 46), tread = C(56, 56, 60), rim = C(236, 236, 230), hub = C(150, 154, 160);
            // tire band with chunky tread blocks; axis along local x, wheel faces outward at -x
            for (int k = 0; k < sides; k++)
            {
                float a0 = k / (float)sides * Mathf.PI * 2f, a1 = (k + 1) / (float)sides * Mathf.PI * 2f;
                Vector3 d0 = new Vector3(0, Mathf.Cos(a0), Mathf.Sin(a0)), d1 = new Vector3(0, Mathf.Cos(a1), Mathf.Sin(a1));
                float r = k % 2 == 0 ? R : R - 0.03f;
                Vector3 o0 = d0 * r, o1 = d1 * r;
                Vector3 L = new Vector3(-w * 0.5f, 0, 0), Rr = new Vector3(w * 0.5f, 0, 0);
                mb.TriOut(o0 + L, o1 + L, o1 + Rr, Vector3.zero, k % 2 == 0 ? tread : tire);
                mb.TriOut(o0 + L, o1 + Rr, o0 + Rr, Vector3.zero, k % 2 == 0 ? tread : tire);
                // sidewalls
                Vector3 i0 = d0 * (R * 0.62f), i1 = d1 * (R * 0.62f);
                mb.TriOut(o0 + L, i0 + L * 0.9f, i1 + L * 0.9f, new Vector3(1, 0, 0), tire);
                mb.TriOut(o0 + L, i1 + L * 0.9f, o1 + L, new Vector3(1, 0, 0), tire);
                mb.TriOut(o0 + Rr, i1 + Rr * 0.9f, i0 + Rr * 0.9f, new Vector3(-1, 0, 0), tire);
                mb.TriOut(o0 + Rr, o1 + Rr, i1 + Rr * 0.9f, new Vector3(-1, 0, 0), tire);
                // rim face (outer side -x)
                Vector3 h = new Vector3(-w * 0.5f + 0.02f, 0, 0);
                mb.TriOut(h + d0 * 0.0f, h + i0, h + i1, new Vector3(1, 0, 0), k % 4 < 2 ? rim : hub);
            }
            mb.Tube(new Vector3(-w * 0.5f - 0.05f, 0, 0), new Vector3(-w * 0.5f + 0.02f, 0, 0), 0.09f, 0.09f, 6, hub, true);
            return mb;
        }
    }
}
