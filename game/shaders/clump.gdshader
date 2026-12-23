shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// A clump of ground coffee with its shadow. Draw a white picture in a square of SPAN times its mean
// radius around its centre. COLOR.r is the shape (0 to 1), COLOR.a fades it.
const float SPAN = 1.7;
varying vec4 tint;
void vertex() { tint = COLOR; }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float edge(vec2 q, vec2 seed) { return 0.80 + 0.30 * noise(normalize(q + 0.0001) * 1.5 + seed) + 0.12 * noise(normalize(q + 0.0001) * 5.0 + seed); }
float bumps(vec2 q, vec2 seed) { return 0.42 * noise(q * 2.9 + seed) + 0.10 * noise(q * 8.0 + seed); }
void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * SPAN;
	vec2 seed = vec2(tint.r * 61.0, tint.r * 23.0);
	float rim = edge(q, seed);
	float r = length(q);
	float soft = fwidth(r) + 0.02;
	vec2 slope = vec2(bumps(q + vec2(0.08, 0.0), seed) - bumps(q - vec2(0.08, 0.0), seed), bumps(q + vec2(0.0, 0.08), seed) - bumps(q - vec2(0.0, 0.08), seed)) / 0.16;
	vec3 n = normalize(vec3(q / rim * 1.1 - slope * 0.75, sqrt(max(1.0 - r * r / (rim * rim), 0.0)) + 0.35));
	float light = clamp(0.36 + 0.74 * dot(n, vec3(-0.66, -0.52, 0.54)), 0.0, 1.0);
	vec3 dark = vec3(0.23, 0.125, 0.080); vec3 mid = vec3(0.55, 0.365, 0.245); vec3 sun = vec3(0.80, 0.605, 0.430);
	vec3 rgb = light < 0.5 ? mix(dark, mid, light * 2.0) : mix(mid, sun, light * 2.0 - 1.0);
	rgb *= 0.84 + 0.30 * noise(q * 17.0 + seed);
	vec2 away = q - vec2(0.20, 0.30);
	vec4 c = vec4(0.10, 0.04, 0.035, 0.72 * smoothstep(0.24, -0.22, length(away) - edge(away, seed)));
	over(c, rgb, smoothstep(soft, -soft, r - rim));
	COLOR = vec4(c.rgb, c.a * tint.a);
}
