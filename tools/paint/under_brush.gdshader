shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The brush of the live shaders. It repeats without a seam.
// Red: bristles along x. Green: soft clouds. Blue: paper grain.
// BAKE brush 0 0 256 256 scale=1 data=1
uniform vec2 origin;
uniform vec2 extent;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float tile(vec2 uv, vec2 n, float seed) {
	vec2 p = uv * n; vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	vec2 a = mod(i, n) + seed; vec2 b = mod(i + 1.0, n) + seed;
	return mix(mix(hash(a), hash(vec2(b.x, a.y)), f.x), mix(hash(vec2(a.x, b.y)), hash(b), f.x), f.y);
}
void fragment() {
	float hair = 0.55 * tile(UV, vec2(4.0, 48.0), 3.0) + 0.45 * tile(UV, vec2(7.0, 96.0), 40.0);
	float cloud = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { cloud += a * tile(UV, vec2(4.0) * pow(2.0, float(i)), 9.0 + float(i) * 31.0); a *= 0.5; }
	COLOR = vec4(clamp((hair - 0.5) * 1.45 + 0.47, 0.0, 1.0), clamp((cloud - 0.48) * 1.8 + 0.47, 0.0, 1.0), floor(hash(floor(UV * extent) + 0.5) * 8.0) / 7.0, origin.x * 0.0 + 1.0);
}
