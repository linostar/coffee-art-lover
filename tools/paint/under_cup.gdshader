shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The cups of the served drink, in the 260x260 space of CupPicture. The drink in them is live.
// `kind` 0 to 2 is porcelain, seen a little from above, and the drink lies on it. 3 and 4 are glasses, which
// lie over the drink.
uniform int kind = 0;
// BAKE cup_latte -10 0 290 270 fine=0.62 kind=0
// BAKE cup_mug -10 0 290 270 fine=0.62 kind=1
// BAKE cup_espresso -10 0 290 270 fine=0.62 kind=2
// BAKE glass_tall -10 0 290 270 fine=0.62 kind=3
// BAKE glass_short -10 0 290 270 fine=0.62 kind=4

const vec2 TOP = vec2(130.0, 118.0);

void veil(inout vec4 c, vec3 paint, float a) {
	float all = a + c.a * (1.0 - a);
	c.rgb = mix(c.rgb, paint, a / max(all, 0.0001)); c.a = all;
}
vec4 porcelain(vec2 p, vec2 rim, float height, vec3 plate) {
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.0);
	vec2 foot = TOP + vec2(0.0, height);
	veil(c, vec3(0.27, 0.13, 0.12), 0.55 * smoothstep(1.10, 0.72, length((p - foot - vec2(9.0, 15.0)) / vec2(rim.x * 1.22 + 14.0, 23.0))));
	// The saucer: rim, well.
	float d = oval(p, foot + vec2(0.0, 6.0), vec2(rim.x * 1.22, 23.0));
	lay(c, plate * 0.55, oval(p, foot + vec2(0.0, 9.5), vec2(rim.x * 1.21, 23.0)));
	lay(c, lit(plate, tube((p.x - TOP.x) / (rim.x * 1.22) * 0.85) * 0.70 + 0.25), d);
	lay(c, lit(plate * 0.80, 0.75 - tube((p.x - TOP.x) / rim.x) * 0.5), oval(p, foot + vec2(0.0, 4.0), vec2(rim.x * 0.92, 14.0)));
	lay(c, lit(plate, 0.62), oval(p, foot + vec2(0.0, 6.0), vec2(rim.x * 0.86, 12.0)));
	shade(c.rgb, 0.75 * smoothstep(1.25, 0.6, length((p - foot - vec2(10.0, 5.0)) / vec2(rim.x * 0.72, 11.0))));
	// Handle, bowl, rim, and the inner wall over the drink.
	vec3 clay = vec3(0.955, 0.895, 0.800);
	vec2 h = p - TOP - vec2(rim.x - 1.0, height * 0.40);
	float ring = abs(length(h * vec2(0.96, 1.0)) - height * 0.22) - 6.5;
	lay(c, lit(clay * 0.96, form(ring, 7.0)), ring);
	vec2 q = p - TOP; float a = clamp(q.y / height, 0.0, 1.0);
	float side = rim.x * sqrt(max(1.0 - a * a, 0.0)) * mix(1.0, 0.86, a);
	float wide = max(side, rim.x * 0.40);
	float foot_ring = max(oval(p, foot - vec2(0.0, 1.0), vec2(rim.x * 0.42, 7.0)), foot.y - 9.0 - p.y);
	lay(c, ramp(clay * vec3(0.42, 0.32, 0.32), clay * vec3(0.72, 0.60, 0.57), clay * 0.92, 0.25 + 0.6 * tube(q.x / (rim.x * 0.42))), foot_ring);
	float bowl = max(max(abs(q.x) - wide, q.y - height + 5.0 - 5.0 * sqrt(max(1.0 - q.x * q.x / (rim.x * rim.x * 0.16), 0.0))), -q.y);
	lay(c, ramp(clay * vec3(0.60, 0.48, 0.47), clay, vec3(1.0, 0.985, 0.94), 0.22 + 0.72 * tube(q.x / wide * 0.86) - 0.16 * a), bowl);
	float lip = oval(p, TOP, rim);
	lay(c, ramp(clay * 0.82, clay, vec3(1.0, 0.99, 0.95), 0.80 - q.x / rim.x * 0.35), lip);
	lay(c, clay * ramp(vec3(0.62, 0.50, 0.46), vec3(0.80, 0.70, 0.63), vec3(1.0), clamp(0.50 + 0.18 * q.x / rim.x + 0.55 * q.y / rim.y, 0.0, 1.0)), oval(p, TOP + vec2(0.0, 0.5), rim * 0.93));
	return c;
}
vec4 glass(vec2 p, float top) {
	vec4 c = vec4(vec3(0.60, 0.68, 0.64), 0.0);
	vec2 a = vec2(66.0, top); vec2 b = vec2(194.0, 234.0);
	float mid = 130.0; float x = (p.x - mid) / 64.0;
	float curve = sqrt(max(0.0, 1.0 - x * x));
	float t = clamp((p.y - a.y) / (b.y - a.y), 0.0, 1.0);
	float wide = mix(64.0, 57.0, t);
	float body = max(abs(p.x - mid) - wide, max(a.y - p.y, p.y - b.y - 6.0 * curve + 6.0));
	veil(c, vec3(0.52, 0.60, 0.56), cov(body) * (0.05 + 0.30 * pow(min(abs(p.x - mid) / wide, 1.0), 6.0)));
	// Thick floor, walls, rim.
	float base = max(body, b.y - 9.0 + 5.0 * curve - 6.0 - p.y);
	veil(c, mix(vec3(0.62, 0.70, 0.66), vec3(1.0, 0.95, 0.82), smoothstep(0.35, 0.75, noise(p * 0.09) + 0.25 * sin(p.x * 0.12))), cov(base) * 0.80);
	float wall = max(abs(abs(p.x - mid) - wide + 2.8) - 2.8, max(a.y - p.y, p.y - b.y + 4.0));
	veil(c, p.x < mid ? mix(vec3(0.50, 0.58, 0.55), vec3(0.97, 0.98, 0.92), smoothstep(-0.94, -0.99, (p.x - mid) / wide)) : vec3(0.56, 0.62, 0.58), cov(wall) * 0.88);
	float rim = abs(oval(p, vec2(mid, a.y), vec2(63.5, 8.5))) - 1.5;
	veil(c, mix(vec3(0.60, 0.67, 0.63), vec3(1.0, 0.98, 0.92), smoothstep(0.4, -0.7, x)), cov(rim) * 0.95);
	// Brushed light.
	float glint = cov(abs(p.x - 85.0 - 3.0 * t + 2.0 * noise(p * 0.08)) - 4.5) * smoothstep(a.y + 16.0, a.y + 34.0, p.y) * smoothstep(b.y - 24.0, b.y - 60.0, p.y);
	veil(c, vec3(1.0, 0.98, 0.92), glint * 0.55);
	glint = cov(abs(p.x - 178.0 + 4.0 * t) - 1.8) * smoothstep(a.y + 30.0, a.y + 50.0, p.y) * smoothstep(b.y - 40.0, b.y - 80.0, p.y);
	veil(c, vec3(1.0, 0.94, 0.82), glint * 0.5);
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 1.0);
	if (kind == 0) { COLOR = porcelain(p, vec2(104.0, 52.0), 104.0, vec3(0.800, 0.470, 0.320)); }
	else if (kind == 1) { COLOR = porcelain(p, vec2(84.0, 32.0), 112.0, TEAL_LIGHT * 0.96); }
	else if (kind == 2) { COLOR = porcelain(p, vec2(62.0, 25.0), 78.0, vec3(0.860, 0.620, 0.330)); }
	else { COLOR = glass(p, kind == 3 ? 26.0 : 74.0); }
}
