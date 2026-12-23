shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// Coffee beans and their bowl, for the `bean` and `weigh` stations (BeanArt in bean_art.gd).
//   0  single beans: 8 angles from left to right (22.5 degrees each), 4 roasts from top to bottom,
//      cells of 40 units, half length 16. The light is the same in all of them.
//   1  heaps, 200x150 each: light, medium / medium-dark, dark
//   2  an empty bowl. The middle of its rim is at (0, 0)
//   3  only its front, which lies over the beans in it
uniform int kind = 0;
// BAKE bean_sprites 0 0 320 160 scale=2 fine=0.4 kind=0
// BAKE bean_heaps 0 0 400 300 fine=0.62 kind=1
// BAKE bean_bowl -84 -24 168 116 scale=2 fine=0.55 kind=2
// BAKE bean_bowl_front -84 -24 168 116 scale=2 fine=0.55 kind=3

const vec3 GROUND = vec3(0.27, 0.13, 0.12);

vec3 roast(float i) {
	return i < 0.5 ? vec3(0.735, 0.490, 0.270) : i < 1.5 ? vec3(0.475, 0.255, 0.135) : i < 2.5 ? vec3(0.325, 0.160, 0.098) : vec3(0.190, 0.095, 0.072);
}
void veil(inout vec4 c, vec3 paint, float a) {
	float all = a + c.a * (1.0 - a);
	c.rgb = mix(c.rgb, paint, a / max(all, 0.0001)); c.a = all;
}
void one(inout vec4 c, vec2 p, vec2 at, float r, float a, vec3 tone) {
	vec2 k = p - at;
	vec2 q = turn(p, at, a);
	float d = oval(q, vec2(0.0), vec2(r, r * 0.70));
	veil(c, GROUND * 0.6, 0.60 * smoothstep(3.0, -2.0, oval(turn(p, at + vec2(1.8, 2.6) * r / 16.0, a), vec2(0.0), vec2(r, r * 0.70))));
	float t = clamp(0.56 - 0.46 * (k.x + k.y * 1.1) / r + 0.10 * smoothstep(-3.0, 0.0, d) * step(0.0, k.x), 0.0, 1.0);
	// A dark roast shines less.
	lay(c, ramp(tone * 0.42, tone, mix(tone, vec3(1.0, 0.86, 0.62), 0.16 + 0.44 * tone.r), t), d);
	float s = q.y - sin(q.x / r * 2.7) * r * 0.13;
	lay(c, mix(tone, vec3(1.0, 0.86, 0.62), 0.08 + 0.30 * tone.r), max(abs(s - r * 0.12) - r * 0.045, d + r * 0.16));
	lay(c, tone * 0.27, max(abs(s) - r * 0.085, d + r * 0.10));
}
vec4 heap(vec2 p, vec3 tone) {
	vec4 c = vec4(GROUND, 0.0);
	veil(c, GROUND, 0.62 * smoothstep(1.12, 0.60, length((p - vec2(108.0, 116.0)) / vec2(92.0, 28.0))));
	// Rows from the back to the front.
	for (int row = 0; row < 7; row++) {
		float f = float(row);
		float half_row = row == 0 ? 0.5 : row == 1 ? 1.5 : row == 2 ? 2.0 : row == 3 ? 3.0 : row == 4 ? 3.5 : row == 5 ? 3.0 : 2.0;
		int many = int(half_row * 2.0) + 1;
		for (int i = 0; i < many; i++) {
			vec2 seed = vec2(f * 7.0 + 1.0, float(i) * 3.0 + 2.0);
			vec2 at = vec2(98.0 + (float(i) - half_row) * 21.5, 34.0 + f * 14.5 + 2.2 * pow(abs(float(i) - half_row), 1.6) * (row < 5 ? 1.0 : -0.8));
			at += 6.0 * (vec2(hash(seed), hash(seed + 31.0)) - 0.5);
			one(c, p, at, 15.5, hash(seed + 11.0) * 6.28, tone * (0.86 + 0.28 * hash(seed + 5.0)));
		}
	}
	one(c, p, vec2(16.0, 128.0), 14.0, 0.5, tone);
	one(c, p, vec2(178.0, 134.0), 14.0, 2.3, tone);
	return c;
}
vec4 bowl(vec2 p, bool is_front) {
	const vec2 RIM = vec2(65.0, 14.0);
	const vec3 CLAY = vec3(0.965, 0.905, 0.805);
	vec4 c = vec4(CLAY, 0.0);
	float x = p.x / RIM.x;
	float front = RIM.y * sqrt(max(1.0 - x * x, 0.0));
	if (!is_front) {
		c.rgb = GROUND;
		veil(c, GROUND, 0.70 * smoothstep(1.15, 0.55, length((p - vec2(9.0, 71.0)) / vec2(66.0, 15.0))));
	}
	float t = clamp(p.y / 70.0, 0.0, 1.0);
	float side = mix(RIM.x, 30.0, pow(t, 2.4));
	float body = max(max(abs(p.x) - side, p.y - 66.0 - 5.0 * sqrt(max(1.0 - p.x * p.x / 900.0, 0.0))), front - 3.0 - p.y);
	vec3 clay = ramp(CLAY * vec3(0.62, 0.50, 0.48), CLAY, vec3(1.0, 0.985, 0.94), 0.26 + 0.70 * tube(p.x / side * 0.88) - 0.10 * t);
	if (!is_front) {
		// The inner wall and the floor in the shade.
		float hole = oval(p, vec2(0.0), RIM);
		lay(c, CLAY * 0.98, hole);
		lay(c, ramp(CLAY * vec3(0.42, 0.31, 0.29), CLAY * vec3(0.66, 0.54, 0.49), CLAY * 0.92, clamp(0.40 + 0.35 * x + 0.35 * p.y / RIM.y, 0.0, 1.0)), oval(p, vec2(0.0, 0.8), RIM * vec2(0.94, 0.84)));
	}
	lay(c, clay, body);
	// A teal line under the rim, by hand.
	float line = abs(p.y - front - 5.0 - 0.5 * sin(p.x * 0.11)) - 1.9;
	lay(c, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, 0.20 + 0.60 * tube(x)), max(line, abs(p.x) - RIM.x + 1.5));
	lay(c, vec3(1.0, 0.985, 0.93), max(abs(p.y - front + 1.2) - 1.7, abs(p.x) - RIM.x + 0.8));
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec4 c;
	if (kind == 0) {
		vec2 cell = floor(s / 40.0);
		c = vec4(roast(cell.y) * 0.5, 0.0);
		one(c, s + 0.7 * (vec2(noise(s * 0.09), noise(s * 0.09 + 40.0)) - 0.5), (cell + 0.5) * 40.0, 16.0, cell.x * 3.14159 / 8.0, roast(cell.y));
	} else if (kind == 1) {
		vec2 cell = floor(s / vec2(200.0, 150.0));
		c = heap(s - cell * vec2(200.0, 150.0), roast(cell.x + 2.0 * cell.y));
	} else {
		c = bowl(wob(s, 1.2), kind == 3);
	}
	COLOR = c;
}
