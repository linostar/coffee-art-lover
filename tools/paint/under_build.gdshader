shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `build` station: the card, the shelf for the jugs with its paper labels, the pale back of the glass.
// The glass with the drink, the marks, the jugs and all words are live.
// BAKE build -160 -120 1600 960

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);

	// The glass stands on the table, on a round cork mat. The wall behind it is calm.
	sunlit(col, 0.45 * smoothstep(330.0, 60.0, length((p - vec2(330.0, 420.0)) * vec2(1.0, 0.75))));
	cast(col, box(p, vec2(262.0, 290.0), vec2(500.0, 610.0), 30.0), 36.0, 0.42);
	cast(col, oval(p, vec2(376.0, 668.0), vec2(182.0, 23.0)), 20.0, 1.0);
	float mat = oval(p, vec2(345.0, 660.0), vec2(166.0, 21.0));
	put(col, vec3(0.44, 0.25, 0.15), oval(p, vec2(345.0, 665.0), vec2(166.0, 21.0)));
	put(col, ramp(vec3(0.55, 0.34, 0.20), vec3(0.76, 0.54, 0.34), vec3(0.93, 0.76, 0.53), clamp(0.70 - (p.x - 345.0) / 420.0 + 0.35 * (noise(p * vec2(0.30, 0.55)) - 0.5), 0.0, 1.0)), mat);
	cast(col, oval(p, vec2(358.0, 657.0), vec2(126.0, 12.0)), 12.0, 0.95);
	float inside = box(s, vec2(222.0, 240.0), vec2(468.0, 648.0), 26.0);
	vec3 back = mix(vec3(0.985, 0.945, 0.865), vec3(0.935, 0.925, 0.860), smoothstep(260.0, 620.0, p.y));
	col = mix(col, back * (0.97 + 0.06 * fbm(p * 0.012)), mix(0.80, 0.42, smoothstep(400.0, 500.0, p.y)) * cov(inside));

	// The card with the riddle.
	sheet(col, s, wob(s, 3.4), vec2(612.0, 112.0), vec2(1246.0, 270.0));
	// A clip that holds it.
	put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, clamp(0.75 - (p.y - 104.0) / 34.0, 0.0, 1.0)), box(p, vec2(1112.0, 98.0), vec2(1158.0, 124.0), 5.0));
	put(col, OAK_DARK * 0.8, box(p, vec2(1112.0, 110.0), vec2(1158.0, 113.0), 1.0));

	// The shelf: an oak board on two iron arms. The jugs stand at y = 500.
	cast(col, box(p, vec2(628.0, 512.0), vec2(1272.0, 556.0), 8.0), 30.0, 0.85);
	for (int i = 0; i < 2; i++) {
		float x = i == 0 ? 648.0 : 1218.0;
		put(col, vec3(0.24, 0.17, 0.16), seg(p, vec2(x, 514.0), vec2(x, 572.0), 4.5));
		put(col, vec3(0.50, 0.42, 0.37), seg(p, vec2(x - 2.2, 518.0), vec2(x - 2.2, 570.0), 1.1));
	}
	// Its top, seen a little from above, and its front edge.
	vec3 board = oak(vec2(p.x, p.y * 2.4), 90.0);
	board *= mix(1.22, 0.92, smoothstep(610.0, 1250.0, p.x));
	put(col, board * 1.10, taper(p, vec2(930.0, 486.0), 24.0, 312.0, 322.0, 2.0));
	put(col, oak(p * vec2(1.0, 1.3) + vec2(300.0, 0.0), 80.0) * mix(0.98, 0.72, smoothstep(610.0, 1250.0, p.x)), box(p, vec2(608.0, 507.0), vec2(1252.0, 524.0), 4.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.5), max(abs(p.y - 508.5) - 1.7, abs(p.x - 930.0) - 320.0));
	// Three paper labels on strings, one under each jug.
	for (int i = 0; i < 3; i++) {
		vec2 c = vec2(620.0 + 620.0 / 3.0 * (float(i) + 0.5), 541.0);
		vec2 q = turn(p, c, 0.012 * float(i - 1));
		cast(col, box(q, vec2(-84.0, -14.0), vec2(92.0, 24.0), 5.0), 9.0, 0.65);
		put(col, vec3(0.74, 0.56, 0.41), box(q, vec2(-88.0, -21.0), vec2(89.0, 21.0), 5.0));
		put(col, PAPER * 0.99, box(q, vec2(-88.0, -21.0), vec2(88.0, 19.0), 5.0));
		for (int k = 0; k < 2; k++) {
			float x = k == 0 ? -81.0 : 81.0;
			put(col, OAK_DARK, disk(q, vec2(x, -13.0), 2.6));
			put(col, vec3(0.93, 0.85, 0.70), seg(q, vec2(x, -14.0), vec2(x, -24.0), 1.1));
		}
	}
	// On the table: a folded cloth.
	vec2 k = p - vec2(92.0, 676.0);
	cast(col, box(k, vec2(-108.0, -14.0), vec2(84.0, 32.0), 12.0), 16.0, 0.85);
	for (int i = 0; i < 3; i++) {
		float y = 14.0 - float(i) * 13.0;
		float fold = box(k, vec2(-112.0 + 5.0 * float(i), y - 9.0), vec2(74.0 - 7.0 * float(i), y + 9.0), 8.0);
		vec3 linen = mix(vec3(0.930, 0.845, 0.715), TERRA_LIGHT, step(0.5, fract((k.x + 6.0 * float(i)) / 46.0 + 0.1)) * step(fract((k.x + 6.0 * float(i)) / 46.0 + 0.1), 0.68) * 0.85);
		put(col, ramp(linen * vec3(0.55, 0.42, 0.42), linen * 0.93, mix(linen, vec3(1.0, 0.97, 0.88), 0.5), clamp(0.78 - (k.y - y + 9.0) / 22.0 - k.x / 420.0, 0.0, 1.0)), fold);
	}
	potted_plant(col, p, vec2(1400.0, 640.0));
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
