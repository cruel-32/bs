shader_type sky;
// 그림 같은 하늘: 그라데이션 + 태양 글로우 + 흘러가는 노이즈 구름

uniform vec4 zenith_color : source_color = vec4(0.09, 0.37, 0.73, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.58, 0.80, 0.93, 1.0);
uniform vec4 ground_color : source_color = vec4(0.45, 0.52, 0.60, 1.0);
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.68, 0.74, 0.88, 1.0);
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
uniform bool linear_sky;
uniform sampler2D ridges : filter_linear, repeat_enable;
uniform float cloud_speed = 0.004;
uniform float sun_disk_cos = 0.9995;

void sky() {
    vec3 d = EYEDIR;
    float up = clamp(d.y, 0.0, 1.0);
    vec3 col = mix(horizon_color.rgb, zenith_color.rgb, pow(up, 0.42));
    if (d.y < 0.0) {
        col = mix(horizon_color.rgb, ground_color.rgb, clamp(-d.y * 4.0, 0.0, 1.0));
    }

    if (LIGHT0_ENABLED) {
        vec3 lc = LIGHT0_COLOR * LIGHT0_ENERGY;
        float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
        col += lc * (pow(sd, 64.0) * 0.35 + pow(sd, 6.0) * 0.10);
        float disk = smoothstep(sun_disk_cos, sun_disk_cos + 0.0002, sd);
        col = mix(col, lc * 4.0, disk);
    }

    if (d.y > 0.0) {
        vec2 uv = d.xz / (d.y + 0.12) * 0.18;
        vec2 drift = vec2(1.0, 0.4) * TIME * cloud_speed;
        float n = texture(cloud_noise, uv + drift).r * 0.65
                + texture(cloud_noise, uv * 2.3 - drift * 1.5).r * 0.35;
        float c = smoothstep(cloud_coverage, cloud_coverage + 0.085, n);
        float dense = smoothstep(cloud_coverage + 0.05, cloud_coverage + 0.35, n);
        float edge = texture(cloud_noise,uv+drift+vec2(0.003,0.008)).r;
        vec3 cc = mix(cloud_shade.rgb, cloud_color.rgb, smoothstep(-0.07,0.08,n-edge+0.09*dense));
        col = mix(col, cc, c * smoothstep(0.0, 0.18, d.y) * 0.95);
    }

    // 지평선의 세 겹 산맥. 같은 경도 표본에서 능선과 면의 명암을 얻는다.
    if (d.y < 0.42 && d.y > -0.30) {
        float u = atan(d.z,d.x)/TAU;
        vec4 ridge = texture(ridges,vec2(u,0.5));
        float facet = texture(ridges,vec2(u+0.122*(ridge.r-d.y),0.5)).a;
        float light = smoothstep(0.49,0.66,facet+0.28*(ridge.r-d.y));
        vec3 alpine = mix(vec3(0.33,0.49,0.68),vec3(0.58,0.71,0.81),light);
        float snow = smoothstep(0.18,0.193,d.y+(facet-0.5)*0.06);
        alpine = mix(alpine,mix(vec3(0.56,0.69,0.82),vec3(0.86,0.92,0.97),light),snow);
        vec3 hills = mix(vec3(0.22,0.43,0.53),vec3(0.36,0.58,0.64),light);
        vec3 foot = mix(vec3(0.17,0.37,0.39),vec3(0.28,0.51,0.49),ridge.a);
        vec3 layers = mix(alpine,hills,1.0-smoothstep(ridge.g-0.003,ridge.g,d.y));
        layers = mix(layers,foot,1.0-smoothstep(ridge.b-0.003,ridge.b,d.y));
        layers = mix(vec3(0.57,0.73,0.80),layers,smoothstep(-0.015,0.13,d.y)*0.73+0.25);
        vec3 mist = vec3(0.57,0.73,0.80)+vec3(0.025,0.028,0.024)*facet;
        layers = mix(mist,layers,smoothstep(-0.10,0.02,d.y));
        if (linear_sky) layers = pow(layers,vec3(2.2));
        float top = max(ridge.r,max(ridge.g,ridge.b));
        col = mix(col,layers,(1.0-smoothstep(top-0.002,top,d.y))*smoothstep(-0.3,-0.1,d.y));
    }
    COLOR = col;
}
