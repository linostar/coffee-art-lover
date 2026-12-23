shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The calm place between two stations: the same room and table as every station, with nothing on it.
// The transition, the milk choice and the settings lie over it.
// BAKE wall -160 -120 1600 960 scale=1

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);
	// A folded cloth at the left, some beans at the right.
	float cloth = box(turn(p, vec2(60.0, 668.0), -0.07), vec2(-150.0, -20.0), vec2(74.0, 20.0), 8.0);
	cast(col, box(turn(p, vec2(68.0, 678.0), -0.07), vec2(-150.0, -20.0), vec2(80.0, 20.0), 8.0), 14.0, 0.8);
	vec2 k = turn(p, vec2(60.0, 668.0), -0.07);
	vec3 linen = mix(vec3(0.965, 0.905, 0.800), TEAL, 0.80 * smoothstep(0.16, 0.10, abs(fract(k.x / 46.0) - 0.5)));
	put(col, lit(linen, 0.62 - k.x / 420.0 - k.y / 70.0), cloth);
	put(col, linen * vec3(0.62, 0.50, 0.50), max(abs(k.y - 4.0 - 1.5 * sin(k.x * 0.05)) - 1.4, cloth + 2.0));
	bean(col, p, vec2(1190.0, 676.0), 13.0, 0.5, vec3(0.42, 0.22, 0.12));
	bean(col, p, vec2(1222.0, 694.0), 12.0, 2.2, vec3(0.38, 0.19, 0.11));
	bean(col, p, vec2(1152.0, 698.0), 12.0, 1.3, vec3(0.45, 0.24, 0.13));
	jar(col, p, vec2(-88.0, 624.0), vec2(40.0, 56.0), vec3(0.36, 0.19, 0.11), vec3(0.50, 0.29, 0.17), 0.72);
	potted_plant(col, p, vec2(1412.0, 640.0));
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
