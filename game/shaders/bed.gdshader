shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// Ground coffee on a flat shape: grains with a little light from the upper left. With `by_uv` the
// grains follow the UV of the shape, so they move together when the bed gets thinner.
uniform bool by_uv = false;
// Grains for each unit.
uniform float fine = 0.30;
varying vec2 at;
void vertex() { at = by_uv ? UV : VERTEX; }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float grain = noise(at * fine);
	float light = grain - noise(at * fine - vec2(0.45, 0.40));
	// Single dark and pale grains, each a little off its place, so that they make no pattern.
	vec2 cell = at * fine * 0.62; vec2 id = floor(cell);
	float near = length(fract(cell) - 0.25 - 0.5 * vec2(hash(id + 7.0), hash(id + 19.0)));
	float speck = smoothstep(0.34, 0.20, near) * (step(0.62, hash(id)) * -0.34 + step(hash(id), 0.16) * 0.30);
	COLOR.rgb *= 0.92 + 0.22 * grain * texture(brush, at / 230.0).g + 0.36 * light + speck;
}
