shader_type spatial;
// 검정 스타킹 (비치는 느낌): 정면으로 보이는 곳은 살색이 살짝 비치고, 가장자리로 갈수록 진해짐
// 조명은 다른 캐릭터 재질과 같은 toon_light

uniform vec4 albedo : source_color = vec4(0.10, 0.09, 0.11, 1.0);
uniform vec4 skin : source_color = vec4(0.96, 0.78, 0.72, 1.0);
uniform float sheer : hint_range(0.0, 1.0) = 0.28;     // 비침 정도 (데니어가 낮을수록 큼)
uniform float sheer_power : hint_range(0.5, 6.0) = 2.8;

#include "res://shaders/toon_light.gdshaderinc"

void fragment() {
    float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
    ALBEDO = mix(albedo.rgb, skin.rgb * 0.55, sheer * pow(facing, sheer_power));
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
