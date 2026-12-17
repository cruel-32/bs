shader_type canvas_item;
uniform float height;
uniform bool strong;
uniform vec4 tint : source_color;
varying float progress;

void vertex() {
	progress = clamp((VERTEX.y / height - 0.21) * 1.7, 0.0, 1.0);
}

void fragment() {
	vec3 fill = mix(vec3(1.0, 0.878, 0.278), vec3(0.851, 0.118, 0.165), progress);
	if (strong) {
		vec3 gold = vec3(1.0, 0.902, 0.231);
		fill = mix(mix(vec3(1.0), gold, min(progress * 2.0, 1.0)), vec3(1.0, 0.42, 0.102), max(progress * 2.0 - 1.0, 0.0));
	}
	if (COLOR.r > 0.5) {
		COLOR.rgb *= fill * tint.rgb;
	}
}
