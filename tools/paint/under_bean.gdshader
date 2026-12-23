shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `bean` station: the counter of the shop from the side of the barista. The customer stands behind
// it, and the bean cards lie on it. The customer, the cards, the heaps and all text are live. The back
// edge of the counter is at y = 256, where the Order row of bean.tscn ends.
// BAKE bean -160 -120 1600 960

void sack(inout vec3 col, vec2 p, vec2 at, float r, vec3 tone) {
	vec2 k = (p - at) / r;
	cast(col, oval(p, at + vec2(26.0, 52.0) * r, vec2(124.0, 24.0) * r), 26.0, 0.9);
	float d = smin(oval(k, vec2(0.0, 12.0), vec2(84.0, 52.0)), box(k, vec2(-60.0, -52.0), vec2(60.0, 30.0), 20.0), 18.0);
	put(col, ramp(vec3(0.45, 0.30, 0.20), vec3(0.76, 0.58, 0.39), vec3(0.96, 0.83, 0.62), clamp(0.62 - k.x / 150.0 - k.y / 220.0 + 0.30 * (fbm(k * vec2(0.05, 0.02)) - 0.5), 0.0, 1.0)), d * r);
	put(col, vec3(0.84, 0.67, 0.47), oval(k, vec2(0.0, -48.0), vec2(68.0, 21.0)) * r);
	put(col, vec3(0.15, 0.075, 0.05), oval(k, vec2(1.0, -46.0), vec2(56.0, 15.0)) * r);
	for (int i = 0; i < 22; i++) {
		float a = float(i) * 2.4; float far = sqrt(float(i) / 22.0);
		bean(col, p, at + (vec2(0.0, -50.0) + vec2(cos(a) * 48.0, sin(a) * 11.0) * far) * r, 10.5 * r, a * 1.7, tone);
	}
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);
	// The counter fills the picture from its back edge down to its front edge, below the 16:9 stage.
	vec3 wood = oak(p, 58.0);
	wood *= mix(1.12, 0.82, smoothstep(0.0, 1400.0, p.x));
	sunlit(wood, 0.40 * panes(p, vec2(330.0, 230.0), vec2(330.0, 210.0), 0.9, 18.0));
	cast(wood, p.y - 262.0, 34.0, 0.38);
	cast(col, 256.0 - p.y, 34.0, 0.45);
	put(col, wood, 256.0 - p.y);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), max(256.0 - p.y, p.y - 263.0));
	// The front edge and the teal boards, for tablets.
	vec3 board = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.46 - 0.2 * p.x / 1400.0 + 0.2 * (fbm(p * vec2(0.05, 0.01)) - 0.5), 0.0, 1.0));
	board *= mix(0.62, 1.0, smoothstep(0.0, 4.0, abs(fract(p.x / 98.0) - 0.5) * 98.0));
	cast(board, p.y - 800.0, 30.0, 0.8);
	put(col, board, 796.0 - p.y);
	put(col, OAK * 0.92, max(774.0 - p.y, p.y - 797.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.35), max(773.0 - p.y, p.y - 778.0));

	// Outside the 16:9 stage: open sacks and a plant.
	sack(col, p, vec2(-96.0, 390.0), 0.86, vec3(0.62, 0.39, 0.21));
	sack(col, p, vec2(-96.0, 590.0), 1.0, vec3(0.33, 0.17, 0.10));
	potted_plant(col, p, vec2(1412.0, 640.0));
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
