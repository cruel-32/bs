shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
uniform bool swallow;
void vertex() {
    float phase = INSTANCE_CUSTOM.x * TAU;
    float flap = sin(clock * (swallow ? 9.0 : 23.0) + phase);
    if (swallow) flap *= smoothstep(-0.7, 0.5, sin(clock*1.3+phase));
    float angle = swallow ? 0.14+flap*0.58 : 0.49+flap*0.92;
    VERTEX.y += abs(VERTEX.x)*sin(angle);
    VERTEX.x *= cos(angle);
}
void fragment() {
    ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
}
