shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The gooseneck kettle of `v60` from above. The hand is at (0, 0), the end of the neck at (0, -66), as in
// V60Station._draw_kettle(). Transparent ground.
// BAKE kettle_top -70 -84 190 190 fine=0.62

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 0.9);
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.0);
	// The shadow on the coffee.
	c.a = 0.42 * smoothstep(58.0, 34.0, length(p - vec2(12.0, 14.0)));
	// The walnut handle, away from the neck.
	float grip = limb(p, vec2(24.0, 26.0), vec2(74.0, 74.0), 9.5, 12.5);
	lay(c, steel(0.3), limb(p, vec2(20.0, 20.0), vec2(38.0, 40.0), 8.0, 9.0));
	lay(c, lit(vec3(0.42, 0.20, 0.12), form(max(grip, 48.0 - p.x - p.y), 11.0)), max(grip, 60.0 - p.x - p.y));
	// The body, its steel ring and the lid.
	float body = disk(p, vec2(0.0), 43.0);
	lay(c, lit(TEAL, form(body, 16.0)), body);
	// The neck goes up in a bow.
	float neck = 1e6;
	vec2 last = vec2(6.0, -18.0);
	for (int i = 1; i <= 12; i++) {
		float t = float(i) / 12.0; float u = 1.0 - t;
		vec2 next = u * u * u * vec2(6.0, -18.0) + 3.0 * u * u * t * vec2(36.0, -34.0) + 3.0 * u * t * t * vec2(28.0, -46.0) + t * t * t * vec2(0.0, -64.0);
		neck = min(neck, limb(p, last, next, mix(11.0, 6.0, float(i - 1) / 12.0), mix(11.0, 6.0, t)));
		last = next;
	}
	lay(c, TEAL_DARK * 0.75, neck - 2.0);
	lay(c, ramp(TEAL_DARK, TEAL * 1.1, TEAL_LIGHT, form(neck, 8.0)), neck);
	float ring = disk(p, vec2(-1.0, 1.0), 31.0);
	lay(c, steel(0.5 + 0.5 * (p.x + p.y) / 44.0), ring);
	float lid = disk(p, vec2(-1.0, 1.0), 27.0);
	lay(c, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.55 - (p.x + p.y) / 74.0, 0.0, 1.0)), lid);
	float knob = disk(p, vec2(-1.0, 1.0), 10.0);
	shade(c.rgb, 0.7 * smoothstep(17.0, 8.0, length(p - vec2(4.0, 7.0))));
	lay(c, lit(vec3(0.42, 0.20, 0.12), form(knob, 10.0)), knob);
	COLOR = c;
}
