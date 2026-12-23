shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The shop: the wall with the window and the shelf, and the counter with the machine. The back
// edge of the counter is a straight line at y = 500, because the picture of a customer ends there.
// The vase stands in front of the customers, so it is a picture of its own.
uniform bool vase = false;
// BAKE shop -160 -120 1600 960
// BAKE shop_vase -10 330 180 250 fine=0.62 vase=true

void lamp(inout vec3 col, vec2 p, vec2 c) {
	put(col, INK, seg(p, vec2(c.x, -160.0), c - vec2(0.0, 30.0), 2.0));
	col += HONEY * 0.13 * smoothstep(210.0, 0.0, length((p - c - vec2(0.0, 46.0)) * vec2(1.0, 0.9)));
	put(col, vec3(1.0, 0.93, 0.70), oval(p, c + vec2(0.0, 24.0), vec2(22.0, 14.0)));
	put(col, ramp(TERRA * 0.55, TERRA, TERRA_LIGHT, tube((p.x - c.x) / 60.0)), taper(p, c - vec2(0.0, 34.0), 58.0, 15.0, 62.0, 8.0));
	put(col, HONEY, max(abs(p.y - c.y - 23.0) - 2.4, abs(p.x - c.x) - 58.0));
}

vec3 house(vec3 sky, vec2 p, vec2 a, vec2 b, float peak, vec3 wall, vec3 roof) {
	float mid = (a.x + b.x) * 0.5;
	put(sky, roof, max(abs(p.x - mid) * (a.y - peak) / ((b.x - a.x) * 0.5 + 9.0) + peak - p.y, p.y - a.y - 3.0));
	put(sky, mix(wall * 1.06, wall * 0.90, (p.x - a.x) / (b.x - a.x)), box(p, a, b, 2.0));
	vec2 w = vec2(mod(p.x - a.x, 36.0), mod(p.y - a.y, 50.0));
	float pane = max(box(w, vec2(11.0, 14.0), vec2(26.0, 37.0), 2.0), box(p, a + 4.0, b - 4.0, 1.0));
	vec2 n = floor((p - a) / vec2(36.0, 50.0));
	put(sky, vec3(0.99, 0.95, 0.85), pane - 2.0);
	put(sky, hash(n + a) > 0.6 ? vec3(1.0, 0.83, 0.52) : vec3(0.50, 0.54, 0.51), pane);
	return sky;
}

vec3 window(vec3 col, vec2 p) {
	vec2 wa = vec2(-118.0, -64.0); vec2 wb = vec2(252.0, 404.0);
	cast(col, box(p, wa, wb + vec2(24.0, 26.0), 10.0), 26.0, 0.5);
	put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, 0.75 - 0.35 * fbm(p * vec2(0.02, 0.1))), box(p, wa - 18.0, wb + 18.0, 8.0));
	vec3 sky = mix(vec3(0.70, 0.84, 0.81), vec3(1.0, 0.92, 0.73), smoothstep(-40.0, 300.0, p.y + 60.0 * (fbm(p * 0.01) - 0.5)));
	sky = mix(sky, vec3(1.0, 0.97, 0.89), 0.8 * smoothstep(0.48, 0.70, fbm(p * vec2(0.008, 0.018) + 3.0)));
	// The street: far roofs, three houses, a tree, a lane in the sun.
	put(sky, vec3(0.86, 0.76, 0.66), 236.0 - 26.0 * abs(fract(p.x / 74.0) - 0.5) - p.y);
	sky = house(sky, p, vec2(-124.0, 214.0), vec2(-10.0, 420.0), 168.0, vec3(0.85, 0.67, 0.53), vec3(0.62, 0.36, 0.29));
	sky = house(sky, p, vec2(2.0, 176.0), vec2(112.0, 420.0), 122.0, vec3(0.93, 0.80, 0.61), vec3(0.72, 0.42, 0.32));
	sky = house(sky, p, vec2(196.0, 206.0), vec2(306.0, 420.0), 156.0, vec3(0.79, 0.72, 0.62), vec3(0.45, 0.42, 0.38));
	put(sky, vec3(0.93, 0.84, 0.68), 372.0 - p.y);
	put(sky, vec3(0.43, 0.29, 0.21), limb(p, vec2(166.0, 250.0), vec2(170.0, 400.0), 5.0, 9.0));
	float crown = min(disk(p, vec2(160.0, 214.0), 54.0), min(disk(p, vec2(206.0, 244.0), 42.0), disk(p, vec2(124.0, 250.0), 38.0))) + 24.0 * (fbm(p * 0.035) - 0.5);
	put(sky, ramp(LEAF_DARK * 1.35, LEAF * 1.18, vec3(0.84, 0.82, 0.46), clamp(0.60 - (p.x - 160.0) / 150.0 - (p.y - 230.0) / 140.0 + 0.6 * (fbm(p * 0.05) - 0.5), 0.0, 1.0)), crown);
	// The awning of the shop, over the window.
	float edge = -2.0 + 13.0 * abs(sin((p.x + 118.0) / 37.0 * 3.1416));
	float cloth = p.y - edge;
	cast(sky, cloth - 6.0, 16.0, 0.4);
	put(sky, mix(vec3(0.97, 0.90, 0.76), TERRA_LIGHT, step(0.5, fract((p.x + 118.0) / 74.0))) * mix(0.90, 1.05, smoothstep(-64.0, 10.0, p.y)), cloth);
	sky = mix(sky, HONEY, 0.26 * smoothstep(420.0, 0.0, length(p - vec2(-40.0, 40.0))) + 0.08);
	put(col, sky, box(p, wa, wb, 4.0));
	// Light on the glass.
	sunlit(col, 0.20 * cov(box(p, wa, wb, 4.0)) * step(0.72, fract((p.x + p.y * 0.62) / 330.0)) * step(p.y, 200.0));
	vec3 bar = ramp(OAK_DARK, OAK, OAK_LIGHT, 0.55);
	put(col, bar, max(abs(p.x - 67.0) - 6.0, box(p, wa, wb, 4.0)));
	put(col, bar, max(abs(p.y - 148.0) - 6.0, box(p, wa, wb, 4.0)));
	cast(col, box(p, vec2(-140.0, 418.0), vec2(286.0, 444.0), 5.0), 16.0, 0.5);
	put(col, mix(OAK, OAK_DARK, 0.3), box(p, vec2(-150.0, 410.0), vec2(282.0, 430.0), 5.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.4), box(p, vec2(-150.0, 408.0), vec2(282.0, 420.0), 5.0));
	// Herbs on the sill.
	for (int k = 0; k < 2; k++) {
		vec2 f = vec2(-54.0 + float(k) * 246.0, 412.0);
		for (int i = 0; i < 11; i++) {
			float a = -2.7 + float(i) * 0.215; float l = 58.0 + 34.0 * hash(vec2(float(i), float(k) + 4.0));
			vec2 root = f + vec2((float(i) - 5.0) * 3.4, -44.0);
			leaf(col, p, root, root + vec2(cos(a), sin(a)) * l, 9.0, mix(LEAF_DARK * 1.2, LEAF * 1.1, hash(vec2(float(i), 3.0 + float(k)))));
		}
		vec3 pot = k == 0 ? TERRA_LIGHT * 0.9 : TEAL_LIGHT * 0.9;
		put(col, ramp(pot * 0.5, pot * 0.9, mix(pot, HONEY, 0.4), tube((p.x - f.x) / 36.0)), taper(p, f - vec2(0.0, 50.0), 50.0, 34.0, 25.0, 5.0));
	}
	return col;
}

vec3 shelf(vec3 col, vec2 p) {
	float y = 178.0;
	cast(col, box(p, vec2(1048.0, y + 8.0), vec2(1700.0, y + 44.0), 4.0), 24.0, 0.6);
	jar(col, p, vec2(1092.0, y), vec2(31.0, 40.0), vec3(0.36, 0.19, 0.11), OAK, 0.72);
	jar(col, p, vec2(1168.0, y), vec2(31.0, 34.0), vec3(0.55, 0.33, 0.19), OAK, 0.80);
	jar(col, p, vec2(1244.0, y), vec2(31.0, 37.0), vec3(0.24, 0.12, 0.08), OAK, 0.62);
	cup(col, p, vec2(1330.0, y - 41.0), 38.0, TERRA_LIGHT);
	cup(col, p, vec2(1424.0, y - 41.0), 38.0, vec3(0.93, 0.87, 0.76));
	put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, 0.45 + 0.4 * fbm(p * vec2(0.012, 0.2))), box(p, vec2(1042.0, y), vec2(1700.0, y + 17.0), 3.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.35), box(p, vec2(1042.0, y), vec2(1700.0, y + 4.0), 2.0));
	for (int i = 0; i < 8; i++) {
		float k = float(i); vec2 a = vec2(1068.0 + 6.0 * sin(k * 1.3), y + 16.0 + k * 11.0);
		leaf(col, p, a, a + vec2((mod(k, 2.0) < 0.5 ? -1.0 : 1.0) * 25.0, 14.0), 7.5, mix(LEAF_DARK * 1.3, LEAF * 1.1, hash(vec2(k, 1.0))));
	}
	return col;
}

vec3 wall(vec2 p) {
	vec3 col = mix(WALL, WALL_SHADE, smoothstep(300.0, 1500.0, p.x + 0.35 * p.y + 200.0 * (fbm(p * 0.004) - 0.5)));
	col *= 0.95 + 0.10 * fbm(p * 0.011);
	sunlit(col, 0.42 * panes(p, vec2(560.0, 70.0), vec2(150.0, 150.0), 0.42, 22.0));
	col = mix(col, tiles(p - vec2(0.0, 20.0)) * 1.02, step(424.0, p.y));
	cast(col, max(424.0 - p.y, 0.0), 16.0, 0.35 * step(424.0, p.y));
	put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, 0.55 - 0.2 * smoothstep(0.0, 1300.0, p.x)), abs(p.y - 418.0) - 7.0);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), abs(p.y - 412.5) - 1.8);
	cast(col, 500.0 - p.y, 26.0, 0.45);
	return col;
}

vec3 counter(vec2 s, vec2 p) {
	vec3 front = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, 0.52 - 0.35 * smoothstep(0.0, 1400.0, p.x) + 0.35 * (fbm(p * vec2(0.05, 0.008)) - 0.5));
	float board = abs(fract(p.x / 96.0) - 0.5) * 96.0;
	front = mix(TEAL_DARK * 0.7, front, 0.3 + 0.7 * smoothstep(0.5, 3.5, 48.0 - board));
	cast(front, p.y - 600.0, 60.0, 0.85);
	vec3 wood = oak(p, 40.0) * mix(1.12, 0.86, smoothstep(0.0, 1400.0, p.x));
	sunlit(wood, 0.45 * panes(p, vec2(300.0, 500.0), vec2(210.0, 55.0), 1.6, 12.0));
	vec3 col = mix(front, wood, cov(p.y - 584.0));
	put(col, OAK_DARK * 0.9, abs(p.y - 592.0) - 8.0);
	put(col, mix(OAK_LIGHT, HONEY, 0.45), abs(p.y - 586.0) - 3.0);
	put(col, mix(OAK_LIGHT, HONEY, 0.30), abs(s.y - 502.5) - 2.5);
	return col;
}

// The espresso machine, the same one as in `extract`.
void machine(inout vec3 col, vec2 p) {
	float shape = min(box(p, vec2(862.0, 286.0), vec2(1262.0, 556.0), 26.0), box(p, vec2(850.0, 284.0), vec2(1274.0, 370.0), 24.0));
	cast(col, shape - 6.0, 30.0, 0.40);
	cast(col, oval(p, vec2(1090.0, 556.0), vec2(250.0, 24.0)), 26.0, 0.9);
	float mx = (p.x - 862.0) / 400.0;
	vec3 m = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, 0.80 - 0.62 * mx + 0.22 * (fbm(p * 0.012) - 0.5));
	float niche = box(p, vec2(896.0, 372.0), vec2(1228.0, 530.0), 12.0);
	vec3 deep = mix(vec3(0.80, 0.68, 0.54), vec3(0.58, 0.44, 0.36), mx);
	cast(deep, p.y - 372.0, 70.0, 0.85);
	put(m, TEAL_DARK, niche - 4.0); put(m, deep, niche);
	put(m, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(1.0 - (p.y - 286.0) / 95.0 + 0.2 * (0.5 - mx), 0.0, 1.0)), box(p, vec2(850.0, 284.0), vec2(1274.0, 368.0), 24.0));
	put(m, mix(TEAL_LIGHT, vec3(1.0, 0.97, 0.88), 0.6), max(abs(p.y - 294.0) - 2.6, abs(p.x - 1010.0) - 130.0));
	put(m, steel(0.2 + 0.4 * mx), box(p, vec2(850.0, 358.0), vec2(1274.0, 370.0), 5.0));
	put(m, HONEY * 0.85, disk(p, vec2(1062.0, 326.0), 25.0)); put(m, PAPER, disk(p, vec2(1062.0, 326.0), 19.0));
	put(m, TERRA, seg(p, vec2(1062.0, 326.0), vec2(1071.0, 315.0), 1.7));
	for (int i = 0; i < 2; i++) {
		float x = 978.0 + float(i) * 168.0;
		put(m, steel(0.5 + (p.x - x) / 80.0), taper(p, vec2(x, 370.0), 34.0, 42.0, 33.0, 5.0));
		put(m, steel(0.5 + (p.x - x) / 30.0) * 0.85, taper(p, vec2(x, 402.0), 14.0, 11.0, 7.0, 2.0));
		cast(m, limb(p, vec2(x + 32.0, 396.0), vec2(x + 84.0, 404.0), 6.0, 9.0), 9.0, 0.5);
		put(m, ramp(vec3(0.20, 0.09, 0.07), vec3(0.44, 0.21, 0.12), vec3(0.80, 0.48, 0.28), 0.8 - (p.y - 378.0) / 26.0), limb(p, vec2(x + 32.0, 388.0), vec2(x + 84.0, 395.0), 6.0, 9.5));
	}
	put(m, steel(mx), box(p, vec2(886.0, 520.0), vec2(1238.0, 536.0), 5.0));
	put(col, m, shape);
	cup(col, p, vec2(978.0, 490.0), 28.0, PAPER * 0.95);
	for (int i = 0; i < 4; i++) { cup(col, p, vec2(912.0 + float(i) * 90.0, 247.0 + 2.0 * sin(float(i) * 2.0)), 33.0, i == 1 ? TERRA_LIGHT : (i == 3 ? TEAL_LIGHT : vec3(0.93, 0.86, 0.74))); }
}

// Biscuits on a plate, for the wait.
void biscuits(inout vec3 col, vec2 p, vec2 at) {
	cast(col, oval(p, at + vec2(12.0, 9.0), vec2(74.0, 11.0)), 12.0, 0.8);
	put(col, ramp(vec3(0.62, 0.48, 0.38), vec3(0.90, 0.81, 0.68), vec3(1.0, 0.97, 0.90), tube((p.x - at.x) / 66.0)), oval(p, at, vec2(66.0, 13.0)));
	put(col, vec3(0.78, 0.66, 0.53), oval(p, at - vec2(0.0, 1.0), vec2(48.0, 7.0)));
	for (int i = 0; i < 5; i++) {
		vec2 c = at + vec2((float(i % 3) - 1.0) * 30.0 + (i > 2 ? 15.0 : 0.0), i > 2 ? -20.0 : -7.0);
		float d = oval(p, c, vec2(21.0, 9.5));
		cast(col, d - 2.0, 5.0, 0.5);
		put(col, vec3(0.62, 0.36, 0.17), oval(p, c + vec2(0.0, 3.0), vec2(21.0, 9.5)));
		put(col, ramp(vec3(0.62, 0.36, 0.17), vec3(0.84, 0.58, 0.31), vec3(0.98, 0.79, 0.50), clamp(0.72 - (p.x - c.x) / 60.0 + 0.5 * (noise(p * 0.2) - 0.5), 0.0, 1.0)), d);
		for (int k = 0; k < 4; k++) { put(col, vec3(0.30, 0.14, 0.09), oval(p, c + vec2(float(k) * 8.0 - 12.0, 3.0 * sin(float(k * 5 + i))), vec2(2.6, 1.9))); }
	}
}

vec4 flowers(vec2 p) {
	vec4 c = vec4(0.0);
	vec2 v = vec2(76.0, 556.0);
	for (int i = 0; i < 9; i++) {
		float k = float(i); float an = -2.35 + k * 0.196;
		vec2 b = v + vec2(0.0, -92.0); vec2 e = b + vec2(cos(an) * 70.0, sin(an) * (78.0 + 34.0 * hash(vec2(k, 8.0))));
		lay(c, LEAF_DARK * 1.4, seg(p, b, e, 1.7));
		vec3 tone = mix(vec3(0.90, 0.52, 0.36), vec3(0.98, 0.82, 0.52), hash(vec2(k, 5.0)));
		lay(c, ramp(tone * 0.6, tone, mix(tone, PAPER, 0.5), clamp(0.6 - (p.x - e.x + p.y - e.y) / 34.0, 0.0, 1.0)), disk(p, e, 13.0 + 4.0 * sin(atan(p.y - e.y, p.x - e.x) * 5.0 + k)));
		lay(c, TERRA, disk(p, e, 4.0));
	}
	float body = smin(oval(p, v - vec2(0.0, 36.0), vec2(38.0, 37.0)), box(p, v - vec2(15.0, 98.0), v - vec2(-15.0, 40.0), 5.0), 16.0);
	lay(c, ramp(TEAL_DARK * 1.2, TEAL * 1.15, mix(TEAL_LIGHT, PAPER, 0.3), tube((p.x - v.x) / 38.0) * 0.9 + 0.1 * noise(p * 0.1)), body);
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 3.0);
	vec4 c = vec4(0.0);
	if (vase) {
		c = flowers(p);
	} else {
		vec3 col = shelf(window(wall(p), p), p);
		lamp(col, p, vec2(470.0, 40.0)); lamp(col, p, vec2(700.0, 20.0)); lamp(col, p, vec2(930.0, 40.0));
		vec3 top = counter(s, p);
		col = mix(col, top, step(500.0, s.y));
		cast(col, oval(p, vec2(106.0, 556.0), vec2(74.0, 12.0)), 16.0, 0.85 * step(500.0, s.y));
		biscuits(col, p, vec2(224.0, 552.0));
		machine(col, p);
		bean(col, p, vec2(782.0, 556.0), 9.0, 0.5, vec3(0.42, 0.22, 0.13));
		bean(col, p, vec2(808.0, 566.0), 9.0, 2.0, vec3(0.47, 0.25, 0.14));
		potted_plant(col, p, vec2(1372.0, 560.0));
		c = vec4(col, 1.0);
	}
	// The beam of the window.
	float across = s.x * 0.55 - s.y + 40.0;
	c.rgb += vec3(1.0, 0.80, 0.48) * 0.10 * smoothstep(-330.0, -120.0, across) * smoothstep(210.0, 0.0, across) * smoothstep(1050.0, 150.0, s.x);
	c.rgb *= mix(vec3(1.0), vec3(0.72, 0.60, 0.62), 0.45 * smoothstep(620.0, 1250.0, length(s - vec2(560.0, 330.0))));
	COLOR = c;
}
