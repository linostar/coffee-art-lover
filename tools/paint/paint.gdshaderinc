// Shared by all underpaintings. Units are the 1280x720 stage. y points down. Light: upper left.
// The colours are the palette of docs/art-direction.md. Shapes are distances: below 0 is inside.
uniform vec2 origin = vec2(-160.0, -120.0);
uniform vec2 extent = vec2(1600.0, 960.0);

const vec3 INK = vec3(0.200, 0.098, 0.059);
const vec3 PAPER = vec3(0.984, 0.945, 0.871);
const vec3 WALL = vec3(0.945, 0.855, 0.722);
const vec3 WALL_SHADE = vec3(0.800, 0.635, 0.490);
const vec3 OAK_LIGHT = vec3(0.875, 0.655, 0.420);
const vec3 OAK = vec3(0.690, 0.450, 0.255);
const vec3 OAK_DARK = vec3(0.420, 0.243, 0.153);
const vec3 TEAL_LIGHT = vec3(0.600, 0.745, 0.655);
const vec3 TEAL = vec3(0.294, 0.463, 0.427);
const vec3 TEAL_DARK = vec3(0.157, 0.271, 0.267);
const vec3 STEEL_LIGHT = vec3(0.960, 0.925, 0.850);
const vec3 STEEL = vec3(0.690, 0.655, 0.610);
const vec3 STEEL_DARK = vec3(0.345, 0.310, 0.310);
const vec3 COFFEE = vec3(0.169, 0.078, 0.047);
const vec3 CREMA = vec3(0.816, 0.541, 0.173);
const vec3 HONEY = vec3(1.000, 0.835, 0.510);
const vec3 TERRA = vec3(0.541, 0.247, 0.141);
const vec3 TERRA_LIGHT = vec3(0.820, 0.455, 0.290);
const vec3 LEAF = vec3(0.400, 0.510, 0.290);
const vec3 LEAF_DARK = vec3(0.196, 0.290, 0.212);
const vec3 PLUM = vec3(0.271, 0.129, 0.122);

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + 17.1; a *= 0.5; }
	return v;
}
// Hand-drawn wobble: no line in the shop is perfectly straight.
vec2 wob(vec2 p, float amount) { return p + amount * (vec2(fbm(p * 0.018), fbm(p * 0.018 + 40.0)) - 0.5) * 2.0; }

float box(vec2 p, vec2 a, vec2 b, float r) { vec2 h = (b - a) * 0.5; vec2 q = abs(p - (a + b) * 0.5) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float disk(vec2 p, vec2 c, float r) { return length(p - c) - r; }
float oval(vec2 p, vec2 c, vec2 r) { vec2 q = (p - c) / r; float k = length(q); return (k - 1.0) * k / max(length(q / r), 1e-5); }
float seg(vec2 p, vec2 a, vec2 b, float r) { vec2 d = b - a; float h = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0); return length(p - a - d * h) - r; }
// A tapered line: radius ra at a, rb at b.
float limb(vec2 p, vec2 a, vec2 b, float ra, float rb) { vec2 d = b - a; float h = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0); return length(p - a - d * h) - mix(ra, rb, h); }
// A box whose half width goes from wa (top) to wb (bottom).
float taper(vec2 p, vec2 top, float height, float wa, float wb, float r) {
	float t = clamp((p.y - top.y) / height, 0.0, 1.0);
	float w = mix(wa, wb, t);
	vec2 q = vec2(abs(p.x - top.x) - w + r, abs(p.y - top.y - height * 0.5) - height * 0.5 + r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float smin(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0); return mix(b, a, h) - k * h * (1.0 - h); }
float cov(float d) { return smoothstep(0.8, -0.8, d); }
void put(inout vec3 col, vec3 paint, float d) { col = mix(col, paint, cov(d)); }
void glaze(inout vec3 col, vec3 paint, float amount) { col = mix(col, paint, clamp(amount, 0.0, 1.0)); }
// Shadow is a warm plum glaze, never grey or black.
void shade(inout vec3 col, float amount) { col *= mix(vec3(1.0), vec3(0.50, 0.33, 0.36), clamp(amount, 0.0, 1.0)); }
void sunlit(inout vec3 col, float amount) { col = mix(col, 1.0 - (1.0 - col) * (1.0 - HONEY * 0.75), clamp(amount, 0.0, 1.0)); }
void cast(inout vec3 col, float d, float soft, float amount) { shade(col, amount * smoothstep(soft, -soft * 0.6, d)); }
vec3 ramp(vec3 dark, vec3 mid, vec3 bright, float t) { return t < 0.5 ? mix(dark, mid, smoothstep(0.0, 0.5, t)) : mix(mid, bright, smoothstep(0.5, 1.0, t)); }
// A round body lit from the left. x goes from -1 to 1. Light comes back at the right edge.
float tube(float x) { return clamp(0.86 - 0.95 * abs(x + 0.42) + 0.22 * smoothstep(0.75, 1.0, x), 0.0, 1.0); }

vec3 oak(vec2 p, float plank) {
	float row = floor(p.y / plank);
	vec2 q = vec2(p.x + hash(vec2(row, 3.0)) * 900.0, p.y);
	float grain = fbm(vec2(q.x * 0.008, q.y * 0.16 + 2.5 * fbm(q * 0.006)));
	float line = fbm(vec2(q.x * 0.02, q.y * 0.55 + 3.0 * fbm(q * 0.007)));
	vec3 col = ramp(OAK_DARK, OAK, OAK_LIGHT, 0.18 + 0.75 * grain + 0.18 * (hash(vec2(row, 9.0)) - 0.5));
	col = mix(col, OAK_DARK, 0.35 * smoothstep(0.56, 0.70, line));
	float edge = abs(fract(p.y / plank + 0.5) - 0.5) * plank;
	return mix(OAK_DARK * 0.8, col, 0.35 + 0.65 * smoothstep(0.5, 3.0, edge));
}
vec3 steel(float t) { // t: 0..1 across the body, with bands as in real polished metal
	float b = 0.55 + 0.45 * cos(t * 9.0 + 0.6) * (1.0 - t * 0.5);
	return ramp(STEEL_DARK, STEEL, STEEL_LIGHT, clamp(b * 0.75 + 0.28 * (1.0 - t), 0.0, 1.0));
}
// Old brass, for scales, rims and pins. t: 0 (shade) to 1 (sun). For a turned part give it bands of
// light as steel() has.
vec3 old_brass(float t) { return ramp(vec3(0.36, 0.20, 0.10), vec3(0.780, 0.560, 0.270), vec3(1.0, 0.90, 0.62), clamp(t, 0.0, 1.0)); }
// Sun through a window: slanted bright panes on a wall or a table.
float panes(vec2 p, vec2 at, vec2 pane, float slant, float soft) {
	vec2 q = p - at; q.x += q.y * slant;
	vec2 c = abs(fract(q / pane) - 0.5) * pane;
	vec2 inside = smoothstep(vec2(0.0), vec2(soft), pane * 0.5 - 5.0 - c);
	vec2 cell = floor(q / pane);
	float on = step(0.0, cell.x) * step(cell.x, 1.0) * step(0.0, cell.y) * step(cell.y, 2.0);
	return inside.x * inside.y * on;
}
void leaf(inout vec3 col, vec2 p, vec2 a, vec2 b, float w, vec3 tone) {
	vec2 d = b - a; float l = length(d); vec2 u = d / l; vec2 q = vec2(dot(p - a, u), dot(p - a, vec2(-u.y, u.x)));
	float t = clamp(q.x / l, 0.0, 1.0);
	float half_w = w * pow(max(sin(3.1416 * pow(t, 0.75)), 0.0), 0.8);
	float d2 = max(abs(q.y) - half_w, max(-q.x, q.x - l));
	vec3 c = mix(tone, q.y * sign(u.x + 0.001) < 0.0 ? mix(tone, HONEY, 0.35) : tone * 0.72, 0.8);
	c = mix(c, tone * 0.6, smoothstep(1.4, 0.4, abs(q.y)) * 0.6);
	put(col, c, d2);
}
void bean(inout vec3 col, vec2 p, vec2 c, float r, float turn, vec3 tone) {
	vec2 q = p - c; q = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * q;
	cast(col, oval(p - vec2(4.0, 5.0), c, vec2(r * 1.05, r * 0.8)), 5.0, 0.7);
	float d = oval(q, vec2(0.0), vec2(r, r * 0.68));
	vec2 n = (p - c) / r;
	put(col, ramp(tone * 0.45, tone, mix(tone, HONEY, 0.45), clamp(0.55 - 0.45 * (n.x + n.y), 0.0, 1.0)), d);
	put(col, tone * 0.32, max(abs(q.y - sin(q.x / r * 2.6) * r * 0.13) - r * 0.07, d + r * 0.12));
}

// For pictures with a transparent ground: puts a shape on `c` and keeps clean colours at its edge.
void lay(inout vec4 c, vec3 paint, float d) {
	float a = cov(d); float all = a + c.a * (1.0 - a);
	c.rgb = c.a <= 0.0 && a <= 0.0 ? paint : mix(c.rgb, paint, a / max(all, 0.0001));
	c.a = all;
}
// The light on a round body, 0 (shade) to 1 (sun), from its distance `d`. `r` is how far the
// rounding goes in from the edge. It works for every shape. Do not call it in an `if` that
// depends on the pixel.
float form(float d, float r) {
	vec2 g = vec2(dFdx(d), dFdy(d));
	float l = length(g); g = l > 0.0001 ? g / l : vec2(0.0);
	float h = clamp(-d / r, 0.0, 1.0);
	vec3 n = vec3(g * (1.0 - h), sqrt(h * (2.0 - h)));
	float light = dot(n, normalize(vec3(-0.66, -0.52, 0.54)));
	return clamp(0.40 + 0.62 * light + 0.16 * smoothstep(-0.2, 1.0, g.x * (1.0 - h)) * smoothstep(0.35, 0.0, h), 0.0, 1.0);
}
// One colour in shade, half light and sun.
vec3 lit(vec3 tone, float t) { return ramp(tone * vec3(0.50, 0.37, 0.41), tone, mix(tone, vec3(1.0, 0.93, 0.74), 0.42), t); }
void solid(inout vec4 c, vec3 tone, float d, float r) { lay(c, lit(tone, form(d, r)), d); }
vec2 turn(vec2 p, vec2 c, float a) { vec2 q = p - c; float s = sin(a); float k = cos(a); return vec2(k * q.x + s * q.y, -s * q.x + k * q.y); }

// --- Things that more than one picture needs ---

// Tiles with pale joints. `p` in stage units.
vec3 tiles(vec2 p) {
	vec2 t = p / vec2(74.0, 48.0); t.x += 0.5 * mod(floor(t.y), 2.0);
	vec2 f = abs(fract(t) - 0.5) * vec2(74.0, 48.0);
	vec3 tile = mix(TEAL_LIGHT, WALL, 0.45 + 0.25 * hash(floor(t)));
	tile = mix(tile, vec3(1.0, 0.97, 0.9), 0.35 * smoothstep(0.2, 0.0, length(fract(t) - vec2(0.25, 0.25))));
	return mix(WALL_SHADE * 0.86, tile * (0.92 - 0.1 * smoothstep(400.0, 1400.0, p.x)), smoothstep(0.0, 2.5, min(37.0 - f.x, 24.0 - f.y) - 1.0));
}
// The room of every station that is seen from the side: plaster in the morning sun, tiles from
// y = 470, and the oak table from y = 606. `s` is straight, `p` is wob(s, 2.2).
vec3 room(vec2 p) {
	vec3 col = mix(WALL, WALL_SHADE, smoothstep(200.0, 1400.0, length(p - vec2(420.0, -60.0)) + 260.0 * (fbm(p * 0.004) - 0.5)));
	col *= 0.96 + 0.09 * fbm(p * 0.012);
	sunlit(col, 0.55 * panes(p, vec2(560.0, -60.0), vec2(210.0, 230.0), 0.35, 26.0));
	sunlit(col, 0.30 * smoothstep(620.0, 0.0, length(p - vec2(-120.0, 40.0))));
	col = mix(col, tiles(p), step(470.0, p.y));
	float table = 606.0 - p.y;
	vec3 wood = oak(p, 58.0);
	wood *= mix(1.12, 0.80, smoothstep(0.0, 1400.0, p.x));
	sunlit(wood, 0.40 * panes(p, vec2(470.0, 560.0), vec2(230.0, 90.0), 1.1, 16.0));
	cast(wood, p.y - 612.0, 30.0, 0.35);
	cast(col, 606.0 - p.y, 34.0, 0.4);
	put(col, wood, table);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), max(table, p.y - 613.0));
	return col;
}
// The last step of every full picture: the right and the bottom fall into a soft shade.
void evening_side(inout vec3 col, vec2 s) { shade(col, 0.30 * smoothstep(500.0, 1250.0, length(s - vec2(420.0, 260.0)))); }
// A sheet of heavy paper with a shadow. Text on it is live. `c` is wob(s, 3.4).
void sheet(inout vec3 col, vec2 s, vec2 c, vec2 a, vec2 b) {
	float d = box(c, a, b, 12.0);
	cast(col, box(c, a + vec2(12.0, 20.0), b + vec2(17.0, 21.0), 14.0), 26.0, 0.72);
	vec3 paper = PAPER * (0.985 + 0.03 * fbm(s * 0.02));
	paper = mix(paper, vec3(0.955, 0.875, 0.755), 0.55 * smoothstep(60.0, 0.0, -d) * (0.4 + 0.8 * fbm(s * 0.015)));
	put(col, vec3(0.74, 0.56, 0.41), box(c, a, b + vec2(2.0, 3.0), 12.0));
	put(col, paper, d);
}
void cup(inout vec3 col, vec2 p, vec2 c, float r, vec3 tone) {
	cast(col, oval(p, c + vec2(r * 0.5, r * 1.02), vec2(r * 1.5, r * 0.22)), 10.0, 0.7);
	put(col, lit(tone * 0.95, 0.62 - (p.x - c.x - r) / r * 0.35), abs(length((p - c - vec2(r * 1.02, r * 0.36)) * vec2(1.0, 0.9)) - r * 0.34) - r * 0.095);
	float d = max(oval(p, c, vec2(r, r * 1.02)), c.y - p.y);
	put(col, ramp(tone * 0.62, tone * 0.93, mix(tone, vec3(1.0, 0.98, 0.92), 0.6), tube((p.x - c.x) / r)), d);
	put(col, mix(tone, vec3(1.0, 0.98, 0.92), 0.55), oval(p, c, vec2(r, r * 0.17)));
	put(col, tone * 0.55, oval(p, c + vec2(0.0, 1.0), vec2(r * 0.88, r * 0.12)));
}
void jar(inout vec3 col, vec2 p, vec2 foot, vec2 half_size, vec3 inside, vec3 lid, float fill) {
	vec2 a = foot - vec2(half_size.x, half_size.y * 2.0); vec2 b = foot + vec2(half_size.x, 0.0);
	float x = (p.x - foot.x) / half_size.x;
	cast(col, box(p, a + vec2(8.0, 12.0), b + vec2(16.0, 3.0), 9.0), 12.0, 0.55);
	float d = box(p, a, b, 9.0);
	put(col, mix(WALL, TEAL_LIGHT, 0.35) * 0.98, d);
	float level = foot.y - half_size.y * 2.0 * fill;
	vec3 grains = ramp(inside * 0.5, inside, mix(inside, HONEY, 0.35), tube(x) * 0.8 + 0.35 * (noise(p * 0.45) - 0.5) + 0.1);
	put(col, grains, max(box(p, a + 4.0, b - 4.0, 6.0), level - p.y + 2.5 * sin(p.x * 0.2)));
	glaze(col, vec3(1.0, 0.98, 0.92), 0.65 * cov(box(p, vec2(a.x + 7.0, a.y + 12.0), vec2(a.x + 12.0, b.y - 14.0), 2.5)));
	put(col, ramp(lid * 0.5, lid, mix(lid, HONEY, 0.4), tube(x)), box(p, a + vec2(-2.0, -13.0), vec2(b.x + 2.0, a.y + 4.0), 4.0));
	put(col, PAPER * 0.97, box(p, vec2(foot.x - half_size.x * 0.58, foot.y - half_size.y * 1.05), vec2(foot.x + half_size.x * 0.58, foot.y - half_size.y * 0.55), 3.0));
	put(col, INK, max(abs(p.y - foot.y + half_size.y * 0.80 - 1.5 * sin(p.x * 0.7)) - 1.2, abs(p.x - foot.x) - half_size.x * 0.36));
}
// A pot with leaves, for a corner. `foot` is the middle of its lower edge.
void potted_plant(inout vec3 col, vec2 p, vec2 foot) {
	cast(col, oval(p, foot + vec2(20.0, 0.0), vec2(74.0, 16.0)), 22.0, 0.9);
	put(col, ramp(TERRA * 0.55, TERRA, TERRA_LIGHT, tube((p.x - foot.x) / 56.0)), taper(p, foot - vec2(0.0, 100.0), 100.0, 58.0, 42.0, 8.0));
	put(col, ramp(TERRA * 0.6, TERRA, TERRA_LIGHT, tube((p.x - foot.x) / 64.0) + 0.1), box(p, foot - vec2(64.0, 114.0), foot + vec2(64.0, -86.0), 7.0));
	put(col, LEAF_DARK * 0.8, oval(p, foot - vec2(0.0, 116.0), vec2(50.0, 20.0)));
	for (int i = 0; i < 13; i++) {
		float a = -2.75 + float(i) * 0.20; float l = 150.0 + 70.0 * hash(vec2(float(i), 2.0));
		vec2 root = foot + vec2((float(i) - 6.0) * 5.0, -110.0);
		leaf(col, p, root + vec2(cos(a), sin(a)) * 18.0, root + vec2(cos(a) * l * 0.8, sin(a) * l), 20.0, mix(LEAF_DARK, LEAF, hash(vec2(float(i), 7.0))));
	}
}
