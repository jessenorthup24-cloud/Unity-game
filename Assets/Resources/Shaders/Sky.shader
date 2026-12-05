// Procedural sky: gradient, sunset glow, sun & moon discs, twinkling stars.
Shader "Backroads/Sky"
{
    Properties { }
    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" }
        Cull Off
        ZWrite Off
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float4 _BR_SkyTop;
            float4 _BR_SkyHorizon;
            float4 _BR_SkyGround;
            float4 _BR_SunDir;      // xyz dir, w visibility
            float4 _BR_SunColor;
            float4 _BR_MoonDir;     // xyz dir, w visibility
            float4 _BR_SunsetColor; // rgb, a strength
            float _BR_Stars;

            struct appdata { float4 vertex : POSITION; };
            struct v2f { float4 pos : SV_POSITION; float3 dir : TEXCOORD0; };

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.dir = v.vertex.xyz;
                return o;
            }

            float Hash3(float3 p)
            {
                p = frac(p * 0.3183099 + 0.1);
                p *= 17.0;
                return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float3 d = normalize(i.dir);
                float h = d.y;
                float3 col;
                if (h > 0.0) col = lerp(_BR_SkyHorizon.rgb, _BR_SkyTop.rgb, pow(saturate(h), 0.5));
                else col = lerp(_BR_SkyHorizon.rgb, _BR_SkyGround.rgb, saturate(-h * 5.0));

                float3 sd3 = normalize(_BR_SunDir.xyz);
                float sd = dot(d, sd3);
                float hz = saturate(1.0 - abs(h) * 3.0);
                col += _BR_SunsetColor.rgb * (pow(saturate(sd * 0.5 + 0.5), 5.0) * hz * _BR_SunsetColor.a);

                float above = smoothstep(-0.08, 0.02, h);
                float disc = smoothstep(0.99930, 0.99965, sd);
                col += _BR_SunColor.rgb * (disc * 2.2 + pow(saturate(sd), 600.0) * 0.8 + pow(saturate(sd), 24.0) * 0.12) * _BR_SunDir.w * above;

                float3 md3 = normalize(_BR_MoonDir.xyz);
                float md = dot(d, md3);
                float moon = smoothstep(0.99905, 0.99935, md);
                float phase = smoothstep(0.99905, 0.99935, dot(d, normalize(md3 + float3(0.012, 0.006, 0.0))));
                col += float3(0.92, 0.94, 1.0) * (moon * (1.0 - phase * 0.65) * 1.2 + pow(saturate(md), 300.0) * 0.12) * _BR_MoonDir.w * above;

                if (_BR_Stars > 0.01 && h > -0.02)
                {
                    float3 p = d * 260.0;
                    float3 c = floor(p);
                    float r = Hash3(c);
                    float3 f = frac(p) - 0.5;
                    float star = step(0.978, r) * smoothstep(0.16, 0.0, length(f));
                    float tw = 0.65 + 0.35 * sin(_Time.y * (2.0 + r * 5.0) + r * 40.0);
                    float milky = pow(saturate(1.0 - abs(dot(d, normalize(float3(0.4, 0.15, 0.9))))), 6.0);
                    col += float3(0.9, 0.93, 1.0) * star * tw * _BR_Stars * saturate(h * 6.0 + 0.2);
                    col += float3(0.18, 0.2, 0.32) * milky * _BR_Stars * 0.35 * saturate(h * 3.0);
                }
                return fixed4(col, 1.0);
            }
            ENDCG
        }
    }
    Fallback Off
}
