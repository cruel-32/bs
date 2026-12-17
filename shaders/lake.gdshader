shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D bed : filter_linear, repeat_disable;
uniform vec3 sun_dir;
uniform float swell;
varying vec2 p;

void vertex() {
    p = VERTEX.xz;
    VERTEX.y += swell*(sin(p.x*0.83+TIME*1.3)+sin(p.y*1.1+p.x*0.3-TIME));
}

void fragment() {
    if (length(p*vec2(0.8,1.15))>25.5) discard;
    vec2 size = vec2(textureSize(bed,0));
    float depth = texture(bed,0.5+p/(2.0*size)).r * 2.0;
    vec2 drift = TIME*vec2(0.014,0.008);
    float a = texture(grain,p*vec2(0.027,0.089)+drift).r;
    float b = texture(grain,p*vec2(0.044,0.124)-drift).r;
    float n = a*0.65+b*0.35;
    float d = depth+0.32*(n-0.5);
    vec3 view = normalize((INV_VIEW_MATRIX*vec4(VIEW,0.0)).xyz);
    vec3 normal = normalize(vec3((a-0.5)*0.55,1.0,(b-0.5)*0.63));
    float fresnel = pow(1.0-clamp(dot(normal,view),0.0,1.0),3.0);
    vec3 water = mix(vec3(0.30,0.83,0.72),vec3(0.025,0.52,0.66),smoothstep(0.08,1.32,d));
    water = mix(water,vec3(0.035,0.30,0.55),smoothstep(1.18,1.52,d));
    water = mix(water,vec3(0.56,0.82,0.97),fresnel*0.77);
    float glint = smoothstep(0.97,0.999,dot(normal,normalize(view+sun_dir)));
    float ripple = 1.0-smoothstep(0.012,0.034,abs(n-0.59));
    float rim = 1.0-smoothstep(0.06,0.19,d+0.04*sin(TIME*2.0));
    float crest = 1.0-smoothstep(0.02,0.069,abs(d-0.29-0.07*sin(TIME*1.7+p.x)));
    float foam = max(rim,crest*smoothstep(0.32,0.57,a));
    water += vec3(0.065,0.16,0.17)*ripple+glint*smoothstep(0.48,0.61,b);
    water = mix(water,vec3(0.93,1.0,0.97),foam*0.92);
    water *= 0.62+0.38*smoothstep(1.38,2.35,abs(p.y+0.48)+(n-0.5)*0.5);
    ALBEDO = OUTPUT_IS_SRGB ? water : pow(water,vec3(2.2));
}
