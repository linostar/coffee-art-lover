shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `steam` station: a cut-away steel jug on the counter, and the espresso machine with its steam pipe
// and a paper card. The milk, the foam, the wand on the pipe, the foam line, the thermometer and all
// words are live. JUG and TUBE have the places of SteamStation.
// BAKE steam -160 -120 1600 960

const vec2 JUG_A = vec2(400.0, 202.0);
const vec2 JUG_B = vec2(780.0, 608.0);
const vec2 TUBE_A = vec2(916.0, 154.0);
const vec2 TUBE_B = vec2(946.0, 530.0);

void machine(inout vec3 col, vec2 s, vec2 p) {
	cast(col, box(p, vec2(842.0, 140.0), vec2(1372.0, 640.0), 40.0), 46.0, 0.85);
	// Feet, body, the housing on top.
	put(col, STEEL_DARK * 0.8, box(p, vec2(890.0, 596.0), vec2(950.0, 622.0), 6.0));
	put(col, STEEL_DARK * 0.8, box(p, vec2(1260.0, 596.0), vec2(1320.0, 622.0), 6.0));
	float body = box(p, vec2(862.0, 118.0), vec2(1352.0, 608.0), 30.0);
	float bx = (p.x - 862.0) / 490.0;
	put(col, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.66 - 0.48 * bx + 0.22 * (fbm(p * 0.01) - 0.5) - 0.16 * smoothstep(420.0, 620.0, p.y), 0.0, 1.0)), body);
	glaze(col, vec3(0.93, 1.0, 0.95), 0.55 * cov(box(p, vec2(869.0, 170.0), vec2(873.0, 540.0), 2.0)) * (0.4 + 0.6 * noise(p * 0.03)));
	float head = box(p, vec2(852.0, 113.0), vec2(1362.0, 170.0), 22.0);
	cast(col, box(p, vec2(856.0, 126.0), vec2(1360.0, 184.0), 22.0), 14.0, 0.6);
	put(col, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(1.0 - 0.95 * (p.y - 113.0) / 57.0 + 0.25 * (0.5 - bx), 0.0, 1.0)), head);
	put(col, mix(TEAL_LIGHT, vec3(1.0, 0.97, 0.88), 0.65), max(abs(p.y - 119.5) - 1.8, abs(p.x - 1020.0) - 130.0 - 20.0 * noise(p * 0.05)));
	put(col, steel(0.2 + 0.4 * bx), box(p, vec2(862.0, 584.0), vec2(1352.0, 600.0), 6.0));
	// The card for the thermometer. The machine goes on behind it.
	sheet(col, s, wob(s, 3.0), vec2(886.0, 132.0), vec2(1254.0, 568.0));
	for (int i = 0; i < 2; i++) {
		vec2 pin = vec2(i == 0 ? 1080.0 : 1236.0, 147.0);
		cast(col, disk(p, pin + vec2(2.0, 3.0), 7.0), 4.0, 0.7);
		put(col, old_brass(clamp(0.6 - dot(p - pin, vec2(0.07, 0.07)), 0.0, 1.0)), disk(p, pin, 6.5));
	}
	// The tube: glass on an oak board, as in `v60`. Its inside is live.
	vec2 a = TUBE_A - vec2(17.0, 15.0); vec2 b = TUBE_B + vec2(17.0, 27.0);
	cast(col, box(p, a + vec2(5.0, 9.0), b + vec2(8.0, 9.0), 16.0), 9.0, 0.45);
	float board = box(p, a, b, 16.0);
	put(col, OAK_DARK, board - 1.2);
	put(col, oak(p.yx + vec2(0.0, 40.0), 900.0) * 1.12, board);
	put(col, mix(OAK_LIGHT, HONEY, 0.45), max(board + 1.0, abs(p.x - a.x - 3.0) - 1.6));
	float bulb = disk(s, vec2(931.0, 532.0), 19.0);
	float hole = min(box(s, TUBE_A - vec2(3.0, 6.0), vec2(TUBE_B.x + 3.0, 534.0), 16.0), bulb);
	put(col, OAK_DARK * 0.9, hole - 3.0);
	put(col, vec3(0.960, 0.930, 0.855), hole);
	// The round valve at the side, outside the card.
	vec2 v = vec2(1304.0, 236.0);
	cast(col, disk(p, v + vec2(9.0, 13.0), 34.0), 14.0, 0.8);
	put(col, old_brass(clamp(0.5 - dot(p - v, vec2(0.012)), 0.0, 1.0)), disk(p, v, 35.0));
	float knob = disk(p, v, 28.0) + 2.0 * cos(atan(p.y - v.y, p.x - v.x) * 8.0);
	put(col, lit(vec3(0.42, 0.20, 0.12), form(knob, 20.0)), knob);
	put(col, PAPER, max(abs(p.x - v.x) - 2.0, abs(p.y - v.y + 11.0) - 8.0));
}

// The steam pipe comes out of the machine. The wand hangs from it (SteamStation.PIPE_Y).
void pipe(inout vec3 col, vec2 p) {
	cast(col, seg(p, vec2(452.0, 164.0), vec2(860.0, 164.0), 12.0), 20.0, 0.42);
	float rod = seg(p, vec2(440.0, 138.0), vec2(870.0, 138.0), 9.0);
	put(col, STEEL_DARK * 0.9, rod - 1.2);
	put(col, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.52 - (p.y - 137.0) / 13.0, 0.0, 1.0)), rod);
	float cap = disk(p, vec2(436.0, 138.0), 14.0);
	put(col, old_brass(form(cap, 13.0)), cap);
	float collar = box(p, vec2(846.0, 119.0), vec2(872.0, 157.0), 6.0);
	put(col, old_brass(clamp(0.95 - (p.y - 119.0) / 38.0, 0.0, 1.0)), collar);
	put(col, vec3(0.42, 0.24, 0.11), max(collar, abs(p.x - 859.0) - 1.2));
}

void bottle(inout vec3 col, vec2 p, vec2 foot) {
	cast(col, oval(p, foot + vec2(26.0, -2.0), vec2(74.0, 13.0)), 18.0, 0.95);
	vec2 q = p - foot;
	float w = mix(17.0, 44.0, smoothstep(-172.0, -116.0, q.y));
	float shape = max(max(abs(q.x) - w, -190.0 - q.y), q.y - 4.0 * sqrt(max(1.0 - q.x * q.x / 1936.0, 0.0)));
	float x = q.x / w;
	put(col, vec3(0.45, 0.54, 0.50), shape - 1.4);
	put(col, mix(vec3(0.84, 0.87, 0.80), vec3(0.62, 0.70, 0.65), smoothstep(0.0, 1.0, abs(x))), shape);
	// The milk stands to the neck.
	float milk = max(shape + 4.5, -148.0 - q.y);
	put(col, ramp(vec3(0.70, 0.56, 0.48), vec3(0.960, 0.905, 0.810), vec3(1.0, 0.985, 0.935), clamp(tube(x) + 0.22, 0.0, 1.0)), milk);
	put(col, vec3(1.0, 0.99, 0.95), limb(p, foot + vec2(-29.0, -104.0), foot + vec2(-31.0, -24.0), 3.0, 4.5));
	put(col, vec3(1.0, 0.99, 0.95), limb(p, foot + vec2(-9.0, -176.0), foot + vec2(-9.0, -160.0), 2.0, 2.4));
	// Cap and label.
	put(col, ramp(TERRA * 0.55, TERRA * 1.1, TERRA_LIGHT, tube(q.x / 23.0)), box(p, foot + vec2(-22.0, -208.0), foot + vec2(22.0, -186.0), 6.0));
	put(col, TERRA * 0.6, max(abs(q.y + 189.0) - 1.2, abs(q.x) - 21.0));
	float label = disk(p, foot + vec2(4.0, -62.0), 27.0);
	put(col, vec3(0.62, 0.47, 0.35), label - 1.6);
	put(col, PAPER, label);
	float drop = smin(disk(p, foot + vec2(4.0, -56.0), 9.5), limb(p, foot + vec2(4.0, -61.0), foot + vec2(4.0, -78.0), 6.0, 0.5), 4.0);
	put(col, TEAL, drop);
}

void folded_cloth(inout vec3 col, vec2 p) {
	cast(col, box(p, vec2(208.0, 646.0), vec2(378.0, 704.0), 14.0), 18.0, 0.9);
	for (int i = 0; i < 3; i++) {
		float y = 684.0 - float(i) * 17.0;
		vec2 a = vec2(200.0 + 5.0 * float(i), y - 10.0); vec2 b = vec2(358.0 - 4.0 * float(i), y + 9.0);
		float d = box(p, a, b, 9.0);
		vec3 linen = vec3(0.945, 0.880, 0.765) * (0.92 + 0.13 * fbm(p * vec2(0.012, 0.07)));
		linen = mix(linen, TEAL * 1.05, 0.82 * cov(min(abs(p.x - 246.0) - 9.0, min(abs(p.x - 228.0) - 2.5, abs(p.x - 264.0) - 2.5))));
		shade(linen, 0.55 * smoothstep(-2.0, 9.0, p.y - y));
		put(col, vec3(0.60, 0.44, 0.34), d - 1.0);
		put(col, linen, d);
	}
}

// The outside of the jug is a little round. The inside is the straight box of the rules, cut open.
void jug(inout vec3 col, vec2 s, vec2 p) {
	cast(col, oval(p, vec2(628.0, 632.0), vec2(246.0, 19.0)), 26.0, 1.0);
	cast(col, box(p, vec2(424.0, 230.0), vec2(826.0, 622.0), 40.0), 40.0, 0.50);
	// The handle, in front of the machine.
	vec2 h = p - vec2(792.0, 376.0);
	float loop_d = max(abs(box(h, vec2(-60.0, -98.0), vec2(66.0, 104.0), 54.0)) - 11.0, 780.0 - p.x);
	cast(col, max(abs(box(h - vec2(10.0, 15.0), vec2(-60.0, -98.0), vec2(66.0, 104.0), 54.0)) - 10.0, 780.0 - p.x), 14.0, 0.75);
	put(col, STEEL_DARK * 0.85, loop_d - 1.4);
	put(col, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), form(loop_d, 11.0)), loop_d);
	float t = clamp((p.y - 180.0) / 446.0, 0.0, 1.0);
	float bulge = 15.0 + 13.0 * smoothstep(0.05, 0.75, t);
	float shell = box(p, vec2(JUG_A.x - bulge, 184.0), vec2(JUG_B.x + bulge, 631.0), 26.0 * smoothstep(400.0, 560.0, p.y) + 2.0);
	float beak = max(max(limb(p, vec2(404.0, 240.0), vec2(352.0, 184.0), 27.0, 5.0), 176.0 - p.y), p.x - 420.0);
	shell = smin(shell, beak, 10.0);
	put(col, STEEL_DARK * 0.80, shell - 1.6);
	// Polished steel: a bright band at the left, the warm counter in it at the right and below.
	float left = (p.x - JUG_A.x + bulge) / (bulge + 2.0);
	float right = (p.x - JUG_B.x) / bulge;
	float light = mix(0.98 - 0.50 * left, 0.20 + 0.42 * smoothstep(0.55, 1.0, right), smoothstep(560.0, 620.0, p.x));
	vec3 metal = ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(light + 0.10 * (noise(p * 0.05) - 0.5), 0.0, 1.0));
	put(col, mix(metal, vec3(0.80, 0.53, 0.34), 0.30 * smoothstep(0.45, 0.95, t)), shell);
	// The floor of the jug.
	float across = clamp((p.x - 372.0) / 436.0, 0.0, 1.0);
	vec3 base = ramp(STEEL_DARK, STEEL, STEEL_LIGHT, clamp(0.92 - 0.60 * across - (p.y - 608.0) / 40.0, 0.0, 1.0));
	put(col, mix(base, vec3(0.80, 0.53, 0.34), 0.25), max(shell, 607.0 - p.y));
	put(col, STEEL_DARK * 0.7, max(shell, 627.0 - p.y));
	// The inside: the round back wall in warm shade.
	float open = max(box(s, vec2(JUG_A.x, 150.0), JUG_B, 24.0), 186.0 - p.y);
	float ix = (s.x - 590.0) / 190.0;
	vec3 deep = ramp(vec3(0.330, 0.250, 0.220), vec3(0.545, 0.455, 0.400), vec3(0.660, 0.570, 0.490), clamp(0.42 + 0.30 * ix + 0.17 * cos(ix * 6.0 + 0.6) * (1.0 - 0.4 * abs(ix)) + 0.10 * (fbm(vec2(p.x * 0.05, p.y * 0.006)) - 0.5), 0.0, 1.0));
	deep *= mix(0.78, 1.04, smoothstep(180.0, 460.0, s.y));
	put(col, deep, open);
	// The cut edge catches the light, so the eye sees that the wall is cut.
	put(col, vec3(1.0, 0.975, 0.905), max(abs(open - 2.6) - 1.7, 190.0 - p.y));
	// The back rim.
	put(col, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.74 - 0.34 * ix, 0.0, 1.0)), box(p, vec2(386.0, 179.0), vec2(794.0, 190.0), 5.0));
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.0);
	vec3 col = room(p);
	sheet(col, s, wob(s, 3.4), vec2(28.0, 126.0), vec2(338.0, 240.0));
	put(col, vec3(0.72, 0.50, 0.32), box(turn(p, vec2(183.0, 124.0), -0.05), vec2(-28.0, -10.0), vec2(28.0, 12.0), 2.0));
	// Outside the 16:9 stage: a plant at the left, cups on the machine side.
	potted_plant(col, p, vec2(-74.0, 668.0));
	cast(col, disk(p, vec2(822.0, 196.0), 20.0), 60.0, 0.40);
	machine(col, s, p);
	pipe(col, p);
	bottle(col, p, vec2(108.0, 664.0));
	folded_cloth(col, p);
	jug(col, s, p);
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
