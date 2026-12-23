shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `v60` station: the counter from above with the rim and the handle of the cone, and a sheet of paper
// with the side view: scale, handle of the cone, water tube. The coffee, the water, the cone in the side
// view, the server, the marks and all numbers are live.
// BAKE v60 -160 -120 1600 960

const vec2 BED = vec2(380.0, 370.0);

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);
	// The table from above. Behind it is a strip of the plaster wall, for the words.
	vec3 wood = oak(p + vec2(0.0, 26.0), 88.0) * mix(1.14, 0.84, smoothstep(-100.0, 1300.0, p.x));
	sunlit(wood, 0.42 * panes(p, vec2(-120.0, 90.0), vec2(330.0, 250.0), 0.55, 24.0));
	cast(wood, p.y - 92.0, 40.0, 0.55);
	put(col, wood, 86.0 - p.y);
	put(col, mix(OAK_LIGHT, HONEY, 0.35), max(86.0 - p.y, p.y - 91.0));

	// The cone: a teal ceramic rim and a handle. It is tall, so its shadow is long.
	cast(col, disk(p, BED + vec2(34.0, 42.0), 286.0), 56.0, 1.0);
	cast(col, disk(p, BED + vec2(12.0, 15.0), 290.0), 18.0, 0.8);
	vec2 h = turn(p, BED, 2.52);
	float loop_d = abs(box(h, vec2(262.0, -44.0), vec2(356.0, 44.0), 40.0)) - 13.0;
	cast(col, abs(box(turn(p - vec2(16.0, 20.0), BED, 2.52), vec2(262.0, -44.0), vec2(356.0, 44.0), 40.0)) - 12.0, 18.0, 0.9);
	put(col, lit(TEAL * 1.05, form(loop_d, 13.0)), loop_d);
	float rim = disk(p, BED, 292.0);
	vec2 way = normalize(p - BED);
	float sun = dot(way, vec2(-0.72, -0.69));
	float lip = abs(length(p - BED) - 284.0) / 8.5;
	put(col, ramp(TEAL_DARK, TEAL * 1.08, TEAL_LIGHT, clamp(0.50 + 0.42 * sun + 0.14 * (noise(way * 4.0 + 9.0) - 0.5), 0.0, 1.0)), rim);
	glaze(col, vec3(0.93, 1.0, 0.95), 0.85 * smoothstep(0.55, 0.15, lip) * smoothstep(0.35, 0.95, sun + 0.25 * (noise(p * 0.03) - 0.5)));
	glaze(col, TEAL_LIGHT, 0.45 * smoothstep(0.55, 0.15, lip) * smoothstep(0.75, 1.0, -sun));

	// A scoop with ground coffee, and beans.
	vec2 g = vec2(84.0, 676.0);
	cast(col, disk(p, g + vec2(9.0, 12.0), 44.0), 18.0, 0.9);
	float grip = limb(p, g + vec2(34.0, 12.0), g + vec2(158.0, 34.0), 8.0, 11.0);
	cast(col, limb(p, g + vec2(42.0, 24.0), g + vec2(164.0, 45.0), 8.0, 11.0), 12.0, 0.8);
	put(col, lit(vec3(0.42, 0.20, 0.12), form(grip, 10.0)), grip);
	put(col, steel(clamp(0.5 + (p.x - g.x) / 90.0, 0.0, 1.0)), disk(p, g, 44.0));
	put(col, STEEL_DARK * 0.9, disk(p, g, 38.0));
	float heap = disk(p, g + vec2(1.0, 1.0), 35.0);
	put(col, ramp(vec3(0.20, 0.10, 0.06), vec3(0.42, 0.25, 0.15), vec3(0.66, 0.45, 0.28), clamp(form(heap, 34.0) + 0.6 * (noise(p * 0.55) - 0.5), 0.0, 1.0)), heap);
	bean(col, p, vec2(30.0, 606.0), 12.0, 0.6, vec3(0.42, 0.22, 0.13));
	bean(col, p, vec2(56.0, 590.0), 12.0, 2.3, vec3(0.47, 0.25, 0.14));
	bean(col, p, vec2(24.0, 214.0), 12.0, 1.4, vec3(0.42, 0.22, 0.13));

	// Outside the 16:9 stage: a cup on its saucer.
	vec2 u = vec2(1366.0, 250.0);
	cast(col, disk(p, u + vec2(12.0, 16.0), 84.0), 24.0, 0.9);
	float saucer = disk(p, u, 84.0);
	put(col, lit(vec3(0.800, 0.470, 0.320), form(saucer, 26.0)), saucer);
	cast(col, disk(p, u + vec2(10.0, 13.0), 52.0), 16.0, 0.8);
	put(col, lit(vec3(0.93, 0.87, 0.78), 0.8), seg(p, u + vec2(44.0, 24.0), u + vec2(72.0, 40.0), 7.0));
	put(col, lit(vec3(0.955, 0.895, 0.800), clamp(0.55 - dot(p - u, vec2(0.7)) / 90.0, 0.0, 1.0)), disk(p, u, 54.0));
	put(col, lit(vec3(0.90, 0.82, 0.72), clamp(0.5 + dot(p - u, vec2(0.7)) / 90.0, 0.0, 1.0)), disk(p, u, 47.0));

	// The side view, painted on a sheet that lies on the counter.
	sheet(col, s, wob(s, 3.4), vec2(692.0, 98.0), vec2(1260.0, 704.0));
	// The handle of the cone.
	float side_grip = max(abs(oval(p, vec2(772.0, 250.0), vec2(48.0, 46.0))) - 8.0, p.x - 800.0);
	cast(col, side_grip + 2.0, 9.0, 0.25);
	put(col, lit(TEAL * 1.05, form(side_grip, 9.0)), side_grip);
	// The scale, as in the other stations. A soft wash of colour is its table.
	float wash = oval(p, vec2(866.0, 664.0), vec2(178.0, 24.0)) + 16.0 * (fbm(p * 0.03) - 0.5);
	glaze(col, OAK_LIGHT, 0.55 * smoothstep(3.0, -6.0, wash));
	cast(col, oval(p, vec2(874.0, 664.0), vec2(164.0, 13.0)), 14.0, 0.9);
	put(col, ramp(vec3(0.11, 0.07, 0.07), vec3(0.215, 0.16, 0.15), vec3(0.43, 0.34, 0.29), clamp(0.72 - 0.5 * (p.x - 705.0) / 310.0 - 0.35 * (p.y - 572.0) / 92.0, 0.0, 1.0)), box(p, vec2(708.0, 570.0), vec2(1012.0, 664.0), 16.0));
	put(col, vec3(0.115, 0.075, 0.07), box(p, vec2(720.0, 583.0), vec2(1000.0, 655.0), 10.0));
	cast(col, box(p, vec2(706.0, 568.0), vec2(1016.0, 578.0), 6.0), 8.0, 0.7);
	put(col, steel((p.x - 700.0) / 320.0), box(p, vec2(700.0, 560.0), vec2(1020.0, 575.0), 7.0));
	put(col, vec3(1.0, 0.98, 0.92), max(abs(p.y - 563.5) - 1.4, abs(p.x - 820.0) - 100.0));
	// The tube for the poured water: glass on an oak board. Its inside is live.
	cast(col, box(p, vec2(1112.0, 118.0), vec2(1171.0, 564.0), 14.0), 8.0, 0.35);
	put(col, oak(p.yx * vec2(1.0, 1.0) + vec2(0.0, 40.0), 900.0) * 1.12, box(p, vec2(1108.0, 106.0), vec2(1172.0, 560.0), 14.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.45), max(box(p, vec2(1108.0, 106.0), vec2(1172.0, 560.0), 14.0), abs(p.x - 1111.0) - 1.6));
	put(col, OAK_DARK, box(p, vec2(1117.0, 115.0), vec2(1163.0, 551.0), 20.0));
	put(col, vec3(0.955, 0.925, 0.850) * (0.97 + 0.05 * fbm(p * 0.05)), box(s, vec2(1120.0, 118.0), vec2(1160.0, 548.0), 18.0));

	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
