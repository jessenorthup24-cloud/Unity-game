using UnityEngine;

namespace Backroads
{
    /// <summary>Day/night cycle: sun & moon, sky gradient, ambient, fog and the global shader inputs.</summary>
    public class SkyController : MonoBehaviour
    {
        public Light sun;
        public CarController car;
        public float timeOfDay = 15.6f;          // hours
        public float Night { get; private set; }
        public float SunElevation { get; private set; }
        float fogStart = 140f, fogEnd = 760f;
        float regionFog;

        static readonly int ID_SkyTop = Shader.PropertyToID("_BR_SkyTop"), ID_SkyHor = Shader.PropertyToID("_BR_SkyHorizon"), ID_SkyGround = Shader.PropertyToID("_BR_SkyGround");
        static readonly int ID_SunDir = Shader.PropertyToID("_BR_SunDir"), ID_SunCol = Shader.PropertyToID("_BR_SunColor"), ID_MoonDir = Shader.PropertyToID("_BR_MoonDir");
        static readonly int ID_Sunset = Shader.PropertyToID("_BR_SunsetColor"), ID_Stars = Shader.PropertyToID("_BR_Stars");
        static readonly int ID_AmbSky = Shader.PropertyToID("_BR_AmbSky"), ID_AmbEq = Shader.PropertyToID("_BR_AmbEq"), ID_AmbGround = Shader.PropertyToID("_BR_AmbGround");
        static readonly int ID_Fog = Shader.PropertyToID("_BR_FogColor"), ID_FogP = Shader.PropertyToID("_BR_FogParams");
        static readonly int ID_Night = Shader.PropertyToID("_BR_NightGlow"), ID_GlowTint = Shader.PropertyToID("_BR_GlowTint");
        static readonly int ID_Wind = Shader.PropertyToID("_BR_Wind"), ID_Shore = Shader.PropertyToID("_BR_Shore");

        void Awake()
        {
            timeOfDay = PlayerPrefs.GetFloat("time", 15.6f);
            if (timeOfDay < 0f || timeOfDay > 24f) timeOfDay = 15.6f;
        }

        /// <summary>Real minutes for a full day at the chosen speed.</summary>
        float DayMinutes
        {
            get
            {
                switch (Settings.DaySpeed)
                {
                    case 0: return 0f;
                    case 2: return 6f;
                    default: return 18f;
                }
            }
        }

        void Update()
        {
            float mins = DayMinutes;
            if (mins > 0f)
            {
                float rate = 24f / (mins * 60f);
                // nights pass a little quicker than days
                if (timeOfDay < 5.5f || timeOfDay > 20.5f) rate *= 1.6f;
                timeOfDay = Mathf.Repeat(timeOfDay + rate * Time.deltaTime, 24f);
            }
            if (Time.frameCount % 300 == 0) PlayerPrefs.SetFloat("time", timeOfDay);
            Apply();
        }

        public void SkipAhead(float hours) { timeOfDay = Mathf.Repeat(timeOfDay + hours, 24f); Apply(); }

        public string ClockText()
        {
            int h = Mathf.FloorToInt(timeOfDay), m = Mathf.FloorToInt((timeOfDay - h) * 60f);
            int h12 = h % 12 == 0 ? 12 : h % 12;
            return h12 + ":" + m.ToString("00") + (h < 12 ? " AM" : " PM");
        }

        static Color C(float r, float g, float b) { return new Color(r, g, b, 1f); }

        public void Apply()
        {
            // sun travels east -> south -> west; elevation peaks at noon
            float t = timeOfDay / 24f;
            float ang = (t - 0.25f) * Mathf.PI * 2f;            // 0 at 6am, pi/2 at noon
            float elev = Mathf.Sin(ang);
            Vector3 sunDir = new Vector3(Mathf.Cos(ang) * 0.82f, elev * 0.86f, -0.42f + elev * 0.1f).normalized;
            sunDir = Quaternion.Euler(0, -20f, 0) * sunDir;
            Vector3 moonDir = new Vector3(-sunDir.x, -sunDir.y * 0.9f + 0.12f, -sunDir.z + 0.2f).normalized;
            SunElevation = sunDir.y;

            float day = MathUtil.Smoothstep(-0.08f, 0.28f, sunDir.y);          // 0 night .. 1 full day
            float golden = Mathf.Clamp01(1f - Mathf.Abs(sunDir.y - 0.04f) / 0.22f);   // around sunrise/sunset
            float nightK = MathUtil.Smoothstep(0.08f, -0.18f, sunDir.y);
            Night = nightK;

            Color dayTop = C(0.24f, 0.5f, 0.9f), dayHor = C(0.7f, 0.84f, 0.97f);
            Color nightTop = C(0.012f, 0.02f, 0.06f), nightHor = C(0.05f, 0.07f, 0.14f);
            Color goldHor = C(1.0f, 0.58f, 0.34f), goldTop = C(0.3f, 0.36f, 0.62f);
            Color top = Color.Lerp(nightTop, dayTop, day);
            Color hor = Color.Lerp(nightHor, dayHor, day);
            top = Color.Lerp(top, goldTop, golden * 0.55f);
            hor = Color.Lerp(hor, goldHor, golden * 0.7f);

            // regional mood: warm haze in the desert, cold white in the snow
            Color fog = Color.Lerp(hor, top, 0.12f);
            float targetRegion = 0f;
            Color regionTint = fog;
            if (car != null)
            {
                var p = car.transform.position;
                var w = World.Weights(p.x, p.z);
                if (w.desert > 0.5f) { targetRegion = (w.desert - 0.5f) * 2f; regionTint = Color.Lerp(fog, C(0.95f, 0.8f, 0.62f), 0.35f * day); }
                else if (p.z > 330f || p.y > World.SnowLine(p.z)) { targetRegion = 1f; regionTint = Color.Lerp(fog, C(0.88f, 0.92f, 0.98f), 0.45f * day); }
                if (Tubes.At(p) != null) targetRegion = 0f;
            }
            regionFog = Mathf.MoveTowards(regionFog, targetRegion, Time.deltaTime * 0.3f);
            fog = Color.Lerp(fog, regionTint, regionFog);

            Shader.SetGlobalColor(ID_SkyTop, top);
            Shader.SetGlobalColor(ID_SkyHor, hor);
            Shader.SetGlobalColor(ID_SkyGround, Color.Lerp(hor, C(0.18f, 0.2f, 0.22f) * day + nightTop, 0.6f));
            Shader.SetGlobalVector(ID_SunDir, new Vector4(sunDir.x, sunDir.y, sunDir.z, MathUtil.Smoothstep(-0.12f, 0.02f, sunDir.y)));
            Color sunCol = Color.Lerp(C(1f, 0.55f, 0.28f), C(1f, 0.95f, 0.86f), MathUtil.Smoothstep(0.05f, 0.4f, sunDir.y));
            Shader.SetGlobalColor(ID_SunCol, sunCol);
            Shader.SetGlobalVector(ID_MoonDir, new Vector4(moonDir.x, moonDir.y, moonDir.z, nightK));
            Shader.SetGlobalColor(ID_Sunset, new Color(1f, 0.45f, 0.22f, golden * 0.9f));
            Shader.SetGlobalFloat(ID_Stars, nightK);

            Color ambSky = Color.Lerp(C(0.1f, 0.13f, 0.24f), C(0.56f, 0.63f, 0.76f), day);
            Color ambEq = Color.Lerp(C(0.07f, 0.08f, 0.14f), C(0.46f, 0.48f, 0.5f), day);
            Color ambGround = Color.Lerp(C(0.04f, 0.04f, 0.06f), C(0.36f, 0.32f, 0.27f), day);
            ambSky = Color.Lerp(ambSky, C(0.62f, 0.5f, 0.46f), golden * 0.35f);
            ambEq = Color.Lerp(ambEq, C(0.6f, 0.44f, 0.36f), golden * 0.35f);
            Shader.SetGlobalColor(ID_AmbSky, ambSky);
            Shader.SetGlobalColor(ID_AmbEq, ambEq);
            Shader.SetGlobalColor(ID_AmbGround, ambGround);
            RenderSettings.ambientSkyColor = ambSky;
            RenderSettings.ambientEquatorColor = ambEq;
            RenderSettings.ambientGroundColor = ambGround;

            float fs = Mathf.Lerp(70f, fogStart, day), fe = Mathf.Lerp(520f, fogEnd, day);
            fs = Mathf.Lerp(fs, fs * 0.6f, regionFog * 0.5f);
            fe = Mathf.Lerp(fe, fe * 0.8f, regionFog * 0.5f);
            Shader.SetGlobalColor(ID_Fog, fog);
            Shader.SetGlobalVector(ID_FogP, new Vector4(fs, fe, 0.92f, 0));
            Shader.SetGlobalFloat(ID_Night, MathUtil.Smoothstep(0.12f, -0.1f, sunDir.y));
            Shader.SetGlobalColor(ID_GlowTint, C(1f, 0.78f, 0.48f));
            Shader.SetGlobalVector(ID_Wind, new Vector4(0.86f, 0.5f, 0.28f, 1.3f));
            Shader.SetGlobalVector(ID_Shore, new Vector4(World.SeaLevel, 0, 0.55f, 0));

            if (sun != null)
            {
                bool useMoon = sunDir.y < -0.02f;
                Vector3 ldir = useMoon ? moonDir : sunDir;
                if (ldir.y < 0.12f) ldir = new Vector3(ldir.x, 0.12f, ldir.z).normalized;
                sun.transform.rotation = Quaternion.LookRotation(-ldir);
                if (useMoon)
                {
                    sun.color = C(0.5f, 0.6f, 0.9f);
                    sun.intensity = 0.32f * MathUtil.Smoothstep(-0.02f, -0.2f, sunDir.y);
                    sun.shadowStrength = 0.45f;
                }
                else
                {
                    sun.color = sunCol;
                    sun.intensity = 1.15f * MathUtil.Smoothstep(-0.02f, 0.18f, sunDir.y);
                    sun.shadowStrength = 0.72f;
                }
            }
        }
    }
}
