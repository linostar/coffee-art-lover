shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `latte_art` station, seen from above. The drink, the milk, the guides, the ring for the finger, the
// fill of the bar and all words are live.
// `part` 0 is the counter with the cup: the drink lies inside a radius of LatteArtStation.CUP around CENTRE.
// 1 is the jug around the middle of its body: the spout is 100 units away, opposite to the handle.
// 2 is the pen from its tip (0, 0). 3 is the hand from the tip of its finger (0, 0). 4 is the board of the
// fill bar around its middle: the open part is LatteArtStation.BAR.
// `side` is 1 for a right hand and -1 for a left hand. The light stays at the upper left.
uniform int part = 0;
uniform float side = 1.0;
// BAKE latte_art -160 -120 1600 960
// BAKE latte_art_jug -104 -104 208 208 part=1 fine=0.62
// BAKE latte_art_jug_left -104 -104 208 208 part=1 side=-1.0 fine=0.62
// BAKE latte_art_pen -14 -130 144 144 part=2 fine=0.5
// BAKE latte_art_pen_left -130 -130 144 144 part=2 side=-1.0 fine=0.5
// BAKE latte_art_hand -22 -18 130 160 part=3 fine=0.5
// BAKE latte_art_hand_left -108 -18 130 160 part=3 side=-1.0 fine=0.5
// BAKE latte_art_bar -36 -176 78 358 part=4 fine=0.62

const vec2 CENTRE = vec2(640.0, 392.0);
const float CUP = 240.0;
const float EDGE = 110.0;
const vec3 WALNUT = vec3(0.50, 0.245, 0.140);
const vec3 CLAY = vec3(0.955, 0.895, 0.800);
const vec3 BEAN = vec3(0.42, 0.22, 0.13);
const vec3 SKIN = vec3(0.880, 0.640, 0.480);
const vec2 SUNWARD = vec2(-0.72, -0.69);

// Small brown points in the glaze, as in handmade stoneware.
void speckle(inout vec3 col, vec2 p, float amount) {
	vec2 cell = floor(p / 13.0);
	vec2 at = (cell + 0.2 + 0.6 * vec2(hash(cell + 3.0), hash(cell + 8.0))) * 13.0;
	float r = mix(0.7, 1.9, hash(cell + 21.0)) * step(0.66, hash(cell + 5.0));
	glaze(col, vec3(0.52, 0.33, 0.22), amount * smoothstep(r + 0.7, r - 0.5, length(p - at)));
}

void saucer_and_cup(inout vec3 col, vec2 s) {
	vec2 p = wob(s, 1.6);
	vec2 mid = CENTRE + vec2(4.0, 10.0);
	// Their shadow on the table: a wide soft one, and a dark one where they touch.
	cast(col, disk(p, mid + vec2(34.0, 40.0), 280.0), 58.0, 0.95);
	cast(col, disk(p, mid + vec2(10.0, 13.0), 287.0), 16.0, 0.85);
	// The saucer: a glazed plate with a raised edge and turned rings.
	float r = length(p - mid);
	vec2 way = (p - mid) / max(r, 1.0);
	float sun = dot(way, SUNWARD);
	vec3 plate = vec3(0.800, 0.445, 0.290) * (0.93 + 0.14 * fbm(vec2(r * 0.09, atan(way.y, way.x) * 2.0)));
	put(col, plate * vec3(0.52, 0.40, 0.42), r - 289.0);
	put(col, lit(plate, clamp(0.60 + 0.34 * sun, 0.0, 1.0)), r - 287.5);
	glaze(col, vec3(1.0, 0.86, 0.70), 0.85 * smoothstep(3.2, 0.8, abs(r - 283.0)) * smoothstep(-0.1, 0.9, sun + 0.3 * (noise(p * 0.03) - 0.5)));
	put(col, lit(plate * 0.96, clamp(0.55 - 0.30 * sun, 0.0, 1.0)), r - 278.0);
	glaze(col, plate * vec3(0.55, 0.42, 0.42), 0.55 * smoothstep(1.8, 0.4, abs(r - 270.0 - 0.6 * sin(way.x * 9.0))));
	speckle(col, p, 0.40 * smoothstep(290.0, 286.0, r));
	// The handle points to the player's other hand. From above it is one strap.
	vec2 h = turn(p, CENTRE, 2.50);
	float strap = smin(limb(h, vec2(236.0, 0.0), vec2(326.0, 0.0), 17.0, 13.0), limb(h, vec2(240.0, 0.0), vec2(262.0, 0.0), 30.0, 12.0), 14.0);
	cast(col, limb(turn(p - vec2(15.0, 20.0), CENTRE, 2.50), vec2(236.0, 0.0), vec2(326.0, 0.0), 17.0, 13.0), 16.0, 0.9);
	put(col, lit(CLAY * 0.97, form(strap, 15.0)), strap);
	// The cup: its shadow on the saucer, the edge, and the inner wall that goes down to the drink.
	cast(col, disk(p, CENTRE + vec2(15.0, 20.0), 254.0), 24.0, 1.0);
	r = length(p - CENTRE); way = (p - CENTRE) / max(r, 1.0); sun = dot(way, SUNWARD);
	put(col, CLAY * ramp(vec3(0.62, 0.48, 0.46), vec3(0.86, 0.78, 0.72), vec3(1.0, 0.98, 0.95), clamp(0.50 + 0.55 * sun, 0.0, 1.0)), r - 260.0);
	float lip = clamp((r - 243.0) / 15.0, 0.0, 1.0);
	vec3 edge = mix(vec3(1.0, 0.975, 0.915), CLAY * vec3(0.93, 0.87, 0.82), smoothstep(0.45, 1.0, lip) * smoothstep(0.35, -0.8, sun));
	edge = mix(edge, CLAY * vec3(0.90, 0.83, 0.77), smoothstep(0.35, 0.0, lip) * smoothstep(-0.2, 0.9, sun));
	put(col, edge, r - 257.0);
	// The glaze is thin on the edge, so the clay shows through.
	glaze(col, vec3(0.72, 0.47, 0.32), 0.50 * smoothstep(1.7, 0.5, abs(r - 255.5 - 0.8 * sin(atan(way.y, way.x) * 5.0))) * (0.45 + 0.55 * noise(way * 6.0 + 4.0)));
	speckle(col, p, 0.22 * smoothstep(258.0, 255.0, r));
	float deep = clamp((244.0 - r) / 44.0, 0.0, 1.0);
	vec3 wall = CLAY * ramp(vec3(0.55, 0.42, 0.39), vec3(0.80, 0.69, 0.61), vec3(1.0, 0.97, 0.91), clamp(0.52 - 0.52 * sun, 0.0, 1.0));
	wall = mix(wall, wall * vec3(0.80, 0.64, 0.52), deep * 0.75);
	put(col, wall, r - 244.5);
	glaze(col, CLAY * vec3(0.52, 0.38, 0.34), 0.60 * smoothstep(6.0, 0.0, 244.5 - r) * step(r, 244.5) * smoothstep(-0.4, 0.8, sun));
	// Without the drink: the bottom of the cup.
	put(col, COFFEE * 1.7, r - 200.0);
}

void spoon(inout vec3 col, vec2 p, vec2 head, vec2 end) {
	vec2 way = normalize(end - head);
	float a = atan(way.y, way.x);
	vec2 q = turn(p, head, a);
	float len = length(end - head);
	float stem = limb(q, vec2(24.0, 0.0), vec2(len, 0.0), 3.6, 7.0);
	float bowl = oval(q, vec2(0.0), vec2(34.0, 21.0));
	float d = smin(stem, bowl, 9.0);
	vec2 t = turn(p - vec2(9.0, 13.0), head, a);
	cast(col, smin(limb(t, vec2(24.0, 0.0), vec2(len, 0.0), 4.0, 7.5), oval(t, vec2(0.0), vec2(34.0, 21.0)), 9.0), 11.0, 0.95);
	put(col, ramp(STEEL_DARK, STEEL * 1.05, vec3(1.0, 0.98, 0.92), clamp(form(d, 7.0) + 0.05, 0.0, 1.0)), d);
	// The hollow is dark at the side of the light.
	float hollow = oval(q, vec2(-1.0, 0.0), vec2(28.0, 15.5));
	put(col, ramp(STEEL_DARK * 0.9, STEEL * 0.95, STEEL_LIGHT, clamp(0.55 + 0.5 * dot((p - head) / 26.0, -SUNWARD), 0.0, 1.0)), hollow);
	glaze(col, vec3(1.0, 0.99, 0.94), 0.9 * cov(oval(p, head - SUNWARD * 11.0, vec2(6.0, 4.5))));
	glaze(col, vec3(1.0, 0.98, 0.92), 0.75 * cov(limb(q, vec2(46.0, a > 0.0 ? 1.6 : -1.6), vec2(len - 10.0, a > 0.0 ? 2.8 : -2.8), 0.8, 1.4)));
}

void bean_dish(inout vec3 col, vec2 p, vec2 at) {
	cast(col, disk(p, at + vec2(17.0, 22.0), 72.0), 26.0, 0.95);
	cast(col, disk(p, at + vec2(6.0, 8.0), 74.0), 9.0, 0.7);
	float r = length(p - at); vec2 way = (p - at) / max(r, 1.0); float sun = dot(way, SUNWARD);
	put(col, ramp(TEAL_DARK, TEAL * 1.08, TEAL_LIGHT, clamp(0.52 + 0.45 * sun, 0.0, 1.0)), r - 74.0);
	glaze(col, vec3(0.93, 1.0, 0.95), 0.85 * smoothstep(3.0, 0.8, abs(r - 69.5)) * smoothstep(0.1, 0.9, sun));
	put(col, ramp(TEAL_DARK * 0.8, TEAL * 0.9, TEAL_LIGHT, clamp(0.42 - 0.45 * sun, 0.0, 1.0)), r - 65.0);
	put(col, vec3(0.16, 0.075, 0.05), r - 56.0);
	for (int i = 0; i < 34; i++) {
		float k = float(i); float a = k * 2.39996;
		vec2 c = at + vec2(cos(a), sin(a)) * 8.6 * sqrt(34.0 - k);
		bean(col, p, c, 12.5 + 1.5 * hash(vec2(k, 4.0)), hash(vec2(k, 1.0)) * 6.28, mix(BEAN, vec3(0.50, 0.27, 0.15), hash(vec2(k, 6.0))));
	}
	shade(col, 0.55 * smoothstep(20.0, -8.0, length(p - at - vec2(9.0, 12.0)) * -1.0 + 57.0 + 14.0) * step(r, 65.0) * smoothstep(0.0, 0.7, sun));
}

void cloth(inout vec3 col, vec2 p) {
	vec2 k = turn(p, vec2(1124.0, 330.0), 0.10);
	k += vec2(3.0 * sin(k.y * 0.031 + 1.0), 3.5 * sin(k.x * 0.027));
	float d = box(k, vec2(-122.0, -176.0), vec2(330.0, 178.0), 7.0);
	cast(col, box(k - vec2(6.0, 14.0), vec2(-122.0, -176.0), vec2(330.0, 178.0), 9.0), 20.0, 0.85);
	// The fringe at the left edge.
	float strand = abs(fract(k.y / 9.0) - 0.5) * 9.0 - 2.1;
	float fringe = max(max(strand, -134.0 - k.x + 4.0 * hash(vec2(floor(k.y / 9.0), 2.0))), max(k.x + 118.0, abs(k.y) - 172.0));
	put(col, vec3(0.90, 0.80, 0.65), fringe);
	vec3 linen = vec3(0.945, 0.880, 0.765) * (0.92 + 0.13 * fbm(k * vec2(0.05, 0.012)));
	float stripe = min(abs(k.x + 78.0) - 12.0, min(abs(k.x + 101.0) - 3.0, abs(k.x + 55.0) - 3.0));
	linen = mix(linen, TEAL * 1.05, 0.82 * cov(stripe));
	// Two soft folds, and the wave of the light on them.
	float fold = k.y - 58.0 - 9.0 * sin(k.x * 0.014);
	shade(linen, 0.42 * smoothstep(17.0, 0.0, abs(fold - 7.0)));
	glaze(linen, vec3(1.0, 0.96, 0.86), 0.45 * smoothstep(15.0, 0.0, abs(fold + 9.0)));
	float crease = k.x - 60.0 - 6.0 * sin(k.y * 0.02);
	shade(linen, 0.24 * smoothstep(15.0, 0.0, abs(crease - 6.0)));
	glaze(linen, vec3(1.0, 0.96, 0.86), 0.32 * smoothstep(13.0, 0.0, abs(crease + 8.0)));
	shade(linen, 0.28 * smoothstep(-16.0, 0.0, d) * step(0.0, k.x + k.y));
	put(col, linen, d);
	put(col, vec3(0.80, 0.68, 0.54), max(abs(d + 7.0) - 0.7, abs(fract((k.x + k.y) / 9.0) - 0.5) * 9.0 - 2.6));
}

void cookies(inout vec3 col, vec2 p, vec2 at) {
	cast(col, disk(p, at + vec2(14.0, 19.0), 92.0), 26.0, 0.9);
	put(col, lit(CLAY, form(disk(p, at, 94.0), 20.0)), disk(p, at, 94.0));
	put(col, CLAY * 0.93, disk(p, at, 70.0));
	for (int i = 0; i < 3; i++) {
		vec2 c = at + vec2(-24.0, -20.0) + vec2(float(i == 1) * 44.0, float(i == 2) * 42.0) + vec2(float(i == 2) * 18.0, float(i == 1) * 8.0);
		cast(col, disk(p, c + vec2(6.0, 8.0), 36.0), 9.0, 0.8);
		float d = disk(p, c, 35.0 + 3.0 * noise(p * 0.12));
		put(col, lit(vec3(0.80, 0.54, 0.29), form(d, 16.0)) * (0.92 + 0.16 * noise(p * 0.2)), d);
		for (int j = 0; j < 7; j++) {
			vec2 o = vec2(hash(vec2(float(i), float(j))), hash(vec2(float(j), float(i) + 9.0))) - 0.5;
			put(col, COFFEE * 1.6, disk(p, c + o * 44.0, 4.4));
		}
	}
}

vec3 counter_top(vec2 s) {
	vec2 p = wob(s, 2.2);
	vec3 col = oak(p + vec2(0.0, 6.0), 58.0) * mix(1.16, 0.84, smoothstep(0.0, 1400.0, p.x));
	// The window of the shop, and the shadow of the plant in it.
	float sun = panes(p, vec2(150.0, 90.0), vec2(300.0, 215.0), 0.50, 22.0);
	float leaves = 1.0;
	for (int i = 0; i < 9; i++) {
		float a = -0.35 + float(i) * 0.24;
		vec2 root = vec2(-20.0, 470.0);
		leaves = min(leaves, smoothstep(-4.0, 14.0, limb(p, root + vec2(cos(a), -sin(a)) * 60.0, root + vec2(cos(a), -sin(a)) * (250.0 + 70.0 * hash(vec2(float(i), 3.0))), 15.0, 2.0)));
	}
	sunlit(col, 0.50 * sun * mix(0.35, 1.0, leaves));
	cast(col, p.y - EDGE - 6.0, 40.0, 0.55);
	vec3 plaster = room(p);
	put(col, plaster, p.y - EDGE);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), abs(p.y - EDGE - 3.0) - 3.5);

	cloth(col, p);
	bean_dish(col, p, vec2(118.0, 236.0));
	spoon(col, p, vec2(304.0, 168.0), vec2(216.0, 338.0));
	bean(col, p, vec2(216.0, 214.0), 12.5, 0.6, BEAN);
	bean(col, p, vec2(196.0, 150.0), 12.0, 2.2, vec3(0.47, 0.25, 0.14));
	bean(col, p, vec2(868.0, 664.0), 12.5, 1.2, BEAN);
	bean(col, p, vec2(906.0, 640.0), 12.0, 2.6, vec3(0.47, 0.25, 0.14));
	bean(col, p, vec2(934.0, 676.0), 12.5, 0.3, BEAN);
	bean(col, p, vec2(362.0, 682.0), 12.0, 1.9, BEAN);
	bean(col, p, vec2(964.0, 152.0), 12.0, 0.9, BEAN);

	// Outside the 16:9 stage: cookies at the right, the plant at the left.
	cookies(col, p, vec2(1366.0, 640.0));
	for (int i = 0; i < 9; i++) {
		float a = -0.75 + float(i) * 0.21; float l = 130.0 + 70.0 * hash(vec2(float(i), 2.0));
		vec2 root = vec2(-176.0, 610.0 - float(i) * 9.0);
		vec2 tip = root + vec2(cos(a), -sin(a) * 0.9 + 0.2) * l;
		cast(col, seg(p, root + vec2(16.0, 24.0), tip + vec2(16.0, 24.0), 12.0), 16.0, 0.5);
		leaf(col, p, root, tip, 21.0, mix(LEAF_DARK, LEAF, hash(vec2(float(i), 7.0))));
	}
	saucer_and_cup(col, s);
	evening_side(col, s);
	return col;
}

// Steel from above. The handle points to the upper right for a right hand.
vec4 jug(vec2 s) {
	vec2 p = wob(s, 0.8);
	vec4 c = vec4(STEEL_DARK, 0.0);
	vec2 back = normalize(vec2(side, -1.0)); vec2 q = turn(p, vec2(0.0), atan(back.y, back.x));
	float handle = limb(q, vec2(56.0, 0.0), vec2(108.0, 0.0), 10.0, 12.0);
	lay(c, ramp(STEEL_DARK * 0.9, STEEL, vec3(1.0, 0.98, 0.92), form(handle, 10.0)), handle);
	lay(c, STEEL_DARK * 1.2, limb(q, vec2(70.0, 0.0), vec2(98.0, 0.0), 2.4, 3.6));
	// The belly, the rim with its beak, and the inside.
	float belly = smin(disk(q, vec2(0.0), 69.0), limb(q, vec2(-30.0, 0.0), vec2(-96.0, 0.0), 36.0, 3.5), 12.0);
	float r = length(p); vec2 way = p / max(r, 1.0); float sun = dot(way, SUNWARD);
	float shine = 0.5 + 0.5 * cos(3.0 * (atan(way.y, way.x) + 2.38));
	lay(c, STEEL_DARK * 0.85, belly);
	lay(c, ramp(STEEL_DARK * 1.1, STEEL, STEEL_LIGHT, clamp(0.44 + 0.34 * sun + 0.28 * (shine - 0.4), 0.0, 1.0)), belly + 1.8);
	float rim = belly + 7.5;
	lay(c, ramp(STEEL, STEEL_LIGHT, vec3(1.0, 0.99, 0.94), clamp(0.66 + 0.4 * sun, 0.0, 1.0)), rim);
	float inside = belly + 12.0;
	lay(c, ramp(STEEL_DARK * 0.8, STEEL * 0.85, STEEL_LIGHT, clamp(0.40 - 0.50 * sun, 0.0, 1.0)), inside);
	// The milk runs into the beak.
	float milk = smin(disk(q, vec2(-3.0, 0.0), 49.0), limb(q, vec2(-30.0, 0.0), vec2(-84.0, 0.0), 20.0, 2.6), 12.0);
	float curl = fbm(q * 0.030 + 2.0 * fbm(q * 0.022));
	vec3 cream = mix(vec3(0.965, 0.905, 0.800), vec3(1.0, 0.965, 0.885), smoothstep(0.30, 0.52, curl));
	shade(cream, 0.42 * smoothstep(-15.0, 2.0, disk(p, vec2(8.0, 10.0), 50.0)) * smoothstep(0.0, 0.8, sun));
	lay(c, cream * 0.86, milk);
	lay(c, cream, milk + 1.6);
	return c;
}

vec4 pen(vec2 s) {
	vec2 p = wob(s, 0.5);
	vec4 c = vec4(WALNUT, 0.0);
	vec2 back = normalize(vec2(side, -1.0)); vec2 q = turn(p, vec2(0.0), atan(back.y, back.x));
	float needle = limb(q, vec2(0.0), vec2(52.0, 0.0), 0.9, 2.8);
	lay(c, STEEL_DARK, needle - 0.8);
	lay(c, ramp(STEEL_DARK, STEEL, STEEL_LIGHT, form(needle, 3.0)), needle);
	float grip = smin(limb(q, vec2(56.0, 0.0), vec2(100.0, 0.0), 5.2, 7.6), limb(q, vec2(100.0, 0.0), vec2(150.0, 0.0), 7.6, 4.6), 5.0);
	float grain = fbm(vec2(q.y * 0.5, q.x * 0.05));
	lay(c, WALNUT * 0.40, grip - 0.9);
	solid(c, mix(vec3(0.60, 0.315, 0.175), vec3(0.45, 0.215, 0.125), smoothstep(0.40, 0.62, grain)), grip, 7.0);
	solid(c, vec3(0.86, 0.66, 0.36), max(limb(q, vec2(50.0, 0.0), vec2(60.0, 0.0), 5.4, 5.8), abs(q.x - 55.0) - 4.5), 5.0);
	return c;
}

// The first finger points, the others are closed, the thumb is on the side of the cup. A teal sleeve.
vec4 hand(vec2 s) {
	vec2 p = wob(s, 0.7);
	vec4 c = vec4(SKIN, 0.0);
	vec2 along = normalize(vec2(side * 40.0, 62.0));
	// q.x goes from the tip to the arm, q.y from the thumb to the little finger.
	vec2 q = turn(p, vec2(0.0), atan(along.y, along.x)); q.y *= -side;
	float finger = limb(q, vec2(11.0, 0.0), vec2(66.0, 1.0), 9.5, 12.0);
	float palm = smin(box(q, vec2(56.0, -12.0), vec2(100.0, 40.0), 16.0), limb(q, vec2(94.0, 12.0), vec2(130.0, 12.0), 19.0, 17.0), 10.0);
	float thumb = smin(limb(q, vec2(88.0, -6.0), vec2(66.0, -21.0), 9.0, 8.0), limb(q, vec2(66.0, -21.0), vec2(50.0, -20.0), 8.0, 6.5), 4.0);
	float folded = 1e6;
	for (int i = 0; i < 3; i++) { folded = min(folded, limb(q, vec2(56.0 + float(i) * 4.0, 15.5 + float(i) * 11.0), vec2(82.0, 14.0 + float(i) * 10.0), 7.6, 7.0)); }
	float all = min(min(min(finger, palm), thumb), folded);
	// A darker edge keeps the hand clear on milk, steel and coffee.
	lay(c, vec3(0.36, 0.17, 0.12), all - 2.0);
	lay(c, lit(SKIN, form(thumb, 9.0)), thumb);
	lay(c, lit(SKIN, form(palm, 17.0)), palm);
	for (int i = 2; i >= 0; i--) {
		float f = limb(q, vec2(56.0 + float(i) * 4.0, 15.5 + float(i) * 11.0), vec2(82.0, 14.0 + float(i) * 10.0), 7.6, 7.0);
		lay(c, SKIN * vec3(0.62, 0.43, 0.39), max(f - 1.3, q.x - 78.0));
		lay(c, lit(SKIN, form(f, 8.0)), max(f, q.x - 79.0));
	}
	lay(c, SKIN * vec3(0.62, 0.43, 0.39), max(finger - 1.3, q.x - 66.0));
	lay(c, lit(SKIN, form(finger, 10.0)), finger);
	float nail = oval(q, vec2(9.0, 0.0), vec2(7.0, 5.2));
	lay(c, SKIN * vec3(0.74, 0.55, 0.52), nail - 0.9);
	lay(c, vec3(0.985, 0.850, 0.760), nail);
	lay(c, SKIN * vec3(0.70, 0.50, 0.46), max(abs(abs(q.x - 38.0) - 2.2) - 0.6, abs(q.y) - 6.0));
	float sleeve = box(q, vec2(114.0, -14.0), vec2(141.0, 38.0), 6.0);
	lay(c, TEAL_DARK, sleeve - 1.8);
	solid(c, TEAL * 1.05, sleeve, 14.0);
	lay(c, TEAL_LIGHT, max(abs(q.x - 120.0) - 1.2, abs(q.y - 12.0) - 22.0));
	return c;
}

vec4 bar(vec2 s) {
	vec2 p = wob(s, 0.9);
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.0);
	c.a = 0.62 * smoothstep(9.0, -4.0, box(s, vec2(-23.0, -160.0), vec2(33.0, 174.0), 14.0));
	float board = box(p, vec2(-28.0, -168.0), vec2(28.0, 168.0), 14.0);
	vec3 wood = oak(p.yx + vec2(0.0, 40.0), 900.0) * 1.15;
	lay(c, OAK_DARK, board - 1.2);
	lay(c, wood, board);
	lay(c, mix(OAK_LIGHT, HONEY, 0.45), max(board + 1.0, abs(p.x + 25.0) - 1.6));
	lay(c, OAK_DARK * 0.9, box(p, vec2(-17.0, -153.0), vec2(17.0, 153.0), 9.0));
	lay(c, vec3(0.965, 0.930, 0.850), box(s, vec2(-14.0, -150.0), vec2(14.0, 150.0), 6.0));
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec4 j = jug(s); vec4 n = pen(s); vec4 h = hand(s); vec4 b = bar(s);
	if (part == 0) { COLOR = vec4(counter_top(s), 1.0); }
	else { COLOR = part == 1 ? j : part == 2 ? n : part == 3 ? h : b; }
}
