shader_type spatial;
// 지형: 노이즈로 얼룩진 풀색 → 경사면은 바위 → 고지대는 눈

uniform vec4 grass_a : source_color = vec4(0.33, 0.55, 0.18, 1.0);
uniform vec4 grass_b : source_color = vec4(0.50, 0.64, 0.22, 1.0);
uniform vec4 rock_color : source_color = vec4(0.50, 0.49, 0.50, 1.0);
uniform vec4 snow_color : source_color = vec4(0.92, 0.95, 1.0, 1.0);
uniform sampler2D contact_map : filter_linear, repeat_disable;
uniform sampler2D roads : filter_linear, repeat_disable;
uniform float snow_height = 30.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

#include "res://shaders/toon_light.gdshaderinc"

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
    wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    float n1 = texture(noise_tex, wpos.xz * 0.01).r;
    float n2 = texture(noise_tex, wpos.xz * 0.07).r;

    vec3 grass = mix(grass_a.rgb, grass_b.rgb, smoothstep(0.3, 0.7, n1));
    grass *= mix(0.9, 1.08, n2);

    float slope = 1.0 - wnorm.y;
    float rock_w = smoothstep(0.22, 0.36, slope + (n1 - 0.5) * 0.1);
    vec3 col = mix(grass, rock_color.rgb * mix(0.88, 1.06, n1), rock_w);

    float snow_w = smoothstep(snow_height, snow_height + 5.0, wpos.y + n1 * 8.0);
    snow_w *= 1.0 - smoothstep(0.45, 0.65, slope);
    vec3 snow = snow_color.rgb * vec3(0.58,0.66,0.76) * mix(0.82,1.0,smoothstep(0.38,0.62,n1+0.2*(n2-0.5)));
    col = mix(col, snow, snow_w);

    vec2 p = wpos.xz;
    float d = (1.0-texture(roads, p/4096.0+0.5).r)*8.0;
    float grain = texture(noise_tex, p*0.38).r;
    float mask = 1.0-smoothstep(2.4,3.65,d+(n2-0.5)*1.4+(grain-0.5)*0.5);
    float rut = 1.0-smoothstep(0.04,0.42,abs(d-1.65));
    vec3 biome = mix(vec3(1.0),vec3(1.22,1.01,0.73),smoothstep(180.0,850.0,p.y));
    biome = mix(biome,vec3(0.74,0.96,1.12),smoothstep(240.0,980.0,-p.y));
    col *= mix(biome,vec3(1.0),snow_w) * (0.93+0.12*grain);
    float square = 1.0 - smoothstep(8.0,11.0,length(p+vec2(46.,0.))+n2);
    vec3 soil = mix(vec3(0.34,0.20,0.10),vec3(0.60,0.43,0.235),n2*0.65+grain*0.35)*(1.0-0.13*rut);
    // Staggered paving around the well, fading into the dirt road.
    vec2 cell = p * vec2(1.65, 2.5) + 0.13 * vec2(n1, n2);
    cell.x += 0.5 * mod(floor(cell.y), 2.0);
    float tint = fract(sin(dot(floor(cell), vec2(27.1, 61.7))) * 4375.3);
    vec2 edge = abs(fract(cell) - 0.5);
    float joint = smoothstep(0.41, 0.49, length(max(edge - 0.34, 0.0)) + 0.34);
    vec3 stone = vec3(0.26, 0.205, 0.155) * (0.82 + 0.32*tint - 0.36*joint);
    ALBEDO = mix(mix(col, soil, mask), stone, square);
    ALBEDO *= 1.0 - 0.51 * texture(contact_map,p/256.0+0.5).r;
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
}
