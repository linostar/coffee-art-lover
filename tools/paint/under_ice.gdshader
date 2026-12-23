shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `ice` station: the back of the glass, the oak ice box with its two shelves, a scoop. The ice, the grid,
// the ice line and the front of the glass are live.
// BAKE ice -160 -120 1600 960

const vec3 FROST = vec3(0.800, 0.900, 0.885);

// Small loose ice, for the scoop.
void chip(inout vec3 col, vec2 p, vec2 c, float r, float a) {
	vec2 q = turn(p, c, a);
	float d = box(q, vec2(-r), vec2(r, r * 0.8), r * 0.35);
	cast(col, box(p - c - vec2(4.0, 5.0), vec2(-r), vec2(r), r * 0.4), 7.0, 0.5);
	put(col, vec3(0.36, 0.52, 0.55), d);
	put(col, ramp(vec3(0.56, 0.73, 0.75), vec3(0.76, 0.88, 0.87), vec3(0.98, 1.0, 0.97), clamp(0.55 - 0.40 * (q.x + q.y) / r, 0.0, 1.0)), d + 2.2);
	put(col, vec3(1.0), seg(q, vec2(-r * 0.5, -r * 0.35), vec2(r * 0.05, -r * 0.45), 1.6));
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);

	// The glass stands on the table. Its walls and its light are live. Behind the ice it is calm and pale.
	cast(col, oval(p, vec2(372.0, 646.0), vec2(226.0, 24.0)), 26.0, 1.0);
	cast(col, box(p, vec2(186.0, 150.0), vec2(536.0, 640.0), 26.0), 34.0, 0.42);
	sunlit(col, 0.55 * smoothstep(1.0, 0.2, length((p - vec2(560.0, 668.0)) / vec2(120.0, 13.0))) * smoothstep(0.25, 0.6, noise(p * vec2(0.05, 0.2))));
	float inside = box(s, vec2(152.0, 108.0), vec2(504.0, 646.0), 24.0);
	vec3 back = mix(vec3(0.995, 0.965, 0.900), vec3(0.900, 0.955, 0.930), smoothstep(190.0, 620.0, p.y) * 0.85);
	back *= 0.97 + 0.06 * fbm(p * 0.012);
	back = mix(back, back * vec3(0.90, 0.91, 0.90), smoothstep(380.0, 510.0, p.x));
	col = mix(col, back, mix(0.82, 0.88, smoothstep(180.0, 480.0, p.y)) * cov(inside));
	// The thick floor of the glass, with caught light.
	float base = max(inside, 622.0 - s.y);
	vec3 gem = mix(vec3(0.50, 0.63, 0.62), vec3(0.95, 0.99, 0.94), smoothstep(0.35, 0.75, noise(p * vec2(0.035, 0.10)) + 0.22 * sin(p.x * 0.05)));
	gem = mix(gem, HONEY, 0.30 * smoothstep(120.0, 0.0, abs(p.x - 420.0)));
	put(col, gem, base);
	put(col, vec3(0.36, 0.48, 0.48), max(base, abs(p.y - 644.0) - 2.2));

	// The ice box: an oak frame with a dark enamel lining, two steel shelves, on the table.
	cast(col, box(p, vec2(560.0, 130.0), vec2(1282.0, 640.0), 22.0), 40.0, 0.9);
	cast(col, oval(p, vec2(920.0, 630.0), vec2(390.0, 22.0)), 22.0, 1.0);
	float frame = box(p, vec2(545.0, 106.0), vec2(1255.0, 626.0), 16.0);
	vec3 wood = mix(oak(p + vec2(0.0, 14.0), 52.0), oak(p.yx + vec2(0.0, 7.0), 900.0), step(abs(p.y - 345.0), 226.0)) * mix(1.16, 0.88, smoothstep(545.0, 1255.0, p.x));
	put(col, wood, frame);
	put(col, mix(OAK_LIGHT, HONEY, 0.45), max(frame, abs(p.y - 110.0) - 2.6));
	put(col, mix(OAK_LIGHT, HONEY, 0.35), max(frame, abs(p.x - 549.0) - 2.2));
	put(col, OAK_DARK * 0.9, max(frame, 621.0 - p.y));
	float hole = box(p, vec2(561.0, 121.0), vec2(1239.0, 574.0), 14.0);
	put(col, OAK_DARK * 0.75, hole - 4.0);
	vec3 lining = ramp(TEAL_DARK * 0.80, vec3(0.200, 0.352, 0.352), vec3(0.330, 0.520, 0.500), clamp(0.20 + 0.75 * smoothstep(620.0, 1240.0, p.x) - 0.15 * smoothstep(1100.0, 1240.0, p.x) + 0.30 * (fbm(p * 0.009) - 0.5), 0.0, 1.0));
	cast(lining, p.y - 121.0, 60.0, 0.55);
	cast(lining, p.x - 561.0, 46.0, 0.50);
	// Frost: it grows from the corners and on the back wall over each shelf.
	for (int i = 0; i < 2; i++) {
		float shelf = i == 0 ? 349.0 : 574.0;
		float up = (shelf - p.y) / 80.0;
		float grow = smoothstep(1.0, 0.0, up + 0.9 * (fbm(vec2(p.x * 0.022, 3.0 + float(i))) - 0.3)) * step(0.0, up);
		glaze(lining, FROST * 0.86, 0.42 * grow * (0.6 + 0.7 * noise(p * vec2(0.22, 0.10))));
	}
	float corner = length((vec2(1239.0, 121.0) - p) * vec2(1.0, 1.2));
	glaze(lining, FROST * 0.9, 0.40 * smoothstep(120.0, 10.0, corner + 90.0 * (fbm(p * 0.04) - 0.5)));
	put(col, lining, hole);
	// The shelves: steel, with a bright front edge.
	for (int i = 0; i < 2; i++) {
		float y = i == 0 ? 347.0 : 572.0;
		cast(col, max(hole, abs(p.y - y - 15.0) - 5.0), 14.0, i == 0 ? 0.7 : 0.0);
		put(col, steel((p.x - 561.0) / 678.0) * vec3(0.93, 0.98, 0.98), max(hole - 3.0, abs(p.y - y) - 6.0));
		put(col, vec3(0.99, 0.99, 0.95), max(hole, abs(p.y - y + 4.0) - 1.4));
	}
	// A steel scoop with chips of ice, on the table.
	cast(col, oval(p, vec2(634.0, 700.0), vec2(116.0, 11.0)), 14.0, 0.95);
	vec2 k = turn(p, vec2(652.0, 676.0), -0.10);
	float grip = limb(k, vec2(52.0, 4.0), vec2(118.0, 2.0), 8.0, 10.5);
	put(col, ramp(vec3(0.20, 0.09, 0.07), vec3(0.42, 0.20, 0.12), vec3(0.80, 0.48, 0.28), clamp(0.62 - (k.y - 3.0) / 20.0, 0.0, 1.0)), grip);
	float bowl = max(oval(k, vec2(-18.0, -6.0), vec2(74.0, 27.0)), -8.0 - k.y);
	for (int i = 0; i < 6; i++) chip(col, p, vec2(588.0 + float(i) * 18.0, 662.0 - 9.0 * sin(float(i) * 0.65)), 11.5 + 2.0 * hash(vec2(float(i), 4.0)), 0.5 * sin(float(i) * 2.3));
	put(col, steel(clamp((k.x + 92.0) / 148.0, 0.0, 1.0)) * 0.96, bowl);
	put(col, vec3(1.0, 0.98, 0.92), max(abs(k.y + 6.5) - 1.6, abs(k.x + 18.0) - 70.0));

	potted_plant(col, p, vec2(1400.0, 640.0));
	jar(col, p, vec2(-60.0, 640.0), vec2(46.0, 66.0), vec3(0.42, 0.22, 0.13), OAK, 0.7);
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
