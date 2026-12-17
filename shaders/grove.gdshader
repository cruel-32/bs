shader_type spatial;
render_mode cull_disabled;
uniform vec3 needle_tint = vec3(1.0);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 local;
#include "res://shaders/toon_light.gdshaderinc"
#include "res://shaders/see_through.gdshaderinc"

#include "res://shaders/grove_wind.gdshaderinc"

void vertex() {
    local = VERTEX;
    VERTEX += grove_offset(MODEL_MATRIX[3].xyz,VERTEX.y,UV.x,TIME);
}

void fragment() {
    if (see_through_discard((INV_VIEW_MATRIX * vec4(VERTEX,1.0)).xyz, INV_VIEW_MATRIX, FRAGCOORD.xy)) discard;
    vec2 p = local.xz + local.y * vec2(0.38,0.82);
    float n = texture(grain, p*0.19).r;
    float fleck = smoothstep(0.52,0.58,n)*UV.y;
    vec3 hue = COLOR.rgb * mix(vec3(1.0),needle_tint,UV.y);
    if (!OUTPUT_IS_SRGB) hue = pow(hue,vec3(2.2));
    ALBEDO = hue * (0.94 + 0.13*n + vec3(0.19,0.11,0.01)*fleck);
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
