shader_type spatial;
// 단색 오브젝트용 툰 머티리얼 (캐릭터, 나무, 바위, 유적)

uniform vec4 albedo : source_color = vec4(1.0);
// 표면 얼룩 (0 = 없음). 물체 기준 좌표의 부드러운 잡음으로 색을 살짝 어둡게 — 넓은 단색 면이 밋밋해 보이지 않게
uniform float detail : hint_range(0.0, 0.5) = 0.0;
uniform float detail_scale = 1.3;
uniform bool moss = false;
uniform sampler2D stone_noise : filter_linear_mipmap, repeat_enable;

varying vec3 obj_pos;
uniform bool see_through = true;   // 카메라와 캐릭터 사이에 끼면 비쳐 보이게 (see_through.gdshaderinc)

float _hash(vec3 p) {
    p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float _vnoise(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(_hash(i), _hash(i + vec3(1, 0, 0)), f.x),
                   mix(_hash(i + vec3(0, 1, 0)), _hash(i + vec3(1, 1, 0)), f.x), f.y),
               mix(mix(_hash(i + vec3(0, 0, 1)), _hash(i + vec3(1, 0, 1)), f.x),
                   mix(_hash(i + vec3(0, 1, 1)), _hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
    obj_pos = VERTEX;
}

#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/see_through.gdshaderinc"

void fragment() {
    if (see_through && see_through_discard((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, FRAGCOORD.xy)) {
        discard;
    }
    vec3 c = albedo.rgb;
    if (detail > 0.0) {
        vec3 q = obj_pos * detail_scale;
        float n = _vnoise(q) * 0.65 + _vnoise(q * 2.7 + 7.0) * 0.35;
        c *= 1.0 - detail * smoothstep(0.35, 0.85, n);
    }
    if (moss) {
        float n = texture(stone_noise,(obj_pos.xz+obj_pos.y*vec2(0.3,0.8))*0.17).r;
        float top = (INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y;
        c *= 0.8 + 0.32*n;
        c = mix(c,vec3(0.29,0.45,0.16),smoothstep(0.83,1.02,top*0.62+n));
    }
    ALBEDO = c;
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
