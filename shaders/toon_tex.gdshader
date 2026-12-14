shader_type spatial;
// 텍스처가 있는 모델(VRoid/VRM)용 툰 머티리얼 — 조명은 toon.gdshader 와 같은 toon_light 를 씀
render_mode depth_prepass_alpha;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;

#include "res://shaders/toon_light.gdshaderinc"

void fragment() {
    vec4 t = texture(albedo_tex, UV) * albedo;
    ALBEDO = t.rgb;
    ALPHA = t.a;
    ALPHA_SCISSOR_THRESHOLD = alpha_cut;
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
