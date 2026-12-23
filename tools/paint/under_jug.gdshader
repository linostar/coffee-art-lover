shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The jugs of the `build` station, around the centre of the jug: the foot is at y = 75 and the liquid
// leaves at BuildStation.LIQUIDS[...]["lip"]. Transparent ground.
uniform int kind = 0;
// BAKE jug_water -110 -100 220 190 fine=0.62 kind=0
// BAKE jug_milk -110 -100 220 190 fine=0.62 kind=1
// BAKE jug_espresso -110 -100 220 190 fine=0.62 kind=2

const vec3 WALNUT = vec3(0.420, 0.200, 0.120);

float ring(vec2 p, vec2 c, vec2 r, float w) { return abs(oval(p, c, r)) - w; }
void veil(inout vec4 c, vec3 paint, float a) {
	float all = a + c.a * (1.0 - a);
	c.rgb = mix(c.rgb, paint, a / max(all, 0.0001)); c.a = all;
}
vec4 kettle(vec2 p) {
	vec4 c = vec4(TEAL, 0.0);
	// The gooseneck, from low on the body up to the lip.
	float neck = 1e6;
	vec2 last = vec2(-34.0, 50.0);
	for (int i = 1; i <= 14; i++) {
		float t = float(i) / 14.0; float u = 1.0 - t;
		vec2 next = u * u * u * vec2(-34.0, 50.0) + 3.0 * u * u * t * vec2(-88.0, 38.0) + 3.0 * u * t * t * vec2(-46.0, -30.0) + t * t * t * vec2(-82.0, -50.0);
		neck = min(neck, limb(p, last, next, mix(11.5, 5.0, float(i - 1) / 14.0), mix(11.5, 5.0, t)));
		last = next;
	}
	lay(c, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, form(neck, 8.0)), neck);
	// The handle: walnut on two steel arms.
	float arm = max(ring(p, vec2(46.0, 4.0), vec2(43.0, 45.0), 4.5), 40.0 - p.x);
	lay(c, ramp(STEEL_DARK, STEEL, STEEL_LIGHT, form(arm, 5.0)), arm);
	float grip = max(ring(p, vec2(46.0, 4.0), vec2(43.0, 45.0), 8.0), 64.0 - p.x);
	lay(c, lit(WALNUT, form(grip, 9.0)), grip);
	// The body: a cone of enamel, with a foot and a lid of steel.
	float t = clamp((p.y + 38.0) / 113.0, 0.0, 1.0);
	float x = p.x / mix(40.0, 58.0, t);
	float body = taper(p, vec2(0.0, -40.0), 115.0, 40.0, 58.0, 9.0);
	lay(c, ramp(TEAL_DARK * 0.85, TEAL, TEAL_LIGHT, tube(x) + 0.08 * (noise(p * 0.09) - 0.5) - 0.14 * smoothstep(0.75, 1.0, t)), body);
	veil(c, vec3(0.93, 1.0, 0.95), 0.80 * cov(limb(p, vec2(-21.0, -22.0), vec2(-32.0, 42.0), 3.4, 4.6)));
	lay(c, steel(0.5 + 0.5 * x) * 0.95, max(body, 68.0 - p.y));
	float lid = max(oval(p, vec2(0.0, -39.0), vec2(43.0, 11.0)), p.y + 35.0);
	lay(c, ramp(TEAL_DARK, TEAL * 0.95, TEAL_LIGHT, tube(p.x / 43.0) + 0.05), lid);
	lay(c, steel(0.5 + 0.5 * p.x / 43.0), box(p, vec2(-43.0, -39.0), vec2(43.0, -33.5), 2.6));
	float knob = disk(p, vec2(0.0, -57.0), 9.5);
	lay(c, steel(0.5), box(p, vec2(-4.0, -51.0), vec2(4.0, -46.0), 1.0));
	lay(c, lit(WALNUT, form(knob, 9.0)), knob);
	return c;
}
vec4 milk_jug(vec2 p) {
	vec4 c = vec4(STEEL, 0.0);
	float handle = max(ring(p, vec2(44.0, 0.0), vec2(42.0, 42.0), 6.0), 38.0 - p.x);
	lay(c, ramp(STEEL_DARK, STEEL, STEEL_LIGHT, form(handle, 7.0)), handle);
	// The milk at the brim, behind the front wall.
	lay(c, STEEL_DARK * 1.05, oval(p, vec2(-4.0, -60.0), vec2(50.0, 10.0)));
	lay(c, vec3(1.0, 0.972, 0.905), oval(p, vec2(-7.0, -58.0), vec2(43.0, 7.0)));
	// The body, with a belly and a beak.
	float t = clamp((p.y + 62.0) / 137.0, 0.0, 1.0);
	float wide = mix(47.0, 58.0, smoothstep(0.0, 0.9, t)) - 4.0 * smoothstep(0.92, 1.0, t);
	float rim = -57.0 - 9.0 * smoothstep(-30.0, -64.0, p.x) + 7.0 * sqrt(max(1.0 - pow(p.x / 50.0, 2.0), 0.0));
	float body = max(box(p, vec2(-wide, -90.0), vec2(wide, 75.0), 12.0), rim - p.y);
	float beak = max(limb(p, vec2(-34.0, -30.0), vec2(-61.0, -61.0), 13.0, 5.0), rim - p.y);
	body = smin(body, beak, 6.0);
	float x = p.x / wide;
	vec3 metal = ramp(STEEL_DARK * 1.35, STEEL * 1.10, STEEL_LIGHT, clamp(tube(x) + 0.20 + 0.12 * cos(x * 8.0 + 0.8) - 0.12 * t, 0.0, 1.0));
	// The warm room in the metal.
	metal = mix(metal, vec3(0.78, 0.52, 0.34), 0.38 * smoothstep(0.55, 0.95, t) * smoothstep(-0.2, 0.6, x));
	metal = mix(metal, vec3(0.42, 0.52, 0.48), 0.28 * smoothstep(0.25, 0.0, abs(x - 0.45)));
	lay(c, metal, body);
	veil(c, vec3(1.0, 0.985, 0.93), 0.92 * cov(limb(p, vec2(-24.0, -40.0), vec2(-34.0, 48.0), 3.0, 5.0)));
	veil(c, vec3(1.0, 0.985, 0.93), 0.90 * cov(max(abs(p.y - rim - 1.5) - 1.6, abs(p.x + 6.0) - 52.0)));
	veil(c, STEEL_DARK * 0.8, 0.8 * cov(max(body, 71.5 - p.y)));
	// The sign of milk: a drop on a paper label.
	float label = disk(p, vec2(8.0, 18.0), 25.0);
	lay(c, vec3(0.62, 0.47, 0.35), disk(p, vec2(9.0, 19.5), 25.5));
	lay(c, PAPER, label);
	float drop = smin(disk(p, vec2(8.0, 23.0), 9.0), limb(p, vec2(8.0, 18.0), vec2(8.0, 3.0), 6.0, 0.5), 4.0);
	lay(c, TEAL, drop);
	return c;
}
vec4 shot_glass(vec2 p) {
	vec4 c = vec4(vec3(0.55, 0.63, 0.59), 0.0);
	float handle = max(ring(p, vec2(37.0, 22.0), vec2(28.0, 27.0), 4.6), 33.0 - p.x);
	veil(c, mix(vec3(0.42, 0.52, 0.50), vec3(0.97, 1.0, 0.95), smoothstep(0.35, 0.95, form(handle, 5.0))), 0.90 * cov(handle));
	float t = clamp((p.y + 28.0) / 103.0, 0.0, 1.0);
	float wide = mix(41.0, 34.0, t);
	float x = p.x / wide;
	float curve = sqrt(max(1.0 - x * x, 0.0));
	float body = max(abs(p.x) - wide, max(-24.0 - 4.0 * curve - p.y, p.y - 71.0 - 4.0 * curve));
	float beak = max(limb(p, vec2(-30.0, -10.0), vec2(-46.0, -25.0), 8.0, 2.5), -27.0 - p.y);
	body = min(body, beak);
	veil(c, vec3(0.80, 0.86, 0.80), 0.42 * cov(body));
	// The espresso with its crema.
	float drink = max(max(abs(p.x) - wide + 5.0, 0.0 - p.y), p.y - 62.0 - 4.0 * curve);
	vec3 coffee = COFFEE * 0.95 + vec3(0.30, 0.11, 0.035) * (0.6 * smoothstep(-0.45, -0.9, x) + 0.4 * smoothstep(0.55, 0.9, x));
	coffee += vec3(0.24, 0.08, 0.02) * smoothstep(40.0, 64.0, p.y);
	lay(c, coffee, drink);
	vec3 foam = mix(vec3(0.62, 0.34, 0.12), vec3(0.95, 0.70, 0.34), clamp(0.75 - 0.4 * x + 0.8 * (noise(p * 0.22) - 0.5), 0.0, 1.0));
	lay(c, foam, max(drink, p.y - 14.0 - 4.0 * noise(p * 0.12)));
	lay(c, vec3(0.96, 0.76, 0.43), max(oval(p, vec2(0.0, 0.0), vec2(wide - 5.0, 5.0)), 0.0));
	// Thick floor, walls, rim, light.
	veil(c, mix(vec3(0.55, 0.63, 0.59), vec3(1.0, 0.95, 0.80), smoothstep(0.35, 0.75, noise(p * 0.12) + 0.25 * sin(p.x * 0.2))), 0.92 * cov(max(body, 65.0 - p.y + 3.0 * curve)));
	veil(c, p.x < 0.0 ? mix(vec3(0.40, 0.50, 0.47), vec3(0.97, 0.99, 0.93), smoothstep(-0.92, -0.97, x)) : vec3(0.40, 0.50, 0.47), 0.90 * cov(max(abs(abs(p.x) - wide + 2.2) - 2.2, max(-26.0 - p.y, p.y - 70.0))));
	veil(c, mix(vec3(0.45, 0.54, 0.51), vec3(1.0, 0.99, 0.93), smoothstep(0.5, -0.6, x)), 0.95 * cov(max(abs(oval(p, vec2(-2.0, -25.0), vec2(42.0, 6.0))) - 1.5, 0.0)));
	veil(c, vec3(1.0, 0.98, 0.92), 0.65 * cov(limb(p, vec2(-25.0, -12.0), vec2(-22.0, 50.0), 2.4, 2.0)));
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 0.9);
	if (kind == 0) { COLOR = kettle(p); }
	else if (kind == 1) { COLOR = milk_jug(p); }
	else { COLOR = shot_glass(p); }
}
