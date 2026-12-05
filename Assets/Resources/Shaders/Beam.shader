// Additive light shafts (lighthouse beam, headlight cones) that fade along their length.
Shader "Backroads/Beam"
{
    Properties
    {
        _Color ("Color", Color) = (1, 0.95, 0.8, 1)
        _Intensity ("Intensity", Float) = 0.3
        _Length ("Length", Float) = 70
    }
    SubShader
    {
        Tags { "Queue"="Transparent+5" "RenderType"="Transparent" "IgnoreProjector"="True" }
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

            fixed4 _Color;
            float _Intensity;
            float _Length;

            struct appdata { float4 vertex : POSITION; fixed4 color : COLOR; float3 normal : NORMAL; };
            struct v2f { float4 pos : SV_POSITION; fixed4 color : COLOR; float t : TEXCOORD0; float facing : TEXCOORD1; };

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.color = v.color * _Color;
                o.t = saturate(length(v.vertex.xyz) / _Length);
                float3 wn = UnityObjectToWorldNormal(v.normal);
                float3 wpos = mul(unity_ObjectToWorld, v.vertex).xyz;
                float3 V = normalize(_WorldSpaceCameraPos.xyz - wpos);
                o.facing = abs(dot(wn, V));
                return o;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                float a = (1.0 - i.t);
                a = a * a * (0.3 + 0.7 * i.facing);
                return fixed4(i.color.rgb * a * _Intensity, 0.0);
            }
            ENDCG
        }
    }
    Fallback Off
}
