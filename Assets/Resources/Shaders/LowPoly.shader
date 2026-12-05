// Flat-shaded vertex-color shader for the whole world.
// color.a = sunlight exposure (dark inside caves), uv.x = wind sway weight, uv.y = glow
// (0..1 glows at night with a warm tint, >1 always glows by (uv.y - 1)).
Shader "Backroads/LowPoly"
{
    Properties
    {
        _Tint ("Tint", Color) = (1,1,1,1)
        _Spec ("Specular", Range(0,1)) = 0
        _Gloss ("Gloss", Range(2,256)) = 48
        _ExposureMul ("Exposure Multiplier", Range(0,1)) = 1
        _GlowBoost ("Glow Boost", Range(0,4)) = 0
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "Queue"="Geometry" }
        LOD 200

        CGINCLUDE
        #include "UnityCG.cginc"
        float4 _BR_Wind;        // xy = direction, z = strength, w = speed
        float _BR_NightGlow;    // 0 day .. 1 night
        float4 _BR_GlowTint;
        float4 _BR_AmbSky;
        float4 _BR_AmbEq;
        float4 _BR_AmbGround;
        float4 _BR_FogColor;
        float4 _BR_FogParams;   // x start, y end, z max amount
        float4 _BR_Shore;       // x sea level, z foam strength
        fixed4 _Tint;
        half _Spec;
        half _Gloss;
        half _ExposureMul;
        half _GlowBoost;

        float3 BR_Sway(float3 wpos, float w)
        {
            float t = _Time.y * _BR_Wind.w;
            float ph = wpos.x * 0.071 + wpos.z * 0.053;
            float s = sin(t + ph) * 0.65 + sin(t * 2.31 + ph * 1.7) * 0.35;
            return float3(_BR_Wind.x, 0.0, _BR_Wind.y) * (s * w * _BR_Wind.z);
        }

        float BR_Fog(float3 wpos)
        {
            float d = distance(_WorldSpaceCameraPos.xyz, wpos);
            float f = saturate((d - _BR_FogParams.x) / max(1.0, _BR_FogParams.y - _BR_FogParams.x));
            return f * f * (3.0 - 2.0 * f) * _BR_FogParams.z;
        }
        ENDCG

        Pass
        {
            Name "FORWARD"
            Tags { "LightMode"="ForwardBase" }
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fwdbase nolightmap nodirlightmap nodynlightmap
            #pragma target 3.0
            #include "Lighting.cginc"
            #include "AutoLight.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                fixed4 color : COLOR;
                float2 uv : TEXCOORD0;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                fixed4 color : COLOR;
                float3 wpos : TEXCOORD0;
                half3 wnormal : TEXCOORD1;
                float2 uv : TEXCOORD2;
                SHADOW_COORDS(3)
                half3 vlight : TEXCOORD4;
            };

            v2f vert(appdata v)
            {
                v2f o;
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                wpos += BR_Sway(wpos, v.uv.x);
                v.vertex = mul(unity_WorldToObject, float4(wpos, 1.0));
                o.pos = UnityObjectToClipPos(v.vertex);
                o.wpos = wpos;
                o.wnormal = UnityObjectToWorldNormal(v.normal);
                o.color = v.color;
                o.uv = v.uv;
                o.vlight = half3(0, 0, 0);
                #ifdef VERTEXLIGHT_ON
                o.vlight = Shade4PointLights(unity_4LightPosX0, unity_4LightPosY0, unity_4LightPosZ0,
                    unity_LightColor[0].rgb, unity_LightColor[1].rgb, unity_LightColor[2].rgb, unity_LightColor[3].rgb,
                    unity_4LightAtten0, wpos, o.wnormal);
                #endif
                TRANSFER_SHADOW(o)
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                half3 n = normalize(i.wnormal);
                half3 albedo = i.color.rgb * _Tint.rgb;
                half expo = i.color.a * _ExposureMul;
                fixed shadow = SHADOW_ATTENUATION(i);
                half ndl = saturate(dot(n, _WorldSpaceLightPos0.xyz));
                half3 sun = _LightColor0.rgb * (ndl * shadow * expo);
                half up = n.y;
                half3 amb = up > 0 ? lerp(_BR_AmbEq.rgb, _BR_AmbSky.rgb, up) : lerp(_BR_AmbEq.rgb, _BR_AmbGround.rgb, -up);
                amb *= lerp(0.16, 1.0, expo);
                half3 col = albedo * (amb + sun + i.vlight);
                if (_Spec > 0.001)
                {
                    half3 V = normalize(_WorldSpaceCameraPos.xyz - i.wpos);
                    half3 H = normalize(V + _WorldSpaceLightPos0.xyz);
                    col += _LightColor0.rgb * (pow(saturate(dot(n, H)), _Gloss) * _Spec * shadow * expo);
                    half fres = pow(1.0 - saturate(dot(n, V)), 4.0);
                    col += _BR_AmbSky.rgb * fres * _Spec * 0.35 * expo;
                }
                half g = i.uv.y;
                half3 emis = g > 1.0 ? albedo * (g - 1.0) : lerp(albedo, _BR_GlowTint.rgb, 0.65) * (g * _BR_NightGlow * 1.7);
                col += emis + albedo * _GlowBoost;
                // breaking surf along the shoreline
                float dy = i.wpos.y - _BR_Shore.x;
                if (dy > -0.35 && dy < 0.45 && n.y > 0.6)
                {
                    float band = 1.0 - abs(dy - 0.05) / 0.4;
                    float wave = 0.5 + 0.5 * sin(_Time.y * 1.7 + i.wpos.x * 0.09 + i.wpos.z * 0.07);
                    col = lerp(col, (amb + sun) * 1.05, saturate(band * wave) * _BR_Shore.z);
                }
                col = lerp(col, _BR_FogColor.rgb, BR_Fog(i.wpos));
                return fixed4(col, 1.0);
            }
            ENDCG
        }

        Pass
        {
            Name "FORWARD_ADD"
            Tags { "LightMode"="ForwardAdd" }
            Blend One One
            ZWrite Off
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fwdadd
            #pragma target 3.0
            #include "Lighting.cginc"
            #include "AutoLight.cginc"

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                fixed4 color : COLOR;
                float2 uv : TEXCOORD0;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                fixed4 color : COLOR;
                float3 wpos : TEXCOORD0;
                half3 wnormal : TEXCOORD1;
                LIGHTING_COORDS(2, 3)
            };

            v2f vert(appdata v)
            {
                v2f o;
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                wpos += BR_Sway(wpos, v.uv.x);
                v.vertex = mul(unity_WorldToObject, float4(wpos, 1.0));
                o.pos = UnityObjectToClipPos(v.vertex);
                o.wpos = wpos;
                o.wnormal = UnityObjectToWorldNormal(v.normal);
                o.color = v.color;
                TRANSFER_VERTEX_TO_FRAGMENT(o)
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                half3 n = normalize(i.wnormal);
                half3 L = normalize(UnityWorldSpaceLightDir(i.wpos));
                half atten = LIGHT_ATTENUATION(i);
                half ndl = saturate(dot(n, L) * 0.85 + 0.15);
                half3 col = i.color.rgb * _Tint.rgb * _LightColor0.rgb * (ndl * atten);
                col *= 1.0 - BR_Fog(i.wpos);
                return fixed4(col, 0.0);
            }
            ENDCG
        }

        Pass
        {
            Name "SHADOWCASTER"
            Tags { "LightMode"="ShadowCaster" }
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_shadowcaster
            #pragma target 3.0

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float2 uv : TEXCOORD0;
            };

            struct v2f
            {
                V2F_SHADOW_CASTER;
            };

            v2f vert(appdata v)
            {
                v2f o;
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                wpos += BR_Sway(wpos, v.uv.x);
                v.vertex = mul(unity_WorldToObject, float4(wpos, 1.0));
                TRANSFER_SHADOW_CASTER_NORMALOFFSET(o)
                return o;
            }

            float4 frag(v2f i) : SV_Target
            {
                SHADOW_CASTER_FRAGMENT(i)
            }
            ENDCG
        }
    }
    Fallback Off
}
