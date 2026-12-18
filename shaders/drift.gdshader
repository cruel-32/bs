shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float clock;
uniform vec2 strength = vec2(1.0);
uniform int mode; // 0 꽃가루, 1 연기, 2 불티
void vertex() {
    float seed = INSTANCE_CUSTOM.x;
    float t = fract(seed+clock*(mode==2 ? 0.68 : 0.21));
    vec3 p = MODEL_MATRIX[3].xyz;
    float size;
    if (mode==0) {
        vec3 wind = vec3(clock*0.48,clock*0.12,clock*0.17);
        vec3 offset = mod(INSTANCE_CUSTOM.xyz*16.0+wind-p,16.0)-8.0;
        float dy = mod(INSTANCE_CUSTOM.y*4.2+wind.y-p.y,4.2)-2.1;
        offset.y = dy+1.6+0.22*sin(clock+seed*61.0);
        p += offset;
        size = 0.068*(1.0-smoothstep(1.6,2.1,abs(dy)))*(1.0-smoothstep(5.0,8.0,length(offset.xz)))*(0.7+0.3*sin(clock*2.0+seed*96.0));
    } else {
        p += vec3(t*t*2.3+sin(t*5.0+seed*7.0)*t*0.42,5.1*t,t*t*0.68);
        size = 0.48+1.48*t;
        if (mode==2) {
            p -= vec3(t*t*1.93,3.0*t,0.0);
            size = 0.075*(1.0-t);
        }
    }
    COLOR.a = mode==1 ? 0.58*smoothstep(0.0,0.12,t)*(1.0-t) : 0.93;
    COLOR.a *= mix(strength.x,strength.y,INSTANCE_CUSTOM.w);
    POSITION = PROJECTION_MATRIX*(VIEW_MATRIX*vec4(p,1.0)+vec4(VERTEX.xy*size,0.0,0.0));
}
void fragment() {
    vec2 d = UV*2.0-1.0;
    float r = dot(d,d);
    vec3 c = mode==1 ? vec3(0.84,0.82,0.77) : vec3(1.0,0.88,0.35);
    ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
    ALPHA = COLOR.a*(1.0-smoothstep(mode==1 ? 0.14 : 0.01,1.0,r));
}
