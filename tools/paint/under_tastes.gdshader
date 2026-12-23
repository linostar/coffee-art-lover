shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// A small picture for each taste word of the recipe book. Cells of 80 units, 4 in a row, in the order
// of TasteWords.WORDS: balanced, sour, bitter, thin / strong, scalded, cold, flat foam.
// BAKE tastes 0 0 320 160 scale=2 fine=0.4

const vec3 BRASS = vec3(0.780, 0.560, 0.270);

void veil(inout vec4 c, vec3 paint, float a) {
	float all = a + c.a * (1.0 - a);
	c.rgb = mix(c.rgb, paint, a / max(all, 0.0001)); c.a = all;
}
void ground(inout vec4 c, vec2 q, float y, float r) { veil(c, vec3(0.27, 0.13, 0.12), 0.50 * smoothstep(1.15, 0.4, length((q - vec2(5.0, y)) / vec2(r, 6.0)))); }
float flame(vec2 q, float r) {
	float d = smin(disk(q, vec2(0.0, 0.0), r), limb(q, vec2(0.0, -r * 0.35), vec2(r * 0.30, -r * 2.05), r * 0.80, 0.6), r * 0.35);
	d = smin(d, limb(q, vec2(-r * 0.55, 0.0), vec2(-r * 0.98, -r * 1.25), r * 0.45, 0.6), r * 0.22);
	return smin(d, limb(q, vec2(r * 0.60, 0.0), vec2(r * 1.02, -r * 0.95), r * 0.38, 0.6), r * 0.20);
}

vec4 thing(int i, vec2 q) {
	vec4 c = vec4(vec3(0.45, 0.30, 0.22), 0.0);
	if (i == 0) { // scales in balance
		ground(c, q, 31.0, 24.0);
		solid(c, BRASS, limb(q, vec2(0.0, -26.0), vec2(0.0, 24.0), 2.8, 3.6), 3.0);
		solid(c, BRASS * 0.9, max(oval(q, vec2(0.0, 31.0), vec2(17.0, 10.0)), q.y - 31.0), 8.0);
		solid(c, BRASS, limb(q, vec2(-27.0, -20.0), vec2(27.0, -20.0), 2.6, 2.6), 3.0);
		solid(c, BRASS * 1.1, disk(q, vec2(0.0, -28.0), 5.0), 5.0);
		for (int k = 0; k < 2; k++) {
			vec2 m = vec2(k == 0 ? -26.0 : 26.0, 6.0);
			lay(c, BRASS * 0.62, min(seg(q, vec2(m.x, -19.0), m - vec2(11.0, 0.0), 0.9), seg(q, vec2(m.x, -19.0), m + vec2(11.0, 0.0), 0.9)));
			solid(c, k == 0 ? vec3(0.40, 0.21, 0.12) : vec3(0.96, 0.90, 0.80), oval(q, m + vec2(0.0, -2.0), vec2(8.0, 6.0)), 6.0);
			solid(c, BRASS, max(oval(q, m, vec2(13.0, 10.0)), m.y - q.y), 8.0);
		}
	} else if (i == 1) { // half a lemon
		ground(c, q, 27.0, 28.0);
		solid(c, vec3(0.93, 0.70, 0.18), oval(turn(q, vec2(0.0), -0.2), vec2(2.0, 3.0), vec2(32.0, 27.0)), 14.0);
		vec2 m = turn(q, vec2(-3.0, 0.0), -0.2);
		lay(c, vec3(0.99, 0.94, 0.76), oval(m, vec2(0.0), vec2(27.0, 24.0)));
		float a = atan(m.y / 24.0, m.x / 27.0); float r = length(m / vec2(27.0, 24.0));
		float wedge = max(max(abs(r - 0.52) - 0.34, 0.075 / max(r, 0.05) - abs(sin(a * 4.0)) * 0.55), 0.0);
		lay(c, mix(vec3(0.97, 0.80, 0.28), vec3(1.0, 0.90, 0.50), clamp(0.6 - m.x / 50.0 - m.y / 40.0, 0.0, 1.0)), wedge * 20.0 - 0.8);
	} else if (i == 2) { // a broken bar of dark chocolate
		ground(c, q, 27.0, 28.0);
		vec2 m = turn(q, vec2(0.0), -0.22);
		vec3 tone = vec3(0.330, 0.170, 0.115);
		float bar = max(box(m, vec2(-27.0, -22.0), vec2(28.0, 22.0), 4.0), m.x + m.y * 0.55 - 27.0 + 2.5 * sin(m.y * 0.6));
		lay(c, tone * 0.55, bar - 1.0);
		vec2 f = (fract((m + vec2(27.0, 22.0)) / vec2(18.4, 22.0)) - 0.5) * vec2(18.4, 22.0);
		float bit = box(f, vec2(-7.6, -9.4), vec2(7.6, 9.4), 2.5);
		lay(c, mix(lit(tone, 0.52 - f.x / 34.0 - f.y / 40.0), lit(tone, 0.95 - (f.x + f.y) / 30.0), smoothstep(-3.4, -1.4, bit)), max(bit, bar + 1.6));
	} else if (i == 3) { // a glass of water with a drop of coffee
		ground(c, q, 30.0, 23.0);
		float glass = taper(q, vec2(0.0, -28.0), 58.0, 21.0, 16.0, 4.0);
		lay(c, vec3(0.53, 0.62, 0.58), glass);
		lay(c, vec3(0.93, 0.93, 0.86), taper(q, vec2(0.0, -30.0), 57.0, 18.4, 13.4, 2.0));
		float water = max(taper(q, vec2(0.0, -28.0), 54.0, 18.4, 13.4, 3.0), -12.0 - q.y);
		vec3 tea = mix(vec3(0.83, 0.80, 0.68), vec3(0.72, 0.52, 0.34), 0.75 * smoothstep(0.62, 0.36, length((q - vec2(3.0, -2.0)) / vec2(26.0, 34.0)) + 0.35 * (noise(q * 0.16) - 0.5)));
		lay(c, tea, water);
		lay(c, vec3(0.97, 0.93, 0.80), oval(q, vec2(0.0, -12.0), vec2(17.3, 3.0)));
		lay(c, vec3(1.0, 0.98, 0.92), seg(q, vec2(-12.5, -6.0), vec2(-10.5, 14.0), 1.7));
	} else if (i == 4) { // a weight
		ground(c, q, 31.0, 28.0);
		vec3 iron = vec3(0.330, 0.285, 0.280);
		float ring = abs(oval(q, vec2(0.0, -17.0), vec2(15.0, 14.0))) - 4.4;
		solid(c, iron * 1.1, ring, 4.5);
		solid(c, iron, max(smin(disk(q, vec2(0.0, 9.0), 25.0), box(q, vec2(-12.0, -14.0), vec2(12.0, 0.0), 4.0), 6.0), q.y - 30.0), 22.0);
		solid(c, vec3(0.80, 0.42, 0.25), disk(q, vec2(0.0, 9.0), 11.5), 5.0);
		lay(c, vec3(0.99, 0.94, 0.84), min(seg(q, vec2(-5.0, 6.0), vec2(5.0, 6.0), 1.6), seg(q, vec2(-5.0, 12.0), vec2(5.0, 12.0), 1.6)));
	} else if (i == 5) { // a flame
		ground(c, q, 31.0, 20.0);
		lay(c, lit(vec3(0.80, 0.27, 0.13), 0.55 - q.x / 52.0 - (q.y - 8.0) / 110.0), flame(q - vec2(0.0, 10.0), 20.5));
		lay(c, lit(vec3(0.95, 0.57, 0.17), 0.62 - q.x / 40.0), flame(q - vec2(1.0, 16.0), 13.0));
		lay(c, vec3(1.0, 0.87, 0.52), flame(q - vec2(1.0, 20.5), 7.5));
	} else if (i == 6) { // a snow crystal
		float r = length(q); float a = atan(q.y, q.x);
		float k = 1.0472; a = abs(mod(a + 0.5236 + 0.12, k) - k * 0.5);
		vec2 f = vec2(cos(a), sin(a)) * r;
		float star = seg(f, vec2(0.0), vec2(29.0, 0.0), 3.1);
		star = min(star, seg(f, vec2(17.0, 0.0), vec2(25.0, 8.5), 2.6));
		star = min(star, seg(f, vec2(9.0, 0.0), vec2(14.0, 5.0), 2.4));
		lay(c, vec3(0.175, 0.330, 0.340), star - 1.5);
		lay(c, mix(vec3(0.42, 0.63, 0.61), vec3(0.72, 0.86, 0.80), clamp(0.55 - (q.x + q.y) / 60.0, 0.0, 1.0)), star);
	} else { // a cup from above, with a few large bubbles in place of foam
		ground(c, q, 26.0, 32.0);
		solid(c, vec3(0.955, 0.895, 0.800), abs(oval(q, vec2(29.0, 3.0), vec2(7.0, 8.0))) - 2.8, 3.0);
		solid(c, vec3(0.955, 0.895, 0.800), disk(q, vec2(-4.0, 0.0), 30.0), 9.0);
		lay(c, vec3(0.45, 0.25, 0.13), disk(q, vec2(-4.0, 0.0), 25.0));
		lay(c, mix(vec3(0.80, 0.58, 0.38), vec3(0.66, 0.41, 0.23), clamp(0.5 + (q.x + q.y) / 50.0, 0.0, 1.0)), disk(q, vec2(-4.0, 0.0), 23.4));
		for (int k = 0; k < 5; k++) {
			vec3 b = k == 0 ? vec3(-15.0, 5.0, 7.6) : k == 1 ? vec3(-1.0, -8.0, 10.5) : k == 2 ? vec3(7.0, 9.0, 8.4) : k == 3 ? vec3(-5.0, 14.0, 4.2) : vec3(12.0, -5.0, 3.6);
			float e = disk(q, b.xy, b.z);
			veil(c, vec3(0.40, 0.21, 0.11), 0.9 * cov(abs(e + 0.2) - 1.0));
			veil(c, vec3(1.0, 0.95, 0.84), 0.62 * cov(e + 1.6));
			lay(c, vec3(1.0, 0.99, 0.95), oval(q, b.xy - b.z * vec2(0.34, 0.38), b.z * vec2(0.30, 0.22)));
		}
	}
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 cell = floor(s / 80.0);
	vec2 q = s - (cell + 0.5) * 80.0;
	q += 1.3 * (vec2(noise(s * 0.10), noise(s * 0.10 + 50.0)) - 0.5);
	COLOR = thing(int(cell.x + 4.0 * cell.y), q);
}
