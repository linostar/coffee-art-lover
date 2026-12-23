shader_type canvas_item;
// Cut-away view of the milk jug. UV y = 0 top, 1 bottom.
uniform float level = 0.45;   // milk height, 0..1
uniform float foam = 0.0;     // foam thickness, 0..1
uniform float coarse = 0.0;   // 0 = silky microfoam, 1 = soap bubbles
uniform float roll = 0.0;
uniform float hiss = 0.0;
uniform float screech = 0.0;
uniform float turn = 0.0;     // accumulated whirlpool angle
uniform float clock = 0.0;
uniform vec2 tip = vec2(0.5, 0.5);
uniform float scald = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// x = distance to the edge of the bubble that covers p, y = bubble id
vec2 bubbles(vec2 p) {
	vec2 cell = floor(p), f = fract(p);
	vec2 best = vec2(1.0, 0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		float h = hash(cell + o);
		vec2 c = o + 0.5 + 0.35 * vec2(sin(h * 40.0), cos(h * 70.0)) - f;
		float d = length(c) - (0.25 + 0.3 * h);
		if (d < best.x) best = vec2(d, h);
	}
	return best;
}

void fragment() {
	float h = 1.0 - UV.y;
	float side = clamp(UV.x * 2.0 - 1.0, -0.999, 0.999);
	float wave = 0.006 * sin(UV.x * 21.0 + clock * 9.0) * (roll + hiss * 2.0 + screech);
	float dip = roll * 0.10 * exp(-pow((UV.x - 0.5) * 4.0, 2.0)) - roll * 0.02;
	float top = level + wave - dip;
	vec3 inside = mix(vec3(0.62, 0.55, 0.50), vec3(0.80, 0.74, 0.68), smoothstep(-1.0, 0.6, side)) - 0.12 * (1.0 - h);
	vec3 col = inside;
	if (h < top) {
		// The texture is on a turning cylinder, so a roll looks like a whirlpool from the side.
		float a = asin(side) + turn;
		float slope = 0.9 * side;
		float n = noise(vec2(a * 2.2, h * 9.0 + slope + sin(a) * 1.5)) * 0.6 + noise(vec2(a * 5.0, h * 22.0 + slope * 2.0)) * 0.4;
		vec3 milk = mix(vec3(0.93, 0.85, 0.72), vec3(1.0, 0.97, 0.90), smoothstep(0.32, 0.66, n));
		milk = mix(milk, vec3(0.88, 0.74, 0.55), scald * 0.6);
		milk *= 0.82 + 0.18 * sqrt(1.0 - side * side);
		col = milk;
		// jet and air bubbles at the wand tip
		vec2 d = (UV - tip) * vec2(0.9, 1.0);
		vec2 b = bubbles(vec2(UV.x * 26.0 + sin(clock * 7.0) * 0.3, UV.y * 26.0 + clock * 6.0));
		float cloud = exp(-dot(d, d) * 90.0) * (hiss + screech * 0.8 + roll * 0.35);
		col = mix(col, mix(vec3(0.72, 0.58, 0.44), vec3(1.0), smoothstep(-0.02, -0.12, b.x)), clamp(cloud * smoothstep(0.03, 0.0, b.x), 0.0, 0.9));
		// foam layer
		float in_foam = smoothstep(top - foam - 0.012, top - foam + 0.012, h + 0.012 * noise(vec2(a * 3.0, 2.0)));
		vec3 cream = vec3(1.0, 0.985, 0.94) - 0.05 * noise(vec2(a * 6.0, h * 60.0));
		float size = mix(46.0, 13.0, coarse);
		vec2 f = bubbles(vec2(a * 0.5 * size * 0.6, h * size));
		float ring = smoothstep(0.10, 0.0, abs(f.x)) * smoothstep(0.08, 0.45, coarse);
		cream = mix(cream, vec3(0.74, 0.60, 0.46), ring * 0.75);
		cream *= 0.86 + 0.14 * sqrt(1.0 - side * side);
		col = mix(col, cream, in_foam);
		col = mix(col, vec3(0.80, 0.68, 0.54), smoothstep(0.008, 0.0, top - h) * 0.6);
	}
	COLOR = vec4(col, 1.0);
}
