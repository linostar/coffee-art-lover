shader_type canvas_item;
// Paints the cup from the simulated surface. UV covers a square of 2.4 x surface units.
uniform sampler2D surface : filter_linear, repeat_disable;
uniform float level = 0.9;   // radius of the liquid inside the cup (rises with the fill)
uniform float milky = 0.0;   // 0 = black espresso, 1 = full of milk

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.4;
	float r = length(p), aa = fwidth(r);
	float brush = noise(p * vec2(9.0, 34.0) + noise(p * 6.0) * 3.0) - 0.5;
	// china
	vec3 col = mix(vec3(0.93, 0.87, 0.78), vec3(1.0, 0.97, 0.91), smoothstep(-1.0, 0.9, -p.y - p.x * 0.6)) + brush * 0.03;
	float inner = smoothstep(1.02 + aa, 1.02 - aa, r);
	vec3 wall = mix(vec3(0.78, 0.66, 0.54), vec3(0.96, 0.90, 0.81), smoothstep(-0.9, 0.9, p.y + p.x * 0.5));
	col = mix(col, wall, inner);
	// drink
	vec2 q = p / level;
	float lr = length(q);
	vec2 uv = q * 0.5 + 0.5;
	vec4 s = texture(surface, uv);
	float e = 3.0 / 512.0;
	vec2 grad = vec2(texture(surface, uv + vec2(e, 0)).r - texture(surface, uv - vec2(e, 0)).r,
		texture(surface, uv + vec2(0, e)).r - texture(surface, uv - vec2(0, e)).r);
	float glow = 0.0; // crema is darker and more golden close to the foam
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		glow += texture(surface, uv + vec2(cos(a), sin(a)) * 0.012).r * 0.125;
	}
	vec3 dark = mix(vec3(0.30, 0.15, 0.07), vec3(0.50, 0.28, 0.13), milky);
	vec3 light = mix(vec3(0.62, 0.36, 0.16), vec3(0.76, 0.51, 0.29), milky);
	vec3 crema = mix(dark, light, smoothstep(0.1, 0.8, s.g + brush * 0.15));
	crema = mix(crema, vec3(0.45, 0.22, 0.09), glow * 0.45);
	crema *= 1.0 - 0.28 * smoothstep(0.75, 1.0, lr);
	vec3 foam = vec3(1.0, 0.965, 0.89) + brush * 0.035;
	foam -= vec3(0.10, 0.13, 0.17) * clamp(dot(grad, vec2(-0.5, -0.7)), 0.0, 1.0);
	foam *= 1.0 - 0.08 * smoothstep(0.8, 1.0, lr);
	vec3 drink = mix(crema, foam, smoothstep(0.35, 0.65, s.r));
	drink += vec3(0.10, 0.09, 0.07) * smoothstep(0.10, 0.0, abs(length(q + vec2(0.04, 0.03)) - 0.93)) * smoothstep(0.2, 0.9, -q.y - q.x * 0.7);
	col = mix(col, drink, smoothstep(level + aa, level - aa, r));
	col *= 1.0 - 0.22 * smoothstep(0.05, 0.0, abs(r - 1.02)) * step(1.0, r + 0.02);
	COLOR = vec4(col, smoothstep(1.13 + aa, 1.13 - aa, r));
}
