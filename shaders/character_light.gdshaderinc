uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.0;

uniform vec4 shade_color : source_color = vec4(0.80, 0.70, 0.78, 1.0);   // 그늘에서 곱할 색 (분홍빛 보라)
uniform vec4 deep_color : source_color = vec4(0.62, 0.55, 0.70, 1.0);    // 가장 진한 그늘
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.05;
uniform float deep_threshold : hint_range(-1.0, 1.0) = -0.45;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.10;
uniform float lit_energy : hint_range(0.3, 1.5) = 0.62;   // 해가 비추는 면 밝기
uniform float rim_strength : hint_range(0.0, 2.0) = 0.22;
uniform float rim_power : hint_range(0.5, 8.0) = 4.0;
uniform vec4 bounce_color : source_color = vec4(0.55, 0.70, 0.95, 1.0); // 그늘 쪽 하늘 반사
uniform float bounce_strength : hint_range(0.0, 1.0) = 0.10;
global uniform float shadow_fill;   // toon_light.gdshaderinc 참고 (동굴 안 0)
uniform float saturation : hint_range(0.5, 1.5) = 1.22;

void fragment() {
    vec4 t = texture(albedo_tex, UV);
#ifdef TRIPO
    vec3 base = OUTPUT_IS_SRGB ? t.rgb : pow(t.rgb,vec3(1.0/2.2));
    base = repair_surface(base, model_mm);
    t.rgb = OUTPUT_IS_SRGB ? base : pow(base,vec3(2.2));
#endif
    t *= albedo;
    vec3 c = t.rgb;
    float g = dot(c, vec3(0.299, 0.587, 0.114));
    c = mix(vec3(g), c, saturation);
    ALBEDO = c;
    ALPHA = t.a;
    if (alpha_cut > 0.0) {
        ALPHA_SCISSOR_THRESHOLD = alpha_cut;
    }
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}

void light() {
    float ndl = dot(NORMAL, LIGHT);
    if (!LIGHT_IS_DIRECTIONAL) {
        float lit_p = smoothstep(shade_threshold - 0.2, shade_threshold + 0.2, ndl);
        DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * mix(deep_color.rgb * 0.5, vec3(1.0), lit_p) * lit_energy;
    } else {
        float shadow = smoothstep(0.2, 0.7, ATTENUATION);
        float fill = mix(shadow_fill, 1.0, shadow);
        float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl) * shadow;
        float mid = smoothstep(deep_threshold - shade_softness, deep_threshold + shade_softness, ndl);
        vec3 sun = LIGHT_COLOR / PI;
        vec3 band = mix(deep_color.rgb, shade_color.rgb, mid);
        band = mix(band, vec3(1.0), lit);
        DIFFUSE_LIGHT += sun * band * lit_energy * fill;

        float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
        DIFFUSE_LIGHT += sun * fres * rim_strength * smoothstep(-0.1, 0.5, ndl) * lit;
        DIFFUSE_LIGHT += sun * bounce_color.rgb * fres * bounce_strength * (1.0 - lit) * fill;
    }
}
