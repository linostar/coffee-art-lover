shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The parts of the interface. theme.tres cuts them out (in pixels: these units x 1.5).
//   buttons 440x112: normal at y = 0, pressed at y = 120, disabled at y = 240
//   card 180x180 at (450, 0), focus ring 180x112 at (450, 190), round button 80x80 at (450, 310),
//   the same one pressed at (540, 310)
// BAKE ui 0 0 640 400 fine=0.8

vec3 enamel(vec3 low, vec3 mid, vec3 high, float d, float t, vec2 p) {
	vec3 col = ramp(low, mid, high, clamp(0.95 - 0.85 * t + 0.25 * (fbm(p * vec2(0.012, 0.07)) - 0.5), 0.0, 1.0));
	col = mix(col * 0.56, col, smoothstep(-0.5, -4.0, d));
	return col;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec4 c = vec4(TERRA, 0.0);
	float row = min(floor(s.y / 120.0), 2.0);
	vec2 p = vec2(s.x, s.y - row * 120.0);
	vec2 k = p + 1.7 * (vec2(noise(s * 0.035 + 9.0), noise(s * 0.035 + 50.0)) - 0.5) * 2.0;
	float d = box(k, vec2(6.0), vec2(434.0, 106.0), 20.0);
	float t = (p.y - 6.0) / 100.0;
	if (row == 0.0) {
		c.rgb = enamel(TERRA * 0.80, TERRA, TERRA * 1.14 + 0.02, d, t, p);
		c.rgb = mix(c.rgb, TERRA_LIGHT, 0.65 * smoothstep(1.8, 0.4, abs(d + 7.0)) * smoothstep(0.32, 0.08, t));
	} else if (row == 1.0) {
		c.rgb = enamel(TERRA * 0.66, TERRA * 0.55, TERRA * 0.42, d, t, p);
	} else {
		c.rgb = enamel(vec3(0.780, 0.640, 0.490), vec3(0.840, 0.715, 0.565), vec3(0.885, 0.775, 0.640), d, t, p);
	}
	c.a = cov(d) * step(s.x, 445.0);
	if (s.x > 445.0 && s.y < 185.0) {
		vec2 q = s + 2.0 * (vec2(noise(s * 0.035), noise(s * 0.035 + 50.0)) - 0.5) * 2.0;
		float card = box(q, vec2(457.0, 7.0), vec2(623.0, 173.0), 18.0);
		c.rgb = mix(PAPER, vec3(0.955, 0.875, 0.755), 0.45 * smoothstep(-16.0, 0.0, card));
		c.rgb = mix(vec3(0.56, 0.38, 0.26), c.rgb, smoothstep(-0.5, -3.0, card));
		c.a = cov(card);
	} else if (s.x > 445.0 && s.y < 305.0) {
		// Ink outside, paper inside, so that one of them shows on every ground.
		vec2 q = s + 1.4 * (vec2(noise(s * 0.05), noise(s * 0.05 + 50.0)) - 0.5) * 2.0;
		float ring = box(q, vec2(456.0, 196.0), vec2(624.0, 296.0), 27.0);
		c = vec4(INK, cov(max(ring, -ring - 4.6)));
		lay(c, PAPER, max(ring + 4.2, -ring - 7.2));
	} else if (s.x > 445.0) {
		float down = step(535.0, s.x);
		vec2 q = s - vec2(490.0 + 90.0 * down, 350.0);
		float disc = length(q + 1.2 * (vec2(noise(s * 0.06), noise(s * 0.06 + 50.0)) - 0.5)) - 33.0;
		vec3 tone = TERRA * mix(1.0, 0.56, down);
		c.rgb = enamel(tone * 0.78, tone, tone * 1.16, disc, 0.5 + q.y / 66.0, q);
		c.rgb = mix(c.rgb, TERRA_LIGHT, (1.0 - down) * 0.6 * smoothstep(1.8, 0.4, abs(disc + 5.0)) * smoothstep(-8.0, -24.0, q.y + q.x * 0.4));
		c.a = cov(disc);
	}
	COLOR = c;
}
