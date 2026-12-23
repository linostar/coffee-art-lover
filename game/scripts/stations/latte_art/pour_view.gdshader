shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// Paints the drink from the simulated surface. The cup around it is baked (game/art/latte_art.webp).
// UV covers a square of 2.4 x surface units. 13 texture reads.
uniform sampler2D surface : filter_linear, repeat_disable;
uniform float level = 0.9;   // radius of the liquid inside the cup (rises with the fill)
uniform vec4 foam_color : source_color = vec4(1.0, 0.965, 0.89, 1.0);
uniform float milky = 0.0;   // 0 = black espresso, 1 = full of milk

const vec2 SUNWARD = vec2(-0.72, -0.69);
const int TAPS = 10;
// How far the soft edges go, as a part of the surface texture.
const float SOFT = 17.0 / 512.0;

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p);
	float aa = fwidth(r);
	vec2 q = p / level;
	float lr = length(q);
	vec2 way = q / max(lr, 0.001);
	vec2 uv = q * 0.5 + 0.5;
	vec4 s = texture(surface, uv);

	// The surface near by, from taps on a spiral. Each pixel turns the spiral, so the soft edges have the
	// grain of a dry brush, and not steps.
	float turn = 6.283 * hash(FRAGCOORD.xy);
	float near = 0.0; float tone_near = 0.0; vec2 grad = vec2(0.0);
	for (int i = 0; i < TAPS; i++) {
		float part = (float(i) + 0.5) / float(TAPS);
		float angle = float(i) * 2.39996 + turn;
		vec2 out_dir = vec2(cos(angle), sin(angle));
		vec2 there = texture(surface, uv + out_dir * sqrt(part) * SOFT).rg;
		near += there.r; tone_near += there.g; grad += out_dir * there.r;
	}
	near /= float(TAPS); tone_near /= float(TAPS); grad *= 2.0 / float(TAPS);

	// The bristles follow the flow of the crema, because its tone bends them.
	float hair = texture(brush, vec2(q.x * 0.42 + s.g * 0.30, q.y * 0.62 - s.g * 0.45)).r - 0.5;
	float cloud = texture(brush, q * 0.23 + 0.31).g - 0.5;

	// Crema: dark marbling, red brown, gold.
	float tone = smoothstep(-0.06, 0.74, mix(s.g, tone_near, 0.65) + hair * 0.20 + cloud * 0.22);
	vec3 low = mix(vec3(0.250, 0.108, 0.045), vec3(0.400, 0.205, 0.088), milky);
	vec3 middle = mix(vec3(0.520, 0.262, 0.095), vec3(0.615, 0.345, 0.148), milky);
	vec3 high = mix(vec3(0.800, 0.490, 0.185), vec3(0.775, 0.505, 0.245), milky);
	vec3 crema = tone < 0.5 ? mix(low, middle, tone * 2.0) : mix(middle, high, tone * 2.0 - 1.0);
	crema *= 1.0 + 0.10 * hair;
	// A ring of small bubbles at the wall of the cup.
	vec2 cell = p * 52.0; vec2 id = floor(cell);
	float bubble = length(fract(cell) - 0.3 - 0.4 * vec2(hash(id + 7.0), hash(id + 19.0))) / mix(0.16, 0.42, hash(id + 3.0));
	float ring = smoothstep(0.90, 0.975, lr + 0.06 * cloud) * step(hash(id), 0.62);
	crema = mix(crema, mix(vec3(0.90, 0.64, 0.32), low, smoothstep(0.55, 0.95, bubble)), 0.55 * ring * smoothstep(1.05, 0.90, bubble));
	// Darker close to the foam, so that the art has a clear edge.
	crema = mix(crema, mix(vec3(0.270, 0.115, 0.045), vec3(0.345, 0.160, 0.065), milky), 0.78 * smoothstep(0.0, 0.50, near));

	// Milk: warm cream, thicker in the middle, with a soft tan edge and the light from the upper left.
	vec3 foam = foam_color.rgb * (1.0 + 0.030 * hair + 0.030 * cloud);
	foam = mix(foam, foam * vec3(0.955, 0.875, 0.755), 0.60 * smoothstep(1.0, 0.45, near));
	float slope = dot(grad, SUNWARD);
	foam *= 1.0 - vec3(0.10, 0.15, 0.21) * clamp(slope * 1.3, 0.0, 1.0);
	foam = mix(foam, vec3(1.0, 0.985, 0.94), 0.55 * clamp(-slope * 1.3, 0.0, 1.0));
	vec3 col = mix(crema, foam, smoothstep(0.32, 0.68, s.r));

	// The wall of the cup keeps the sun away at the upper left. A low drink is deeper in the shade.
	float shade = smoothstep(-0.045, 0.045, length(p + SUNWARD * (0.055 + 0.75 * (1.0 - level))) - 0.985);
	col *= mix(vec3(1.0), vec3(0.60, 0.47, 0.47), 0.80 * shade);
	// The drink climbs a little at the wall, and the pale wall shines in it at the sunny side.
	col *= 1.0 - 0.38 * smoothstep(0.965, 1.0, lr);
	float glint = smoothstep(0.022, 0.0, abs(lr - 0.945 + 0.012 * cloud)) * smoothstep(0.55, 0.98, -dot(way, SUNWARD));
	col = mix(col, vec3(1.0, 0.86, 0.62), 0.42 * glint * (0.7 + hair));
	COLOR = vec4(col, smoothstep(level + aa, level - aa, r));
}
