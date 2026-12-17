shader_type spatial;
// 외곽선 (뒤집은 껍데기): 툰 머티리얼의 next_pass 로 붙음 — 실루엣 바깥으로 화면 기준 두께만큼 밀어낸 뒷면을 진한 색으로
// 화면 픽셀 기준 두께라 멀리 있어도 선 굵기가 같음 (장난감 같은 또렷한 윤곽)
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 line_color : source_color = vec4(0.1, 0.1, 0.16, 1.0);
uniform float width_px = 2.2;
// 선 껍데기를 카메라 반대쪽으로 이만큼(m) 밀어 둠: 겹친 옷·이음매 안쪽 껍데기가 겉면을 뚫고 검게 튀지 않고
// 실루엣(뒤가 멀리 있는 가장자리)에서만 보이게
uniform float depth_push = 0.0;
uniform bool see_through = true;   // 바탕 툰 머티리얼과 함께 비쳐 보이게

#include "res://shaders/see_through.gdshaderinc"

#include "res://shaders/grove_wind.gdshaderinc"
uniform bool canopy_wind = false;

void vertex() {
    if (canopy_wind) VERTEX += grove_offset(MODEL_MATRIX[3].xyz,VERTEX.y,UV.x,TIME);
    vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    vp.xyz += normalize(vp.xyz) * depth_push;
    vec4 clip = PROJECTION_MATRIX * vp;
    vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
    vec2 dir = (PROJECTION_MATRIX * vec4(n, 0.0)).xy;
    float len = length(dir);
    if (len > 0.0001) {
        dir /= len;
        clip.xy += dir * width_px * (VIEWPORT_SIZE.y / 720.0) * 2.0 / VIEWPORT_SIZE * clip.w;   // 720p 기준 픽셀
    }
    POSITION = clip;
}

void fragment() {
    if (see_through && see_through_discard((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, FRAGCOORD.xy)) {
        discard;
    }
    ALBEDO = line_color.rgb;
}
