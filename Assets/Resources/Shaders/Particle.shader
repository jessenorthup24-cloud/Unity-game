// Soft round particles (dust, snow, smoke, sparks). _Additive = 1 switches to glowing sparks.
Shader "Backroads/Particle"
{
    Properties
    {
        _Soft ("Softness", Range(0.05, 1)) = 0.6
        [Enum(UnityEngine.Rendering.BlendMode)] _SrcBlend ("Src", Float) = 5
        [Enum(UnityEngine.Rendering.BlendMode)] _DstBlend ("Dst", Float) = 10
    }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "IgnoreProjector"="True" }
        Blend [_SrcBlend] [_DstBlend]
        ZWrite Off
        Cull Off
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float _Soft;
            float4 _BR_FogColor;
            float4 _BR_FogParams;
            float4 _BR_AmbSky;
            float4 _BR_AmbEq;
            float _SrcBlend;

            struct appdata { float4 vertex : POSITION; fixed4 color : COLOR; float2 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; fixed4 color : COLOR; float2 uv : TEXCOORD0; float fog : TEXCOORD1; };

            v2f vert(appdata v)
            {
                v2f o;
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.pos = UnityWorldToClipPos(wpos);
                o.color = v.color;
                o.uv = v.uv;
                float d = distance(_WorldSpaceCameraPos.xyz, wpos);
                float f = saturate((d - _BR_FogParams.x) / max(1.0, _BR_FogParams.y - _BR_FogParams.x));
                o.fog = f * f * _BR_FogParams.z;
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float r = length(i.uv * 2.0 - 1.0);
                float a = saturate((1.0 - r) / _Soft);
                fixed4 c = i.color;
                if (_SrcBlend > 1.5)
                {
                    // alpha blended: lit by the sky light so smoke darkens at night
                    float3 lit = c.rgb * saturate(_BR_AmbSky.rgb * 0.7 + _BR_AmbEq.rgb * 0.6 + 0.12);
                    lit = lerp(lit, _BR_FogColor.rgb, i.fog);
                    return fixed4(lit, c.a * a);
                }
                return fixed4(c.rgb * c.a * a * (1.0 - i.fog), 0.0);
            }
            ENDCG
        }
    }
    Fallback Off
}
