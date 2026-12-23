shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `distribute` station, seen from above. The notches, the beads (the stroke that is left), the
// trails, the clumps, the needles, the paper tags and all words are live.
// `part` 0 is the table. 1 is the basket in its portafilter around the centre of the basket: the rim goes from
// 235 (BED_RADIUS) to 263, and the beads lie on 249. 2 is the handle of the needle tool,
// from the needles (0, 0). 3 is one bead, with a radius of 9.
uniform int part = 0;
// BAKE distribute -160 -120 1600 960
// BAKE distribute_basket -290 -290 640 780 part=1 fine=0.7
// BAKE distribute_tool -110 10 120 112 part=2 fine=0.5
// BAKE distribute_bead -12 -12 24 24 part=3 fine=0.3 scale=3

const vec3 WALNUT = vec3(0.50, 0.245, 0.140);

void table(inout vec3 col, vec2 s, vec2 p) {
	vec3 wall = room(p);
	col = oak(p, 58.0) * mix(1.14, 0.84, smoothstep(0.0, 1400.0, p.x));
	sunlit(col, 0.42 * panes(p, vec2(330.0, 120.0), vec2(330.0, 260.0), 0.55, 24.0));
	cast(col, p.y - 96.0, 46.0, 0.55);
	float edge = p.y - 90.0;
	put(col, wall, edge);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), abs(p.y - 93.0) - 3.5);
	// Beans that nobody swept away.
	bean(col, p, vec2(232.0, 470.0), 12.5, 0.6, vec3(0.42, 0.22, 0.13));
	bean(col, p, vec2(204.0, 440.0), 12.0, 2.2, vec3(0.47, 0.25, 0.14));
	bean(col, p, vec2(1172.0, 520.0), 12.5, 1.2, vec3(0.42, 0.22, 0.13));
	// A linen cloth at the left edge.
	vec2 k = turn(p, vec2(0.0, 520.0), -0.16);
	float cloth = box(k, vec2(-260.0, -130.0), vec2(148.0, 112.0), 10.0) + 2.5 * sin(k.x * 0.05) ;
	cast(col, box(k, vec2(-260.0, -118.0), vec2(160.0, 128.0), 14.0), 20.0, 0.75);
	vec3 linen = vec3(0.930, 0.860, 0.740) * (0.93 + 0.12 * fbm(k * vec2(0.012, 0.05)));
	float stripe = min(abs(k.x - 96.0) - 11.0, min(abs(k.x - 70.0) - 3.5, abs(k.x - 122.0) - 3.5));
	linen = mix(linen, TEAL, 0.80 * cov(stripe));
	shade(linen, 0.45 * smoothstep(12.0, 0.0, abs(k.y + 10.0 + 6.0 * sin(k.x * 0.02))) + 0.25 * smoothstep(-30.0, 0.0, cloth));
	put(col, linen, cloth);
	// Outside the 16:9 stage: a cup from above, and leaves.
	vec2 c = vec2(1398.0, 250.0);
	cast(col, disk(p, c + vec2(16.0, 24.0), 92.0), 26.0, 0.8);
	put(col, lit(TERRA_LIGHT, form(disk(p, c, 92.0), 26.0)), disk(p, c, 92.0));
	cast(col, disk(p, c + vec2(9.0, 12.0), 58.0), 12.0, 0.7);
	put(col, lit(PAPER * 0.96, form(disk(p, c, 60.0), 12.0)), disk(p, c, 60.0));
	put(col, OAK_DARK, disk(p, c, 51.0));
	put(col, mix(vec3(0.80, 0.47, 0.20), vec3(0.45, 0.20, 0.10), smoothstep(0.35, 0.65, fbm(p * 0.05))), disk(p, c + vec2(2.0, 3.0), 48.0));
	for (int i = 0; i < 9; i++) {
		float a = 2.45 + float(i) * 0.17; float l = 170.0 + 80.0 * hash(vec2(float(i), 2.0));
		vec2 root = vec2(1455.0, 660.0 + float(i) * 9.0);
		vec2 tip = root + vec2(cos(a), -sin(a) * 0.9 + 0.35) * l;
		cast(col, seg(p, root + vec2(16.0, 24.0), tip + vec2(16.0, 24.0), 12.0), 16.0, 0.5);
		leaf(col, p, root, tip, 22.0, mix(LEAF_DARK, LEAF, hash(vec2(float(i), 7.0))));
	}
	evening_side(col, s);
}

vec4 basket(vec2 s, vec2 p) {
	// Its shadow on the table.
	float under = min(disk(s, vec2(20.0, 28.0), 263.0), limb(s, vec2(22.0, 300.0), vec2(22.0, 428.0), 27.0, 34.0));
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.68 * smoothstep(24.0, -16.0, under));
	// The portafilter: neck, brass ring, walnut handle.
	float grip = limb(p, vec2(0.0, 336.0), vec2(0.0, 414.0), 28.0, 34.0);
	float neck = box(p, vec2(-23.0, 240.0), vec2(23.0, 310.0), 6.0);
	lay(c, steel(0.5 + p.x / 50.0), neck);
	lay(c, ramp(WALNUT * 0.42, WALNUT * 0.95, vec3(0.80, 0.48, 0.28), clamp(tube(p.x / 33.0) + 0.35 * (fbm(vec2(p.x * 0.30, p.y * 0.02)) - 0.5), 0.0, 1.0)), grip);
	lay(c, ramp(OAK_DARK, HONEY * 0.78, HONEY, tube(p.x / 30.0)), box(p, vec2(-29.0, 300.0), vec2(29.0, 316.0), 4.0));
	// The rim: a flat ring between two rounded edges. It stays pale, so that the beads are clear.
	float r = length(s); vec2 n = s / max(r, 1.0);
	float sun = dot(n, normalize(vec2(-0.66, -0.52)));
	float ang = atan(n.y, n.x);
	float shine = 0.5 + 0.5 * cos(2.0 * (ang + 2.47));
	vec3 flat_ring = mix(STEEL * 0.98, STEEL_LIGHT, clamp(0.18 + 0.62 * shine * shine + 0.20 * (noise(vec2(r * 0.9, ang * 3.0)) - 0.5), 0.0, 1.0));
	lay(c, STEEL_DARK * 0.9, r - 263.0);
	lay(c, ramp(STEEL_DARK, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.5 + 0.5 * sun, 0.0, 1.0)), r - 261.5);
	lay(c, flat_ring, r - 257.5);
	lay(c, ramp(STEEL_DARK * 0.9, STEEL, vec3(1.0, 0.98, 0.92), clamp(0.5 - 0.5 * sun, 0.0, 1.0)), r - 241.0);
	lay(c, STEEL_DARK * 0.55, r - 235.5);
	// The bed: loose grounds with soft hills, and the shadow of the wall on it.
	float hill = fbm(s * 0.022) - fbm(s * 0.022 + vec2(0.20, 0.16));
	float grain = noise(s * 0.33) - noise(s * 0.33 - vec2(0.45, 0.40));
	float tone = 0.46 + 1.5 * hill + 0.55 * grain + 0.25 * (noise(s * 0.11) - 0.5);
	vec3 bed = ramp(vec3(0.130, 0.062, 0.042), vec3(0.285, 0.160, 0.098), vec3(0.470, 0.290, 0.180), clamp(tone, 0.0, 1.0));
	bed = mix(bed, bed * 1.18, smoothstep(60.0, 230.0, dot(s, vec2(0.78, 0.62))));
	shade(bed, 0.85 * smoothstep(-26.0, 10.0, length(s - vec2(9.0, 13.0)) - 226.0));
	lay(c, bed, r - 232.0);
	return c;
}

vec4 tool(vec2 p) {
	vec4 c = vec4(WALNUT * 0.5, 0.0);
	vec2 way = normalize(vec2(-70.0, 88.0));
	vec2 end = vec2(-70.0, 88.0);
	float grip = smin(limb(p, way * 46.0, end - way * 16.0, 12.5, 14.0), disk(p, end, 21.0), 12.0);
	vec2 q = p - way * dot(p, way);
	float across = dot(p, vec2(-way.y, way.x));
	float grain = fbm(vec2(across * 0.35, dot(p, way) * 0.03));
	vec3 wood = mix(vec3(0.60, 0.315, 0.175), vec3(0.45, 0.215, 0.125), smoothstep(0.40, 0.62, grain));
	solid(c, wood, grip, 17.0);
	lay(c, vec3(1.0, 0.88, 0.68), oval(turn(p, end + vec2(-7.0, -8.0), -0.6), vec2(0.0), vec2(6.5, 3.6)));
	float ring = max(grip - 1.5, abs(dot(p, way) - 47.0) - 5.0);
	solid(c, vec3(0.86, 0.66, 0.36), ring, 7.0);
	float head = max(limb(p, way * 29.0, way * 44.0, 14.0, 14.0), dot(p, way) - 43.0);
	solid(c, STEEL, head, 12.0);
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	if (part == 0) {
		vec3 col = vec3(0.0);
		table(col, s, wob(s, 2.2));
		COLOR = vec4(col, 1.0);
	} else {
		vec4 a = basket(s, wob(s, 1.6));
		vec4 b = tool(wob(s, 0.8));
		vec4 d = vec4(TERRA, 0.0);
		float bead = disk(s, vec2(0.0), 9.0);
		solid(d, TERRA * 1.08, bead, 8.0);
		lay(d, vec3(1.0, 0.86, 0.70), disk(s, vec2(-3.0, -3.4), 1.9));
		COLOR = part == 1 ? a : part == 2 ? b : d;
	}
}
