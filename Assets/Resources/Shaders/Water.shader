// Faceted animated water: vertex waves, flat normals from screen derivatives,
// fresnel sky reflection, sun glints and whitecaps.
Shader "Backroads/Water"
{
    Properties
    {
        _Shallow ("Shallow", Color) = (0.25, 0.62, 0.68, 1)
        _Deep ("Deep", Color) = (0.08, 0.32, 0.48, 1)
        _WaveAmp ("Wave Amplitude", Float) = 0.45
        _WaveScale ("Wave Scale", Float) = 0.045
        _Alpha ("Alpha", Range(0,1)) = 0.86
    }
    SubShader
    {
        Tags { "Queue"="Transparent-20" "RenderType"="Transparent" "IgnoreProjector"="True" }
        Pass
        {
            Tags { "LightMode"="ForwardBase" }
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite On
            Cull Back
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"
            #include "Lighting.cginc"

            fixed4 _Shallow;
            fixed4 _Deep;
            float _WaveAmp;
            float _WaveScale;
            float _Alpha;
            float _BR_NightGlow;
            float4 _BR_AmbSky;
            float4 _BR_AmbEq;
            float4 _BR_FogColor;
            float4 _BR_FogParams;
            float4 _BR_SkyHorizon;

            struct appdata { float4 vertex : POSITION; };
            struct v2f { float4 pos : SV_POSITION; float3 wpos : TEXCOORD0; float crest : TEXCOORD1; };

            float Wave(float2 p, float t)
            {
                float w = sin(p.x * _WaveScale * 1.0 + t * 1.10) * 0.55;
                w += sin((p.x * 0.6 + p.y * 0.8) * _WaveScale * 1.7 + t * 1.55) * 0.35;
                w += sin((p.y * 0.9 - p.x * 0.4) * _WaveScale * 2.9 + t * 2.10) * 0.18;
                return w;
            }

            v2f vert(appdata v)
            {
                v2f o;
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                float w = Wave(wpos.xz, _Time.y);
                wpos.y += w * _WaveAmp;
                o.crest = w;
                o.wpos = wpos;
                o.pos = UnityWorldToClipPos(wpos);
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float3 n = normalize(cross(ddx(i.wpos), ddy(i.wpos)));
                if (n.y < 0) n = -n;
                float3 V = normalize(_WorldSpaceCameraPos.xyz - i.wpos);
                float3 L = normalize(_WorldSpaceLightPos0.xyz);
                float fres = pow(1.0 - saturate(dot(n, V)), 3.0);
                float3 baseCol = lerp(_Deep.rgb, _Shallow.rgb, saturate(0.5 + i.crest * 0.5));
                float3 lightCol = _BR_AmbEq.rgb + _LightColor0.rgb * saturate(dot(n, L)) * 0.6;
                float3 col = baseCol * lightCol;
                col = lerp(col, _BR_SkyHorizon.rgb, fres * 0.75);
                float3 R = reflect(-V, n);
                float spec = pow(saturate(dot(R, L)), 90.0);
                col += _LightColor0.rgb * spec * 1.4;
                float foam = smoothstep(0.62, 0.95, i.crest);
                col = lerp(col, lightCol * 1.1 + 0.05, foam * 0.55);
                float d = distance(_WorldSpaceCameraPos.xyz, i.wpos);
                float f = saturate((d - _BR_FogParams.x) / max(1.0, _BR_FogParams.y - _BR_FogParams.x));
                f = f * f * (3.0 - 2.0 * f) * _BR_FogParams.z;
                col = lerp(col, _BR_FogColor.rgb, f);
                return fixed4(col, lerp(_Alpha, 1.0, max(fres, f)));
            }
            ENDCG
        }
    }
    Fallback Off
}
