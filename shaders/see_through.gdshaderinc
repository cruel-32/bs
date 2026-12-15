// 시야 가림 처리 (공용 include): 카메라와 캐릭터 사이에 낀 면은 캐릭터 주변만 점무늬로 구멍을 내 비쳐 보이게 한다.
// 불투명 그대로 그리고 픽셀만 버리는 방식(디더링)이라 정렬 문제가 없다.
// 그림자 패스는 카메라가 해(빛) 쪽에 있으므로 main 카메라 위치와 비교해 건너뜀 → 그림자는 그대로 남음.
// camera_position: player.gd 가 매 프레임 넣음, player_position: 캐릭터 발 위치
global uniform vec3 camera_position;
global uniform vec3 player_position;

// 0 = 다 버림, 1 = 그대로
float see_through_alpha(vec3 world, mat4 inv_view) {
    vec3 cam = inv_view[3].xyz;
    if (distance(cam, camera_position) > 0.3) {
        return 1.0;     // 그림자 패스·다른 카메라
    }
    vec3 target = player_position + vec3(0.0, 1.0, 0.0);
    vec3 seg = target - cam;
    float len = length(seg);
    if (len < 0.5) {
        return 1.0;
    }
    if (world.y < player_position.y + 0.2) {
        return 1.0;     // 발밑 바닥은 그대로 (바닥판을 비우면 아래 지형이 보임)
    }
    vec3 dir = seg / len;
    float along = dot(world - cam, dir);
    // 캐릭터 몸 앞 0.7m 까지만 (캐릭터 자신과 바로 뒤 배경은 그대로)
    float front = smoothstep(len - 0.4, len - 0.9, along) * step(0.0, along);
    float radius = mix(0.6, 1.5, clamp(along / len, 0.0, 1.0));
    float d = length(world - cam - dir * along);
    float inside = 1.0 - smoothstep(radius * 0.65, radius, d);
    return 1.0 - inside * front * 0.85;
}

// 4x4 바이어 행렬 디더: alpha 보다 문턱이 높은 픽셀은 버림
bool see_through_discard(vec3 world, mat4 inv_view, vec2 frag) {
    float a = see_through_alpha(world, inv_view);
    if (a >= 0.999) {
        return false;
    }
    int x = int(mod(frag.x, 4.0));
    int y = int(mod(frag.y, 4.0));
    const float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
            3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
    return a <= (bayer[y * 4 + x] + 0.5) / 16.0;
}
