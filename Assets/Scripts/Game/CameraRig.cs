using UnityEngine;

namespace Backroads
{
    /// <summary>Chase / far chase / hood / cinematic roadside cameras with touch orbit and collision.</summary>
    public class CameraRig : MonoBehaviour
    {
        public CarController car;
        public int mode;
        public static readonly string[] ModeNames = { "Chase", "Far", "Hood", "Cinematic" };
        Camera cam;
        Vector3 vel;
        Quaternion heading = Quaternion.identity;
        float yawOff, pitchOff, orbitHold, shake, fovKick;
        Vector3 cineSpot; bool cineValid;
        float cineTimer;

        void Awake()
        {
            cam = GetComponent<Camera>();
            mode = Settings.Camera;
        }

        public void Snap()
        {
            if (car == null) return;
            heading = Quaternion.LookRotation(Flat(car.transform.forward));
            yawOff = 0; pitchOff = 0;
            cineValid = false;
            Vector3 target = car.transform.position + Vector3.up * 1.4f;
            transform.position = target - heading * Vector3.forward * 7f + Vector3.up * 2.4f;
            transform.rotation = Quaternion.LookRotation(target - transform.position);
            vel = Vector3.zero;
        }

        public void NextMode()
        {
            mode = (mode + 1) % ModeNames.Length;
            Settings.Camera = mode;
            cineValid = false;
            yawOff = 0; pitchOff = 0;
        }

        public void Orbit(Vector2 delta)
        {
            yawOff += delta.x * 0.22f;
            pitchOff = Mathf.Clamp(pitchOff - delta.y * 0.12f, -12f, 50f);
            orbitHold = 1.6f;
        }

        public void Shake(float amount) { shake = Mathf.Min(1.2f, shake + amount); }
        public void Kick(float fov) { fovKick = Mathf.Max(fovKick, fov); }

        static Vector3 Flat(Vector3 v) { v.y = 0; return v.sqrMagnitude > 1e-4f ? v.normalized : Vector3.forward; }

        void LateUpdate()
        {
            if (car == null) return;
            float dt = Time.deltaTime;
            float spd = Mathf.Abs(car.Speed);
            Vector3 carPos = car.transform.position;
            orbitHold -= dt;
            if (orbitHold <= 0f)
            {
                yawOff = Mathf.LerpAngle(yawOff, 0f, dt * 2.2f);
                pitchOff = Mathf.Lerp(pitchOff, 0f, dt * 2.2f);
            }
            fovKick = Mathf.MoveTowards(fovKick, 0f, dt * 8f);
            shake = Mathf.MoveTowards(shake, 0f, dt * 2.5f);
            Vector3 shakeOff = shake > 0.01f ? Random.insideUnitSphere * shake * 0.15f : Vector3.zero;

            if (mode == 2)
            {
                transform.position = car.transform.TransformPoint(new Vector3(0, 1.72f, 0.45f)) + shakeOff * 0.3f;
                transform.rotation = car.transform.rotation * Quaternion.Euler(4f + pitchOff * 0.3f, yawOff, 0);
                cam.fieldOfView = Mathf.Lerp(cam.fieldOfView, 70f + Mathf.Clamp(spd * 0.25f, 0f, 12f) + fovKick, dt * 4f);
                return;
            }

            if (mode == 3)
            {
                Cinematic(dt, carPos, spd);
                return;
            }

            // chase: follow the travel direction (or the nose when slow / reversing)
            Vector3 fwd = Flat(car.transform.forward);
            Vector3 v = car.rb.linearVelocity; v.y = 0;
            if (car.Speed > 6f && v.magnitude > 6f) fwd = Vector3.Slerp(fwd, v.normalized, 0.35f);
            heading = Quaternion.Slerp(heading, Quaternion.LookRotation(fwd), dt * (car.WheelsDown == 0 ? 1.2f : 3.6f));
            bool far = mode == 1;
            float dist = (far ? 11.5f : 6.9f) + spd * (far ? 0.05f : 0.035f);
            float height = far ? 4.3f : 2.35f;
            Vector3 target = carPos + Vector3.up * 1.35f;
            Quaternion orbit = heading * Quaternion.Euler(pitchOff, yawOff, 0);
            Vector3 desired = target - orbit * Vector3.forward * dist + Vector3.up * (height - 1.35f + pitchOff * 0.03f);

            // keep out of terrain and walls
            Vector3 dir = desired - target;
            float len = dir.magnitude;
            if (Physics.SphereCast(target, 0.4f, dir / len, out RaycastHit hit, len, Physics.DefaultRaycastLayers, QueryTriggerInteraction.Ignore))
                desired = target + dir / len * Mathf.Max(1.2f, hit.distance - 0.15f);
            if (!car.InTunnel)
            {
                float g = World.GroundHeight(desired.x, desired.z);
                if (desired.y < g + 0.8f) desired.y = g + 0.8f;
                float wl = World.WaterLevelAt(desired.x, desired.z);
                if (desired.y < wl + 0.6f) desired.y = wl + 0.6f;
            }

            float smooth = car.WheelsDown == 0 ? 0.14f : 0.06f;
            transform.position = Vector3.SmoothDamp(transform.position, desired, ref vel, smooth) + shakeOff;
            Vector3 look = target + fwd * Mathf.Clamp(spd * 0.08f, 0f, 3f);
            Quaternion want = Quaternion.LookRotation(look - transform.position);
            transform.rotation = Quaternion.Slerp(transform.rotation, want, dt * 14f);
            cam.fieldOfView = Mathf.Lerp(cam.fieldOfView, 58f + Mathf.Clamp(spd * 0.32f, 0f, 16f) + fovKick, dt * 3f);
        }

        void Cinematic(float dt, Vector3 carPos, float spd)
        {
            cineTimer -= dt;
            Vector3 v = car.rb.linearVelocity;
            Vector3 travel = v.sqrMagnitude > 4f ? Flat(v) : Flat(car.transform.forward);
            bool behind = cineValid && Vector3.Dot(carPos - cineSpot, travel) > 18f;
            if (!cineValid || behind || (cineSpot - carPos).sqrMagnitude > 90f * 90f || cineTimer <= 0f)
            {
                Vector3 side = Vector3.Cross(Vector3.up, travel);
                float s = Random.value > 0.5f ? 1f : -1f;
                Vector3 p = carPos + travel * Mathf.Clamp(spd * 2.2f, 18f, 55f) + side * s * Random.Range(7f, 14f);
                if (!car.InTunnel) p.y = Mathf.Max(World.GroundHeight(p.x, p.z), World.WaterLevelAt(p.x, p.z)) + Random.Range(1.2f, 4f);
                else p = carPos + travel * 25f + Vector3.up * 2f;
                cineSpot = p; cineValid = true; cineTimer = 9f;
                transform.position = p;
            }
            transform.position = cineSpot;
            Quaternion want = Quaternion.LookRotation(carPos + Vector3.up * 1.1f - transform.position);
            transform.rotation = Quaternion.Slerp(transform.rotation, want, dt * 8f);
            float d = Vector3.Distance(transform.position, carPos);
            cam.fieldOfView = Mathf.Lerp(cam.fieldOfView, Mathf.Clamp(1400f / Mathf.Max(8f, d), 22f, 60f), dt * 2f);
        }
    }
}
