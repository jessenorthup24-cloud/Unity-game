using System;
using UnityEngine;

namespace Backroads
{
    /// <summary>
    /// Arcade raycast vehicle: spring/damper suspension, friction-circle tires per surface,
    /// AWD with a handbrake drift, air control, water drag and automatic gears for the audio.
    /// </summary>
    public class CarController : MonoBehaviour
    {
        public Rigidbody rb;
        public Transform[] wheelVis = new Transform[4];
        public Transform[] wheelSpin = new Transform[4];
        public MeshRenderer paintR, glassR, beamR;
        public Material headMat, tailMat, beamMat;
        public Light headLight;

        // tuning
        public float restLength = 0.5f, springK = 36000f, damper = 3700f, antiRoll = 9000f;
        public float maxSteer = 34f, engineForce = 9200f, brakeForce = 16000f, topSpeed = 45f, reverseTop = 11f;

        // inputs (set by the HUD)
        [NonSerialized] public float throttleIn, brakeIn, steerIn;
        [NonSerialized] public bool handbrakeIn;
        public int lightMode;   // 0 auto, 1 on, 2 off

        // state
        public float Speed { get; private set; }          // signed forward speed m/s
        public float SpeedKmh { get { return Mathf.Abs(Speed) * 3.6f; } }
        public float Rpm { get; private set; }
        public int Gear { get; private set; } = 1;
        public bool Reversing { get; private set; }
        public int WheelsDown { get; private set; }
        public float AirTime { get; private set; }
        public float Slip { get; private set; }            // 0..1 tire squeal amount
        public float DriftAngle { get; private set; }
        public Surface MainSurface { get; private set; } = Surface.Asphalt;
        public bool InTunnel { get; private set; }
        public bool InWater { get; private set; }
        public bool LightsOn { get; private set; }
        public float Load { get; private set; }

        public readonly bool[] grounded = new bool[4];
        public readonly Vector3[] contact = new Vector3[4];
        public readonly Vector3[] contactNormal = new Vector3[4];
        public readonly Surface[] surface = new Surface[4];
        public readonly float[] wheelSlip = new float[4];
        public readonly float[] compression = new float[4];

        public event Action<float> Landed;
        public event Action<float> Impact;

        float steerSmooth, exposure = 1f, tunnelTimer;
        readonly float[] spinAngle = new float[4];
        readonly float[] lastComp = new float[4];
        readonly float[] suspLen = new float[4];
        float shiftTimer;
        bool wasAir;

        public void Init()
        {
            rb.centerOfMass = new Vector3(0, 0.52f, 0.08f);
            for (int i = 0; i < 4; i++) suspLen[i] = restLength;
        }

        public void Teleport(Vector3 pos, Quaternion rot)
        {
            rb.isKinematic = true;
            transform.SetPositionAndRotation(pos, rot);
            rb.position = pos; rb.rotation = rot;
            rb.isKinematic = false;
            rb.linearVelocity = Vector3.zero;
            rb.angularVelocity = Vector3.zero;
            for (int i = 0; i < 4; i++) { lastComp[i] = 0f; suspLen[i] = restLength; }
            AirTime = 0f;
        }

        void FixedUpdate()
        {
            float dt = Time.fixedDeltaTime;
            Vector3 up = transform.up;
            Vector3 vel = rb.linearVelocity;
            Speed = Vector3.Dot(vel, transform.forward);
            float absSpeed = Mathf.Abs(Speed);

            // ---------------- driver intent
            float drive = 0f, brake = 0f;
            Reversing = false;
            if (throttleIn > 0.01f)
            {
                if (Speed < -1f) brake = throttleIn; else drive = throttleIn;
            }
            if (brakeIn > 0.01f)
            {
                if (Speed > 1f) brake = Mathf.Max(brake, brakeIn);
                else if (throttleIn < 0.01f) { drive = -brakeIn; Reversing = true; }
            }

            float steerRate = Mathf.Abs(steerIn) > Mathf.Abs(steerSmooth) ? 3.4f : 5.5f;
            steerSmooth = Mathf.MoveTowards(steerSmooth, steerIn, steerRate * dt);
            float steerAngle = steerSmooth * maxSteer * Mathf.Lerp(1f, 0.34f, Mathf.Clamp01(absSpeed / 38f));

            // ---------------- wheels
            int down = 0;
            float slipSum = 0f, loadSum = 0f;
            Surface mainS = MainSurface;
            float bestLoad = -1f;
            for (int i = 0; i < 4; i++)
            {
                bool front = i < 2;
                Vector3 mount = transform.TransformPoint(CarBuilder.Mounts[i]);
                float rayLen = restLength + CarBuilder.WheelRadius;
                if (Physics.Raycast(mount, -up, out RaycastHit hit, rayLen, Physics.DefaultRaycastLayers, QueryTriggerInteraction.Ignore))
                {
                    grounded[i] = true; down++;
                    float len = hit.distance - CarBuilder.WheelRadius;
                    float comp = restLength - len;
                    float compVel = (comp - lastComp[i]) / dt;
                    lastComp[i] = comp;
                    suspLen[i] = len;
                    compression[i] = comp / restLength;
                    float springF = Mathf.Max(0f, comp * springK + compVel * damper);
                    springF = Mathf.Min(springF, rb.mass * 9.81f * 2.2f);
                    rb.AddForceAtPosition(up * springF, mount);

                    contact[i] = hit.point; contactNormal[i] = hit.normal;
                    Surface s = SurfaceMap.Get(hit.collider, hit.point, hit.normal);
                    surface[i] = s;
                    if (springF > bestLoad) { bestLoad = springF; mainS = s; }

                    Vector3 fwd = front ? Quaternion.AngleAxis(steerAngle, up) * transform.forward : transform.forward;
                    fwd = Vector3.ProjectOnPlane(fwd, hit.normal).normalized;
                    Vector3 side = Vector3.Cross(hit.normal, fwd);
                    Vector3 pv = rb.GetPointVelocity(hit.point);
                    float vf = Vector3.Dot(pv, fwd), vs = Vector3.Dot(pv, side);

                    float grip = SurfaceMap.Grip(s);
                    float latStiff = front ? 0.95f : 0.9f;
                    if (!front && handbrakeIn) { grip *= 0.5f; latStiff *= 0.3f; }
                    // sliding tires keep sliding a bit (fun, catchable drifts)
                    float slipAngle = Mathf.Abs(vs) / Mathf.Max(4f, Mathf.Abs(vf));
                    if (!front) grip *= Mathf.Lerp(1f, 0.82f, Mathf.Clamp01((slipAngle - 0.15f) * 3f));

                    float quarter = rb.mass * 0.25f;
                    float latF = -vs * quarter / dt * latStiff;
                    float longF = 0f;
                    if (Mathf.Abs(drive) > 0f)
                    {
                        float share = front ? 0.4f : 0.6f;
                        float top = drive > 0f ? topSpeed : reverseTop;
                        float curve = Mathf.Clamp01(1f - Mathf.Pow(Mathf.Clamp01(Mathf.Abs(Speed) / top), 2.2f));
                        if (drive < 0f && Speed > 0.5f) curve = 0f;
                        longF += drive * engineForce * (drive > 0f ? 1f : 0.6f) * curve * share * 0.5f;
                    }
                    if (brake > 0f)
                    {
                        float stop = Mathf.Min(brakeForce * 0.25f * brake, Mathf.Abs(vf) * quarter / dt);
                        longF -= Mathf.Sign(vf) * stop;
                    }
                    if (!front && handbrakeIn)
                    {
                        float stop = Mathf.Min(brakeForce * 0.3f, Mathf.Abs(vf) * quarter / dt);
                        longF -= Mathf.Sign(vf) * stop;
                    }
                    // rolling resistance + soft ground drag
                    longF -= vf * quarter * (0.02f + SurfaceMap.Drag(s) * 0.035f);
                    if (Mathf.Abs(drive) < 0.01f && brake < 0.01f)
                    {
                        longF -= Mathf.Clamp(vf, -1f, 1f) * quarter * 0.9f;
                        // parked: hold position on slopes
                        if (Mathf.Abs(vf) < 1.2f && absSpeed < 1.5f) longF -= vf * quarter / dt * 0.5f;
                    }

                    float maxF = grip * springF * 1.1f + 200f;
                    Vector2 f = new Vector2(longF, latF);
                    float mag = f.magnitude;
                    float ws = 0f;
                    if (mag > maxF)
                    {
                        ws = Mathf.Clamp01((mag - maxF) / (maxF + 1f));
                        f *= maxF / mag;
                    }
                    wheelSlip[i] = Mathf.Max(ws, Mathf.Clamp01((slipAngle - 0.2f) * 1.6f) * Mathf.Clamp01(Mathf.Abs(vs) / 4f));
                    if (!front && handbrakeIn && absSpeed > 4f) wheelSlip[i] = Mathf.Max(wheelSlip[i], 0.7f);
                    slipSum += wheelSlip[i];
                    loadSum += springF;
                    Vector3 at = hit.point + up * 0.32f;
                    rb.AddForceAtPosition(fwd * f.x + side * f.y, at);

                    float spinRate = vf / CarBuilder.WheelRadius;
                    if (Mathf.Abs(drive) > 0.6f && ws > 0.3f) spinRate += Mathf.Sign(drive) * 30f;
                    if ((!front && handbrakeIn) || brake > 0.95f && ws > 0.2f) spinRate *= 0.1f;
                    spinAngle[i] += spinRate * Mathf.Rad2Deg * dt;
                }
                else
                {
                    grounded[i] = false;
                    lastComp[i] = 0f;
                    suspLen[i] = Mathf.MoveTowards(suspLen[i], restLength, dt * 3f);
                    compression[i] = 0f;
                    wheelSlip[i] = 0f;
                    spinAngle[i] += (Mathf.Abs(drive) > 0.1f ? drive * 40f : Speed / CarBuilder.WheelRadius) * Mathf.Rad2Deg * dt * 0.5f;
                }
            }
            WheelsDown = down;
            MainSurface = mainS;
            Slip = down > 0 ? Mathf.Clamp01(slipSum / Mathf.Max(1, down) * 1.4f) : 0f;
            Load = loadSum / (rb.mass * 9.81f);

            // anti-roll bars
            for (int axle = 0; axle < 2; axle++)
            {
                int l = axle * 2, r = l + 1;
                if (!grounded[l] && !grounded[r]) continue;
                float diff = (grounded[l] ? compression[l] : 0f) - (grounded[r] ? compression[r] : 0f);
                float ar = diff * antiRoll;
                if (grounded[l]) rb.AddForceAtPosition(up * ar, transform.TransformPoint(CarBuilder.Mounts[l]));
                if (grounded[r]) rb.AddForceAtPosition(-up * ar, transform.TransformPoint(CarBuilder.Mounts[r]));
            }

            // aero + downforce
            rb.AddForce(-vel * vel.magnitude * 0.55f);
            if (down > 0) rb.AddForce(-up * absSpeed * absSpeed * 2.6f);

            // air control and airtime
            if (down == 0)
            {
                AirTime += dt;
                rb.AddForce(Vector3.down * 2.4f, ForceMode.Acceleration);
                Vector3 torque = new Vector3((throttleIn - brakeIn) * 2.2f, steerIn * 2.4f, -steerIn * 1.2f);
                rb.AddRelativeTorque(torque, ForceMode.Acceleration);
                wasAir = AirTime > 0.35f;
            }
            else
            {
                if (wasAir) Landed?.Invoke(AirTime);
                wasAir = false;
                AirTime = 0f;
                // a little yaw help so drifts feel controllable
                if (handbrakeIn && absSpeed > 5f) rb.AddRelativeTorque(new Vector3(0, steerSmooth * 1.6f, 0), ForceMode.Acceleration);
            }

            // self-righting when stuck on the roof/side
            if (up.y < 0.25f && absSpeed < 2f && rb.angularVelocity.magnitude < 1.5f)
            {
                Vector3 axis = Vector3.Cross(up, Vector3.up);
                rb.AddTorque(axis.normalized * 6f, ForceMode.Acceleration);
                rb.AddForce(Vector3.up * 4f, ForceMode.Acceleration);
            }

            // water: buoyancy + heavy drag
            float wl = World.WaterLevelAt(transform.position.x, transform.position.z);
            var lake = World.LakeAt(transform.position.x, transform.position.z, 4f);
            bool frozen = lake != null && lake.frozen;
            float depth = wl + 0.2f - (transform.position.y + 0.6f);
            InWater = !frozen && depth > 0f;
            if (InWater)
            {
                rb.AddForce(Vector3.up * Mathf.Min(depth, 1.5f) * 7.5f, ForceMode.Acceleration);
                rb.linearVelocity = Vector3.Lerp(rb.linearVelocity, new Vector3(0, rb.linearVelocity.y, 0), dt * 1.4f);
            }

            // gears for sound
            shiftTimer -= dt;
            float[] gearTop = { 0f, 9f, 17f, 26f, 35f, 99f };
            if (Reversing) Gear = -1;
            else
            {
                if (Gear < 1) Gear = 1;
                if (shiftTimer <= 0f)
                {
                    if (absSpeed > gearTop[Gear] && Gear < 5) { Gear++; shiftTimer = 0.45f; }
                    else if (Gear > 1 && absSpeed < gearTop[Gear - 1] - 3f) { Gear--; shiftTimer = 0.35f; }
                }
            }
            float lo = Gear <= 1 ? 0f : gearTop[Gear - 1], hi = Gear < 1 ? reverseTop : gearTop[Gear];
            if (Gear == 5) hi = topSpeed;
            float g01 = Mathf.Clamp01((absSpeed - lo) / Mathf.Max(1f, hi - lo));
            float targetRpm = 900f + g01 * 5400f + (Gear <= 1 ? 0f : 900f);
            if (down == 0 || Slip > 0.5f) targetRpm += Mathf.Abs(throttleIn) * 1800f;
            if (absSpeed < 1f) targetRpm = 900f + Mathf.Max(throttleIn, brakeIn) * 2600f;
            Rpm = Mathf.Lerp(Rpm, Mathf.Min(targetRpm, 7000f), dt * (shiftTimer > 0.2f ? 6f : 10f));

            Vector3 lv = transform.InverseTransformDirection(vel);
            DriftAngle = absSpeed > 4f ? Mathf.Atan2(lv.x, Mathf.Abs(lv.z)) * Mathf.Rad2Deg : 0f;
        }

        void Update()
        {
            // wheel visuals
            Vector3 up = transform.up;
            for (int i = 0; i < 4; i++)
            {
                Vector3 m = CarBuilder.Mounts[i];
                wheelVis[i].localPosition = new Vector3(m.x, m.y - suspLen[i], m.z);
                float yaw = i < 2 ? steerSmooth * maxSteer * Mathf.Lerp(1f, 0.34f, Mathf.Clamp01(Mathf.Abs(Speed) / 38f)) : 0f;
                wheelVis[i].localRotation = Quaternion.Euler(0, yaw, 0);
                bool right = m.x > 0f;
                wheelSpin[i].localRotation = right ? Quaternion.Euler(0, 180f, 0) * Quaternion.Euler(-spinAngle[i], 0, 0) : Quaternion.Euler(spinAngle[i], 0, 0);
            }

            // tunnels darken the car and switch lights on
            tunnelTimer -= Time.deltaTime;
            if (tunnelTimer <= 0f)
            {
                tunnelTimer = 0.15f;
                var t = Tubes.At(transform.position + Vector3.up);
                InTunnel = t != null;
                float target = 1f;
                if (t != null) target = Mathf.Lerp(1f, t.style == TubeStyle.Ice ? 0.35f : 0.12f, t.Depth01(transform.position));
                exposure = target;
            }
            float cur = Mats.Car.GetFloat("_ExposureMul");
            float e = Mathf.MoveTowards(cur, exposure, Time.deltaTime * 2f);
            Mats.Car.SetFloat("_ExposureMul", e);
            Mats.CarGlass.SetFloat("_ExposureMul", e);

            float night = Game.I != null && Game.I.sky != null ? Game.I.sky.Night : 0f;
            bool auto = night > 0.45f || InTunnel;
            LightsOn = lightMode == 1 || (lightMode == 0 && auto);
            if (headLight.enabled != LightsOn) headLight.enabled = LightsOn;
            headMat.SetFloat("_GlowBoost", LightsOn ? 2.2f : 0f);
            bool braking = brakeIn > 0.05f && Speed > 0.5f || handbrakeIn;
            tailMat.SetFloat("_GlowBoost", braking ? 2.4f : (LightsOn ? 0.9f : 0f) + (Reversing ? 1.5f : 0f));
            bool beams = LightsOn && (night > 0.35f || InTunnel);
            if (beamR.enabled != beams) beamR.enabled = beams;
            if (beams) beamMat.SetFloat("_Intensity", InTunnel ? 0.07f : 0.12f);
        }

        void OnCollisionEnter(Collision c)
        {
            float impulse = c.impulse.magnitude / rb.mass;
            if (impulse > 2.5f) Impact?.Invoke(impulse);
        }
    }
}
