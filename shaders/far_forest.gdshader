shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
uniform vec3 tint = vec3(1.0);

void vertex() {
    // 셀을 불러오기 전에 나무를 지면으로 낮춘다. UV.x는 뿌리로부터의 높이다.
    float dist = distance(CAMERA_POSITION_WORLD.xz,VERTEX.xz);
    VERTEX.y -= (UV.x+0.7)*smoothstep(475.0,585.0,dist);
}

void fragment() {
    vec3 hue = COLOR.rgb*tint*1.17;
    ALBEDO = OUTPUT_IS_SRGB ? hue : pow(hue,vec3(2.2));
}
