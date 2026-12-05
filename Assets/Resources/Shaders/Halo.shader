// Camera-facing additive light halos, batched: every vertex stores its halo center,
// uv = corner (-1..1), uv2.x = size, uv2.y = mode (0 night-only, 1 always, 2 blink, 3 flicker), normal.x = phase.
Shader "Backroads/Halo"
{
    Properties { _Intensity ("Intensity", Float) = 1 }
    SubShader
    {
        Tags { "Queue"="Transparent+10" "RenderType"="Transparent" "IgnoreProjector"="True" }
        Blend One One
        ZWrite Off
        Cull Off
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float _Intensity;
            float _BR_NightGlow;
            float4 _BR_FogParams;

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                fixed4 color : COLOR;
                float2 uv : TEXCOORD0;
                float2 uv2 : TEXCOORD1;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                fixed4 color : COLOR;
                float2 uv : TEXCOORD0;
            };

            v2f vert(appdata v)
            {
                v2f o;
                float3 vc = UnityObjectToViewPos(v.vertex.xyz);
                float size = v.uv2.x;
                float mode = v.uv2.y;
                float phase = v.normal.x;
                float t = _Time.y;
                float k = 1.0;
                if (mode < 0.5) k = _BR_NightGlow;
                else if (mode < 1.5) k = 1.0;
                else if (mode < 2.5) k = (frac(t * 0.75 + phase) < 0.18 ? 1.0 : 0.04) * max(_BR_NightGlow, 0.35);
                else k = (0.78 + 0.22 * sin(t * 13.0 + phase * 7.0) * sin(t * 7.3 + phase)) * max(_BR_NightGlow, 0.5);
                float dist = length(vc);
                // grow slightly with distance so far lights still read, fade out very far
                float grow = 1.0 + saturate(dist / 300.0) * 1.5;
                vc.xy += v.uv * size * grow;
                vc += normalize(-vc) * min(size * 0.8, dist * 0.5);
                o.pos = mul(UNITY_MATRIX_P, float4(vc, 1.0));
                o.uv = v.uv;
                float fade = 1.0 - saturate((dist - _BR_FogParams.y * 0.9) / 400.0);
                o.color = v.color * (k * _Intensity * fade);
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float r = length(i.uv);
                float a = saturate(1.0 - r);
                a = a * a * 0.6 + pow(a, 8.0) * 1.2;
                return fixed4(i.color.rgb * a, 0.0);
            }
            ENDCG
        }
    }
    Fallback Off
}
