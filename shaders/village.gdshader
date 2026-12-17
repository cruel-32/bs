shader_type spatial;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 local;
varying vec3 face;
void vertex() {
    local = VERTEX;
    face = NORMAL;
}

void fragment() {
    vec3 c = COLOR.rgb;
    vec2 wall = vec2(abs(face.x)>0.6 ? local.z : local.x,local.y);
    vec2 uv = abs(face.y)>0.85 ? local.xz : wall;
    float n = texture(grain,uv*0.23).r;
    float kind = UV2.x;
    float fade = 1.0-smoothstep(24.0,54.0,length(VERTEX));
    float detail = 1.0;
    if (kind>3.5) {
        vec2 grid = wall*vec2(1.77,3.2);
        grid.x += mod(floor(grid.y),2.0)*0.5;
        vec2 f = abs(fract(grid)-0.5);
        detail = 0.88+0.22*n-0.29*smoothstep(0.414,0.49,max(f.x,f.y));
    } else if (kind>2.5) {
        float row = floor((0.17-abs(local.x))/0.365+0.5);
        float tile = local.z*1.96+0.5*mod(row,2.0);
        float tint = fract(sin(floor(tile)*17.15+row*13.21)*314.19);
        float joint = smoothstep(0.43,0.49,abs(fract(tile)-0.5));
        detail = 0.80+0.24*tint+0.12*n-0.29*joint;
    } else if (kind>1.5) {
        detail = 0.80+0.33*n;
    } else if (kind>0.5) {
        detail = 0.68+0.53*texture(grain,uv*vec2(1.45,0.09)).r;
    }
    c *= mix(1.0,detail,fade);
    ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
    ROUGHNESS = 0.94;
    SPECULAR = 0.08;
}
