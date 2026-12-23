shader_type canvas_item;
render_mode unshaded, blend_mix;
// One brush stroke per instance. The position comes from the instance number, the colour and the
// direction from the underpainting (Hertzmann, "Painterly Rendering with Curved Brush Strokes").
uniform sampler2D base : filter_linear, repeat_disable;
uniform vec2 area;          // pixels
uniform float spacing;      // pixels between strokes
uniform vec2 brush;         // half length, half width
uniform float detail_min;   // 0 = everywhere, more = only where the picture has edges
uniform float keep_edges;   // how strictly a stroke stops at another colour
uniform float opacity = 1.0;
uniform float hue_jitter = 1.0;
uniform float quiet = 1.0;   // opacity on calm paper and plaster
uniform float seed;
varying flat vec4 paint;
varying flat vec2 rnd;
varying vec2 q;
varying flat float rough;
varying vec2 at;

float hash(vec2 p) { vec3 k = fract(vec3(p.xyx) * 0.1031); k += dot(k, k.yzx + 33.33); return fract((k.x + k.y) * k.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float lum(vec2 p) { vec4 c = textureLod(base, p / area, 0.0); return dot(c.rgb, vec3(0.35, 0.5, 0.15)) * c.a + (1.0 - c.a) * 1.6; }

void vertex() {
	int cols = int(ceil(area.x / spacing)); int rows = int(ceil(area.y / spacing));
	int count = cols * rows;
	int id = int((uint(INSTANCE_ID) * 7919u + 13u) % uint(count)); // mixed order, so no direction wins
	vec2 cell = vec2(float(id % cols), float(id / cols));
	vec2 r = vec2(hash(cell + seed), hash(cell + seed + 71.7));
	vec2 r2 = vec2(hash(cell * 1.7 + seed + 5.0), hash(cell * 1.3 + seed + 91.0));
	vec2 c = (cell + r) * spacing;
	paint = textureLod(base, c / area, 0.0);
	float e = brush.y * 0.9;
	vec2 g = vec2(lum(c + vec2(e, 0)) - lum(c - vec2(e, 0)), lum(c + vec2(0, e)) - lum(c - vec2(0, e)));
	g += 0.5 * vec2(lum(c + vec2(e, e)) - lum(c - vec2(e, e)) + lum(c + vec2(e, -e)) - lum(c - vec2(e, -e)),
			lum(c + vec2(e, e)) - lum(c - vec2(e, e)) - lum(c + vec2(e, -e)) + lum(c - vec2(e, -e)));
	float strength = length(g);
	float free_angle = 0.45 + 1.5 * (noise(c / 260.0 + seed) - 0.5) + 0.7 * (r2.x - 0.5);
	vec2 free_dir = vec2(cos(free_angle), -sin(free_angle));
	vec2 along = strength > 0.0001 ? vec2(-g.y, g.x) / strength : free_dir;
	if (dot(along, free_dir) < 0.0) { along = -along; }
	vec2 dir = normalize(mix(free_dir, along, smoothstep(0.02, 0.10, strength)));
	float scale = mix(0.75, 1.25, r2.y);
	if (strength < detail_min || paint.a < 0.4) { scale = 0.0; }
	vec3 tint = mix(vec3(1.035, 1.0, 0.95), vec3(0.965, 0.99, 1.045), r.x) * (1.0 + 0.10 * (r2.x - 0.5));
	// Very light areas (paper, plaster) stay calm, because text stands on them.
	float calm = smoothstep(0.99, 0.70, dot(paint.rgb, vec3(0.35, 0.5, 0.15)));
	paint.rgb *= mix(vec3(1.0), tint, hue_jitter * mix(0.22, 1.0, calm));
	paint.a = mix(quiet, 1.0, max(calm, smoothstep(0.03, 0.10, strength)));
	rnd = vec2(r.x, r.y);
	rough = mix(0.035, 0.13, calm);
	q = VERTEX;
	at = c + (dir * VERTEX.x * brush.x + vec2(-dir.y, dir.x) * VERTEX.y * brush.y) * scale;
	VERTEX = at;
}

void fragment() {
	// Bristles run along the stroke. The end of the stroke is dry.
	float bend = (noise(vec2(q.x * 1.3 + rnd.x * 50.0, rnd.y * 50.0)) - 0.5) * 0.5;
	float v = q.y + bend;
	float hair = noise(vec2(v * 7.0 + rnd.x * 90.0, q.x * 0.9 + rnd.y * 30.0));
	float side = smoothstep(1.0, 0.72, abs(v) + 0.25 * (hair - 0.5));
	float tip = smoothstep(1.0, 0.70, abs(q.x) + 0.45 * (hair - 0.5));
	float dry = mix(1.0, smoothstep(0.25, 0.55, hair), smoothstep(0.1, 0.9, q.x));
	vec4 under = texture(base, at / area);
	float other = distance(under.rgb, paint.rgb) + (1.0 - under.a);
	float stop = 1.0 - smoothstep(0.10, 0.22, other * keep_edges);
	vec3 col = paint.rgb * (1.0 + rough * (hair - 0.5) - 0.35 * rough * v);
	COLOR = vec4(col, side * tip * dry * stop * opacity * paint.a);
}
