// 야숨 스타일 툰 라이팅 (공용 include)
// - 빛/그림자를 부드러운 경계의 2단계로 나눔
// - 그림자 영역에 검정 대신 푸른 틴트의 빛을 일부 남김
// - 빛 받는 쪽 실루엣에 림 라이트

uniform vec4 shadow_tint : source_color = vec4(0.45, 0.52, 0.85, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.35;
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.0;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.06;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
uniform float rim_power : hint_range(0.5, 8.0) = 3.5;
// 그림자 속 채움빛 배율 (1 = 평소, 0 = 동굴 안: 해가 가려진 곳은 빛이 전혀 없음). field.gd 가 바꿈
global uniform float shadow_fill;

void light() {
    float ndl = dot(NORMAL, LIGHT);
    if (!LIGHT_IS_DIRECTIONAL) {
        // 등불·수정 같은 점광원: 거리에 따라 부드럽게 줄어드는 2단 툰
        float lit_p = smoothstep(shade_threshold - 0.2, shade_threshold + 0.2, ndl);
        DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * mix(shadow_tint.rgb * 0.3, vec3(1.0), lit_p);
    } else {
        float lit = smoothstep(shade_threshold - shade_softness, shade_threshold + shade_softness, ndl);
        float shadow = smoothstep(0.25, 0.65, ATTENUATION);
        lit = min(lit, shadow);

        vec3 sun = LIGHT_COLOR / PI;
        vec3 band = mix(shadow_tint.rgb * shadow_strength, vec3(0.83 + 0.17*smoothstep(0.45,0.61,ndl)), lit);
        DIFFUSE_LIGHT += sun * band * mix(shadow_fill, 1.0, shadow);

        float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
        rim *= smoothstep(-0.2, 0.4, ndl);
        DIFFUSE_LIGHT += sun * rim * rim_strength * lit;
    }
}
