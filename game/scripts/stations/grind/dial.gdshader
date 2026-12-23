shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The dial of `grind`: a walnut ring that turns, and the ground coffee behind its window. The light
// does not turn with it. The station sets `turn` and `grain` from its rules. Two texture reads.
uniform float half_size = 176.0; // half the side of the quad, in stage units
uniform float radius = 168.0;
uniform float window = 104.0;
uniform float turn = 0.0;        // radians
uniform float grain = 12.0;      // size of a piece of coffee, in stage units

const vec2 SUN = vec2(-0.78, -0.62);

float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 tones(vec3 dark, vec3 mid, vec3 bright, float t) { return t < 0.5 ? mix(dark, mid, t * 2.0) : mix(mid, bright, min(t * 2.0 - 1.0, 1.0)); }

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	vec2 out_ = p / max(r, 0.001);
	float angle = atan(p.y, p.x) - turn;
	vec2 wood_at = vec2(cos(angle), sin(angle)) * r;
	vec4 b = texture(brush, wood_at / vec2(210.0, 120.0));
	vec4 still = texture(brush, p / 170.0);
	float wobble = (still.g - 0.5) * 2.4;
	float sun = dot(out_, SUN);
	vec4 c = vec4(0.0);

	// The knurled edge, then the broad rounded ring.
	float tooth = sin(angle * 36.0);
	float edge = radius - 2.0 + 1.6 * tooth + wobble * 0.5;
	float t = 0.46 + 0.42 * sun * smoothstep(118.0, 160.0, r) - 0.34 * sun * smoothstep(134.0, 114.0, r);
	t += 0.10 * dot(p, SUN) / radius + 0.34 * (b.r - 0.5);
	vec3 wood = tones(vec3(0.190, 0.085, 0.065), vec3(0.455, 0.215, 0.125), vec3(0.840, 0.530, 0.330), clamp(t, 0.0, 1.0));
	float groove = smoothstep(-0.2, -0.85, tooth) * smoothstep(146.0, 151.0, r + wobble);
	wood = mix(wood, vec3(0.155, 0.065, 0.055), 0.80 * groove);
	wood = mix(wood, vec3(0.96, 0.70, 0.46), 0.40 * smoothstep(0.35, 0.9, tooth) * smoothstep(149.0, 154.0, r) * smoothstep(-0.1, 0.8, sun));
	wood *= 1.0 - 0.40 * smoothstep(3.0, 0.5, abs(r - 147.5 + wobble * 0.4));
	over(c, wood, cov(r - edge));

	// The brass frame of the window.
	vec3 brass = tones(vec3(0.34, 0.19, 0.10), vec3(0.76, 0.54, 0.26), vec3(1.0, 0.90, 0.62), clamp(0.50 + 0.46 * sun * (r > window + 5.5 ? 1.0 : -1.0) + 0.25 * (still.r - 0.5), 0.0, 1.0));
	over(c, vec3(0.13, 0.055, 0.045), 0.65 * smoothstep(window + 19.0, window + 9.0, r + 3.0 * sun));
	over(c, brass, cov(r - window - 10.0 + wobble * 0.3));

	// The ground coffee: broken pieces. They grow and shrink with the setting.
	if (r < window + 2.0) {
		vec2 q = p / grain + 40.0;
		vec2 cell = floor(q);
		float near = 9.0; float next = 9.0; vec2 piece = vec2(0.0); vec2 arm = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 at = cell + vec2(float(x), float(y));
				vec2 d = at + 0.5 + 0.80 * (vec2(hash(at), hash(at + 17.3)) - 0.5) - q;
				float far = dot(d, d);
				if (far < near) { next = near; near = far; piece = at; arm = d; } else if (far < next) { next = far; }
			}
		}
		float gap = sqrt(next) - sqrt(near);
		float tone = hash(piece + 5.1);
		float light = -0.06 + 0.85 * tone * tone + 0.80 * dot(-arm, SUN) + 0.16 + 0.30 * (still.r - 0.5);
		vec3 coffee = tones(vec3(0.130, 0.058, 0.040), vec3(0.360, 0.190, 0.108), vec3(0.800, 0.540, 0.340), clamp(light, 0.0, 1.0));
		coffee = mix(vec3(0.085, 0.036, 0.028), coffee, smoothstep(0.0, 1.0, (gap - 0.04 - 0.30 * hash(piece + 9.7)) * grain / 2.0));
		// The frame gives a shadow, and the glass has one brushed light.
		coffee *= mix(0.30, 1.0, smoothstep(2.0, 30.0, window - length(p + SUN * 11.0)));
		coffee *= 0.86 + 0.22 * sun * r / window;
		float glint = cov(abs(r - window + 15.0 + wobble) - 4.0) * smoothstep(0.78, 0.97, sun);
		coffee = mix(coffee, vec3(1.0, 0.96, 0.88), glint * (0.30 + 0.45 * still.r));
		over(c, coffee, cov(r - window));
	}
	COLOR = c;
}
