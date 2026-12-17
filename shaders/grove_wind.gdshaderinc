vec3 grove_offset(vec3 root, float height, float weight, float time) {
    float phase = time * 1.6 + dot(root.xz,vec2(0.32,0.16));
    vec2 bend = weight * vec2(0.045,0.024) * (sin(phase)+0.4*sin(phase*2.1+height));
    return vec3(bend.x,0.0,bend.y);
}
