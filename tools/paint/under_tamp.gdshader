shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `tamp` station. The bubble level is a round gauge that stands on the counter, beside the basket.
// Live: the bubble, its ring, the coffee, the dense side, the lumps, the steel foot of the tamper, the mark and all words.
// `part` 0 is the room with the gauge around (320, 390): its face has a radius of 190 (LEVEL_RADIUS). The other parts lie around
// tamper_center(): 1 is the inside of the basket and its block, 2 the cut wall in front, 3 the handle of the tamper,
// with (0, 0) in the middle of the upper side of the steel foot.
uniform int part = 0;
// BAKE tamp -160 -120 1600 960
// BAKE tamp_basket -230 -130 500 370 part=1 fine=0.75
// BAKE tamp_wall -170 -100 340 300 part=2 fine=0.6
// BAKE tamp_handle -70 -190 140 150 part=3 fine=0.6

const vec3 WALNUT = vec3(0.50, 0.245, 0.140);
const vec2 GAUGE = vec2(320.0, 390.0);

vec3 walnut(vec2 p, float light) {
	return ramp(WALNUT * 0.42, WALNUT * 0.95, vec3(0.80, 0.48, 0.28), clamp(light + 0.35 * (fbm(vec2(p.x * 0.02, p.y * 0.28)) - 0.5), 0.0, 1.0));
}

void gauge(inout vec3 col, vec2 s, vec2 p) {
	// Shadows on the wall and on the table.
	cast(col, max(disk(p, GAUGE + vec2(26.0, 26.0), 214.0), p.y - 608.0), 34.0, 0.75);
	cast(col, box(p, vec2(212.0, 612.0), vec2(476.0, 662.0), 16.0), 22.0, 0.95);
	// The enamel ring, a steel lip, the face.
	float ring = disk(p, GAUGE, 213.0);
	float r = length(s - GAUGE); vec2 n = (s - GAUGE) / max(r, 1.0);
	float sun = dot(n, normalize(vec2(-0.66, -0.52)));
	float across = (r - 203.0) / 11.0;
	put(col, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.52 + 0.42 * sun * across + 0.16 * (1.0 - across * across), 0.0, 1.0)), ring);
	put(col, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.52 - 0.45 * sun, 0.0, 1.0)), r - 197.0);
	put(col, STEEL_DARK * 0.8, r - 191.0);
	// The liquid: deep at the upper left, bright where the light collects at the lower right.
	vec2 q = (s - GAUGE) / 190.0;
	vec3 liquid = mix(vec3(0.690, 0.725, 0.500), vec3(0.900, 0.865, 0.620), smoothstep(-0.9, 0.9, dot(q, vec2(0.66, 0.60)) + 0.25 * (fbm(s * 0.010) - 0.5)));
	liquid = mix(liquid, vec3(0.990, 0.945, 0.750), 0.75 * smoothstep(0.50, 0.0, length(q - vec2(0.50, 0.52))));
	shade(liquid, 0.55 * smoothstep(-24.0, 4.0, length(s - GAUGE - vec2(8.0, 11.0)) - 186.0));
	put(col, liquid, r - 189.5);
	// The walnut foot holds the ring from the front.
	float foot = max(taper(p, vec2(320.0, 578.0), 76.0, 104.0, 118.0, 12.0), -disk(p, GAUGE, 201.0));
	cast(col, max(foot - 5.0, 0.0), 9.0, 0.5);
	put(col, walnut(p, 0.92 - 0.55 * (p.x - 200.0) / 240.0 - 0.30 * (p.y - 590.0) / 60.0), foot);
	put(col, mix(WALNUT, HONEY, 0.62), max(foot + 1.0, abs(disk(p, GAUGE, 203.0)) - 2.0));
	put(col, WALNUT * 0.45, max(foot + 3.0, abs(p.y - 636.0) - 1.4));
	// Four fine lines that point to the middle. The ring in the middle is live.
	float cross_lines = min(max(abs(s.x - 320.0) - 1.6, abs(abs(s.y - 390.0) - 124.0) - 46.0), max(abs(s.y - 390.0) - 1.6, abs(abs(s.x - 320.0) - 124.0) - 46.0));
	col = mix(col, TEAL_DARK, 0.42 * cov(cross_lines));
	// The shine of the glass.
	float a = atan(n.y, n.x);
	col = mix(col, vec3(1.0, 0.99, 0.93), 0.55 * cov(abs(r - 172.0) - 5.5 * smoothstep(0.62, 0.0, abs(a + 2.45))) * step(abs(a + 2.45), 0.60));
	col = mix(col, vec3(1.0, 0.99, 0.93), 0.45 * cov(abs(r - 172.0) - 4.0 * smoothstep(0.12, 0.0, abs(a + 1.62))) * step(abs(a + 1.62), 0.12));
}

vec4 basket(vec2 s, vec2 p) {
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.0);
	// The shadow on the table, then the block.
	c.a = 0.78 * smoothstep(20.0, -14.0, box(s, vec2(-186.0, 196.0), vec2(226.0, 232.0), 14.0));
	float block = box(p, vec2(-202.0, 162.0), vec2(202.0, 222.0), 12.0);
	lay(c, walnut(p, 0.80 - 0.45 * (p.x + 202.0) / 404.0 - 0.30 * (p.y - 180.0) / 44.0), block);
	float mat = box(p, vec2(-196.0, 150.0), vec2(196.0, 190.0), 14.0);
	lay(c, ramp(vec3(0.13, 0.08, 0.08), vec3(0.24, 0.17, 0.16), vec3(0.42, 0.33, 0.29), clamp(0.72 - 0.5 * (p.x + 196.0) / 392.0 - 0.3 * (p.y - 160.0) / 30.0, 0.0, 1.0)), mat);
	shade(c.rgb, 0.85 * smoothstep(1.12, 0.86, length((s - vec2(10.0, 156.0)) / vec2(172.0, 32.0))));
	// The back wall from the inside: the light falls on its right side.
	float x = s.x / 150.0;
	float round_edge = sqrt(max(1.0 - x * x, 0.0)) * 26.0;
	float outer = max(max(abs(s.x) - 153.0, -80.0 - 4.5 - round_edge - s.y), s.y - 150.0 - round_edge);
	float inner = max(max(abs(s.x) - 150.0, -80.0 - round_edge - s.y), s.y - 150.0 - round_edge);
	lay(c, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.95 - 0.35 * (x + 1.0) * 0.5, 0.0, 1.0)), outer);
	float light = clamp(0.86 - 0.80 * abs(x - 0.42) + 0.10 * (fbm(vec2(s.x * 0.12, s.y * 0.01)) - 0.5), 0.0, 1.0);
	vec3 wall = ramp(STEEL_DARK * 1.25, STEEL * 0.92, STEEL_LIGHT, light);
	shade(wall, 0.40 * smoothstep(46.0, 0.0, s.y + 80.0 + round_edge));
	lay(c, wall, inner);
	// Fine rings from the lathe.
	c.rgb = mix(c.rgb, c.rgb * 0.88, 0.7 * cov(max(abs(fract((s.y + round_edge) / 34.0) - 0.5) * 34.0 - 1.2, inner + 2.0)));
	return c;
}

vec4 wall(vec2 s) {
	vec4 c = vec4(STEEL_DARK, 0.0);
	float x = clamp(s.x / 150.0, -1.0, 1.0);
	float round_edge = sqrt(max(1.0 - x * x, 0.0)) * 26.0;
	float sides = max(abs(abs(s.x) - 151.0) - 6.5, abs(s.y - 35.0) - 118.0);
	float bottom = max(abs(s.y - 150.0 - round_edge) - 6.5, abs(s.x) - 157.0);
	float d = min(sides, bottom);
	lay(c, STEEL_DARK * 0.85, d);
	lay(c, mix(STEEL_LIGHT, STEEL, smoothstep(-150.0, 170.0, s.x + 0.3 * s.y)), d + 2.2);
	return c;
}

vec4 handle(vec2 p) {
	vec4 c = vec4(WALNUT * 0.5, 0.0);
	float knob = disk(p, vec2(0.0, -128.0), 50.0);
	float grip = smin(knob, taper(p, vec2(0.0, -110.0), 58.0, 25.0, 29.0, 6.0), 16.0);
	float grain = fbm(vec2(p.x * 0.10 + 0.0009 * p.y * p.y, p.y * 0.015));
	vec3 wood = mix(vec3(0.60, 0.315, 0.175), vec3(0.45, 0.215, 0.125), smoothstep(0.40, 0.62, grain));
	// Below the knob the light is that of a cylinder.
	float light = mix(form(knob, 50.0), tube(p.x / 29.0), smoothstep(-112.0, -82.0, p.y));
	lay(c, lit(wood, light), grip);
	lay(c, mix(wood, vec3(1.0, 0.90, 0.72), 0.75), oval(turn(p, vec2(-19.0, -150.0), -0.6), vec2(0.0), vec2(13.0, 7.0)));
	float ring = box(p, vec2(-30.0, -60.0), vec2(30.0, -47.0), 4.0);
	lay(c, ramp(OAK_DARK, HONEY * 0.78, HONEY, tube(p.x / 31.0)), ring);
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	if (part == 0) {
		vec2 p = wob(s, 2.2);
		vec3 col = room(p);
		// A shelf with jars, clear of the button and of the words.
		cast(col, box(p, vec2(1048.0, 330.0), vec2(1700.0, 364.0), 4.0), 24.0, 0.6);
		jar(col, p, vec2(1104.0, 322.0), vec2(36.0, 50.0), vec3(0.30, 0.15, 0.09), OAK, 0.72);
		jar(col, p, vec2(1196.0, 322.0), vec2(38.0, 62.0), vec3(0.42, 0.24, 0.14), OAK, 0.58);
		cup(col, p, vec2(1330.0, 281.0), 38.0, TERRA_LIGHT);
		put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, 0.45 + 0.4 * fbm(p * vec2(0.012, 0.2))), box(p, vec2(1042.0, 322.0), vec2(1700.0, 339.0), 3.0));
		put(col, mix(OAK_LIGHT, HONEY, 0.35), box(p, vec2(1042.0, 322.0), vec2(1700.0, 327.0), 2.0));
		gauge(col, s, p);
		potted_plant(col, p, vec2(1410.0, 640.0));
		bean(col, p, vec2(522.0, 676.0), 12.0, 0.6, vec3(0.42, 0.22, 0.13));
		bean(col, p, vec2(494.0, 694.0), 12.0, 2.2, vec3(0.47, 0.25, 0.14));
		// Outside the 16:9 stage.
		cup(col, p, vec2(-76.0, 596.0), 44.0, TERRA_LIGHT);
		evening_side(col, s);
		COLOR = vec4(col, 1.0);
	} else {
		vec4 a = basket(s, wob(s, 1.6));
		vec4 b = wall(wob(s, 0.8));
		vec4 d = handle(wob(s, 1.0));
		COLOR = part == 1 ? a : part == 2 ? b : d;
	}
}
