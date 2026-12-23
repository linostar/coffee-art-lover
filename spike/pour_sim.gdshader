shader_type canvas_item;
render_mode blend_disabled, unshaded;
// One step of the surface: "where did this point come from?". The cup surface is the unit disc.
// R = white foam, G = crema tone. Substeps are composed as maths, so there is one resample per frame.

uniform sampler2D prev : filter_linear, repeat_disable;
uniform bool init = false;
uniform float seed = 0.0;
uniform int steps = 0;
uniform vec2 from_pos;
uniform vec2 to_pos;
uniform float area = 0.0;      // surface milk added per substep (cup surface = PI)
uniform vec2 jet;              // forward push of the stream per substep
uniform float jet_radius = 0.2;
uniform vec2 drag;             // stir by the moving stream or the pen per substep
uniform float drag_radius = 0.1;
uniform float sharpen = 0.035; // undoes the resampling blur; only where the surface moves, else edges turn to stairs
uniform float lighten = 0.0;   // sinking milk makes the crema lighter near the stream

const float TEXEL = 1.0 / 512.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.5 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 3.0) * 0.2; }

// Divergence-free push with no flow through the cup wall: the curl of cross(push, r) * gauss * (1 - |p|^2).
vec2 push_flow(vec2 p, vec2 c, vec2 push, float radius) {
	vec2 r = p - c;
	float f = exp(-dot(r, r) / (2.0 * radius * radius));
	float cr = push.x * r.y - push.y * r.x;
	vec2 u = f * (push - cr * vec2(r.y, -r.x) / (radius * radius));
	return u * (1.0 - dot(p, p)) + cr * f * vec2(-2.0 * p.y, 2.0 * p.x);
}

// Catmull-Rom sampling (5 bilinear taps). Plain bilinear blurs the art away in a few seconds.
vec4 sample_sharp(vec2 uv) {
	vec2 pos = uv / TEXEL;
	vec2 tc = floor(pos - 0.5) + 0.5;
	vec2 f = pos - tc;
	vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
	vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
	vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
	vec2 w3 = f * f * (-0.5 + 0.5 * f);
	vec2 w12 = w1 + w2;
	vec2 t0 = (tc - 1.0) * TEXEL, t3 = (tc + 2.0) * TEXEL, t12 = (tc + w2 / w12) * TEXEL;
	vec4 sum = texture(prev, vec2(t12.x, t0.y)) * w12.x * w0.y
		+ texture(prev, vec2(t0.x, t12.y)) * w0.x * w12.y
		+ texture(prev, t12) * w12.x * w12.y
		+ texture(prev, vec2(t3.x, t12.y)) * w3.x * w12.y
		+ texture(prev, vec2(t12.x, t3.y)) * w12.x * w3.y;
	float total = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
	return clamp(sum / total, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (init) {
		vec2 warp = vec2(fbm(p * 3.0), fbm(p * 3.0 + 20.0));
		COLOR = vec4(0.0, fbm(p * 4.0 + warp * 3.0) * 0.7, 0.0, 1.0);
	} else {
		vec2 start = p;
		float fresh = 0.0;
		for (int i = steps - 1; i >= 0; i--) {
			vec2 c = mix(from_pos, to_pos, (float(i) + 0.5) / float(steps));
			p -= push_flow(p, c, jet, jet_radius) + push_flow(p, c, drag, drag_radius);
			vec2 r = p - c;
			float r2 = dot(r, r), hole = area / PI;
			if (r2 <= hole) { fresh = 1.0; break; }
			// A source in a closed disc: exact near the stream, plus its mirror image and an even squeeze.
			float m = dot(c, c);
			vec2 q = m * p - c;
			p = c + r * sqrt(1.0 - hole / r2) - 0.5 * hole * (m * q / (dot(q, q) + 1e-5) - p);
		}
		vec4 s = sample_sharp(p * 0.5 + 0.5);
		float moved = clamp(length(start - p) / (4.0 * TEXEL), 0.0, 1.0);
		s.r = clamp((s.r - 0.5) * (1.0 + sharpen * moved) + 0.5, 0.0, 1.0);
		vec2 d = start - to_pos;
		s.g = min(1.0, s.g + lighten * exp(-dot(d, d) / 0.12));
		COLOR = vec4(max(s.r, fresh), s.g, 0.0, 1.0);
	}
}
