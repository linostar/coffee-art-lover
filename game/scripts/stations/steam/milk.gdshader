shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The milk in the cut-away jug of the steam station. UV y = 0 top, 1 bottom. Over the surface it is
// empty: the inside of the jug is baked (game/art/steam.webp).
uniform float level = 0.45;   // milk height, 0..1
uniform float foam = 0.0;     // foam thickness, 0..1
uniform float coarse = 0.0;   // 0 = silky microfoam, 1 = soap bubbles
uniform float large = 0.0;    // 0 = the bubbles of a hiss, 1 = the large ones of a splutter
uniform float roll = 0.0;
uniform float hiss = 0.0;
uniform float splutter = 0.0;
uniform float screech = 0.0;
uniform float turn = 0.0;     // accumulated whirlpool angle
uniform float clock = 0.0;
uniform vec2 tip = vec2(0.5, 0.5);
uniform float scald = 0.0;

const vec2 SIZE = vec2(380.0, 406.0); // SteamStation.JUG
const float CORNER = 24.0;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// The bubble that covers p: x = distance to its edge, y = its id, zw = the way from its middle.
vec4 bubbles(vec2 p) {
	vec2 cell = floor(p); vec2 f = fract(p);
	vec4 best = vec4(1.0, 0.0, 0.0, 0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float h = hash(cell + o);
			vec2 c = f - o - 0.5 - 0.24 * vec2(sin(h * 40.0), cos(h * 70.0));
			float d = length(c) - (0.23 + 0.24 * h);
			if (d < best.x) { best = vec4(d, h, c); }
		}
	}
	return best;
}

void fragment() {
	float h = 1.0 - UV.y;
	float side = clamp(UV.x * 2.0 - 1.0, -0.999, 0.999);
	float close = exp(-pow((UV.x - tip.x) * 4.0, 2.0));
	float wave = 0.006 * sin(UV.x * 21.0 + clock * 9.0) * (roll + hiss + screech)
		+ splutter * close * (0.020 * sin(UV.x * 34.0 - clock * 23.0) + 0.012 * sin(UV.x * 71.0 + clock * 31.0));
	float dip = roll * 0.10 * exp(-pow((UV.x - 0.5) * 4.0, 2.0)) - roll * 0.02;
	float top = level + wave - dip;

	// The paint is on a turning cylinder, so a roll looks like a whirlpool from the side.
	float a = asin(side) + turn;
	float slope = side * (0.10 + 0.16 * roll);
	float hair = texture(brush, vec2(a * 0.26, h * 1.9 + slope)).r;
	float cloud = texture(brush, vec2(a * 0.159, h * 0.85 + slope * 0.6)).g;
	float silky = (1.0 - smoothstep(0.10, 0.45, coarse)) * smoothstep(0.01, 0.05, foam);
	vec3 milk = mix(vec3(0.900, 0.790, 0.640), vec3(1.0, 0.955, 0.865), smoothstep(0.30, 0.62, cloud + 0.35 * (hair - 0.5)));
	// Silk is one smooth tone with a soft gloss that runs around the jug.
	milk = mix(milk, vec3(0.990, 0.930, 0.825), 0.60 * silky);
	float ribbon = smoothstep(0.60, 1.0, sin(h * 21.0 + side * (1.5 + 2.5 * roll) + a * 1.0 + 2.0 * cloud));
	milk = mix(milk, vec3(1.0, 0.985, 0.940), ribbon * (0.30 * silky + 0.45 * roll));
	milk = mix(milk, vec3(0.850, 0.690, 0.490), scald * 0.6);

	// The air at the tip. A hiss makes many fine bubbles, a splutter makes a few large ones.
	vec2 way = (UV - tip) * vec2(0.94, 1.0);
	float fine_cloud = exp(-dot(way, way) * 70.0) * (hiss + 0.55 * screech + 0.30 * roll);
	vec4 b = bubbles(vec2(UV.x * 38.0 + 0.3 * sin(clock * 7.0), UV.y * 40.0 + clock * 6.0));
	vec3 pearl = mix(vec3(0.660, 0.480, 0.330), vec3(1.0, 0.990, 0.955), smoothstep(-0.03, -0.14, b.x));
	float fine = clamp(1.7 * fine_cloud * smoothstep(0.03, 0.0, b.x), 0.0, 0.95);
	float big_cloud = exp(-dot(way, way) * 26.0) * splutter;
	vec4 g = bubbles(vec2(UV.x * 10.0 + 0.5 * sin(clock * 9.0), UV.y * 10.6 + clock * 2.6));
	vec3 globe = mix(vec3(0.500, 0.320, 0.200), vec3(1.0, 0.975, 0.910), smoothstep(-0.02, -0.12, g.x));
	globe = mix(globe, vec3(1.0), smoothstep(0.11, 0.05, length(g.zw + 0.14)));

	// The foam: smooth cream, or rings of soap bubbles.
	float under = top - foam - 0.012 * (texture(brush, vec2(a * 0.32, 0.4)).g - 0.4);
	float in_foam = smoothstep(under - 0.010, under + 0.010, h) * step(0.004, foam);
	vec3 cream = vec3(1.0, 0.980, 0.925) * (0.965 + 0.05 * hair);
	cream = mix(cream, vec3(1.0, 0.995, 0.965), 0.6 * silky * smoothstep(0.55, 1.0, sin(h * 34.0 + side * 2.0 + a)));
	float size = mix(46.0, mix(23.0, 10.5, large), coarse);
	vec4 f = bubbles(vec2(a * 0.30 * size, h * size));
	float seen = smoothstep(0.08, 0.45, coarse);
	cream = mix(cream, vec3(0.640, 0.460, 0.310), smoothstep(0.10, 0.0, abs(f.x)) * seen * 0.80);
	cream = mix(cream, vec3(1.0), smoothstep(0.10, 0.04, length(f.zw + 0.11)) * seen * step(f.x, -0.1));

	vec3 col = mix(milk, cream, in_foam);
	// A soft tan line under the foam, as in a glass of latte.
	col = mix(col, vec3(0.820, 0.660, 0.480), 0.45 * smoothstep(0.012, 0.0, abs(h - under)) * step(0.02, foam));
	col = mix(col, pearl, fine);
	col = mix(col, globe, clamp(1.6 * big_cloud * smoothstep(0.02, -0.01, g.x), 0.0, 0.95));
	// The jug is round: light from the left, shade at the right and at the floor.
	col *= mix(vec3(1.0), vec3(0.70, 0.56, 0.54), smoothstep(0.15, 1.15, side) * 0.75 + smoothstep(-0.78, -1.10, side) * 0.7);
	col *= mix(vec3(0.86, 0.77, 0.73), vec3(1.0), smoothstep(0.0, 0.16, h));
	// The surface has a dark thin edge, so its height is clear.
	col = mix(col, vec3(0.560, 0.380, 0.260), 0.75 * smoothstep(0.009, 0.002, top - h));

	vec2 q = abs(UV * SIZE - SIZE * 0.5) - SIZE * 0.5 + CORNER;
	float edge = length(max(q, 0.0)) - CORNER;
	float body = UV.y > 0.5 ? cov(edge) : 1.0;
	COLOR = vec4(col, body * smoothstep(top + 0.0025, top - 0.0025, h));
}
