shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The recipe book: an old notebook on the oak table, seen from above. The buttons of recipe_book.tscn lie on the inside of
// its teal cover (x 14 to 276), the text on its page (x 290 to 1246). Nothing stands on the page.
// BAKE book -160 -120 1600 960

const vec3 GOLD = vec3(0.830, 0.630, 0.330);

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec2 e = wob(s, 3.0);
	vec3 col = oak(p, 58.0) * mix(1.12, 0.84, smoothstep(0.0, 1400.0, p.x));
	sunlit(col, 0.42 * panes(p, vec2(-150.0, -110.0), vec2(330.0, 330.0), 0.5, 20.0));

	// Beside the book, for wide phones and tablets: a latte, beans, a pencil.
	vec2 m = vec2(-76.0, 214.0);
	cast(col, disk(p, m + vec2(16.0, 22.0), 66.0), 22.0, 0.9);
	put(col, lit(vec3(0.800, 0.470, 0.320), 0.60 - (p.x - m.x + p.y - m.y) / 260.0), disk(p, m, 70.0));
	put(col, lit(vec3(0.800, 0.470, 0.320), 0.30 + (p.x - m.x + p.y - m.y) / 260.0), disk(p, m, 58.0));
	put(col, vec3(0.955, 0.895, 0.800) * 0.96, limb(p, m + vec2(30.0, 34.0), m + vec2(47.0, 53.0), 7.0, 7.0));
	put(col, lit(vec3(0.955, 0.895, 0.800), 0.72 - (p.x - m.x + p.y - m.y) / 200.0), disk(p, m, 47.0));
	put(col, vec3(0.42, 0.22, 0.12), disk(p, m, 41.0));
	put(col, vec3(0.70, 0.44, 0.25), disk(p, m, 38.0));
	vec2 h = (p - m) / 25.0; float hx = abs(h.x);
	put(col, vec3(1.0, 0.955, 0.87), (length(vec2(hx, -h.y - 0.62 * sqrt(hx + 0.0004) + 0.16)) - 0.78) * 24.0);
	bean(col, p, vec2(-60.0, 372.0), 15.0, 0.5, vec3(0.42, 0.22, 0.12));
	bean(col, p, vec2(-102.0, 398.0), 14.0, 2.0, vec3(0.38, 0.19, 0.11));
	bean(col, p, vec2(-52.0, 424.0), 14.0, 1.2, vec3(0.45, 0.24, 0.13));
	bean(col, p, vec2(1340.0, 566.0), 15.0, 2.4, vec3(0.42, 0.22, 0.12));
	bean(col, p, vec2(1384.0, 590.0), 14.0, 0.7, vec3(0.38, 0.19, 0.11));
	vec2 t = turn(p, vec2(1346.0, 300.0), 1.42);
	cast(col, box(turn(p, vec2(1356.0, 312.0), 1.42), vec2(-130.0, -8.0), vec2(150.0, 8.0), 4.0), 10.0, 0.8);
	put(col, lit(vec3(0.86, 0.70, 0.50), 0.6), max(abs(t.y) - 8.5 * smoothstep(-160.0, -126.0, t.x), abs(t.x + 143.0) - 17.0));
	put(col, INK, max(abs(t.y) - 8.5 * smoothstep(-160.0, -126.0, t.x), abs(t.x + 156.0) - 5.0));
	put(col, lit(TEAL, 0.62 - t.y / 14.0), box(t, vec2(-128.0, -8.5), vec2(116.0, 8.5), 1.5));
	put(col, GOLD, box(t, vec2(114.0, -8.5), vec2(130.0, 8.5), 1.5));
	put(col, TERRA_LIGHT, box(t, vec2(130.0, -8.0), vec2(148.0, 8.0), 5.0));

	// The cover: teal cloth, worn at its edge, with a gold line and gold corners.
	float cover = box(e, vec2(5.0, 5.0), vec2(1275.0, 715.0), 20.0);
	cast(col, box(e, vec2(18.0, 24.0), vec2(1292.0, 734.0), 22.0), 26.0, 0.95);
	vec3 cloth = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.44 - 0.10 * p.x / 300.0 - 0.10 * p.y / 720.0 + 0.30 * (fbm(p * vec2(0.03, 0.012)) - 0.5), 0.0, 1.0));
	cloth = mix(cloth, TEAL_LIGHT * 0.9, 0.55 * smoothstep(-7.0, -1.0, cover) * smoothstep(0.35, 0.65, noise(p * 0.035)) * step(p.x + p.y, 900.0));
	put(col, TEAL_DARK * 0.55, box(e, vec2(6.0, 8.0), vec2(1279.0, 720.0), 20.0));
	put(col, cloth, cover);
	put(col, GOLD, max(abs(box(p, vec2(20.0, 20.0), vec2(1262.0, 700.0), 13.0)) - 1.5, p.x - 276.0));
	for (int k = 0; k < 2; k++) {
		vec2 c = vec2(p.x - 5.0, k == 0 ? p.y - 5.0 : 715.0 - p.y);
		float corner = max(c.x + c.y - 48.0, cover);
		cast(col, max(c.x + c.y - 50.0, cover), 6.0, 0.6);
		put(col, ramp(GOLD * 0.5, GOLD, vec3(1.0, 0.92, 0.68), clamp(0.85 - (c.x + (k == 0 ? c.y : 48.0 - c.y)) / 80.0, 0.0, 1.0)), corner);
		put(col, GOLD * 0.45, disk(c, vec2(15.0, 15.0), 3.0));
	}

	// The pages: the edges of many, then the open one. The binding is at its left.
	cast(col, box(e, vec2(292.0, 22.0), vec2(1264.0, 712.0), 8.0), 13.0, 0.8);
	vec3 many = mix(vec3(0.93, 0.83, 0.68), vec3(0.70, 0.53, 0.38), step(0.52, fract(max(p.x - 1246.0, p.y - 694.0) / 4.0)));
	put(col, many, box(e, vec2(284.0, 16.0), vec2(1261.0, 708.0), 7.0));
	float page = box(e, vec2(284.0, 14.0), vec2(1249.0, 697.0), 8.0);
	vec3 paper = PAPER * (0.985 + 0.03 * fbm(s * 0.02));
	paper = mix(paper, vec3(0.945, 0.850, 0.705), 0.70 * smoothstep(70.0, 0.0, -page) * (0.35 + 0.9 * fbm(s * 0.013)));
	// The page bends down into the binding.
	paper *= mix(vec3(0.70, 0.56, 0.48), vec3(1.0), smoothstep(-6.0, 34.0, p.x - 284.0));
	put(col, vec3(0.74, 0.56, 0.41), box(e, vec2(284.0, 14.0), vec2(1251.0, 699.5), 8.0));
	put(col, paper, page);
	// Thread of the binding.
	for (int k = 0; k < 6; k++) {
		float y = 74.0 + float(k) * 114.0;
		cast(col, seg(p, vec2(272.0, y + 4.0), vec2(299.0, y + 4.0), 3.0), 5.0, 0.7);
		put(col, lit(vec3(0.93, 0.80, 0.58), 0.65 - (p.y - y) / 9.0), seg(p, vec2(271.0, y), vec2(297.0, y), 3.0));
	}
	// A ribbon between the pages.
	float ribbon = max(abs(p.x - 1196.0 - 3.0 * sin(p.y * 0.05)) - 12.0, max(690.0 - p.y, p.y - 764.0 + 0.9 * abs(p.x - 1196.0)));
	cast(col, max(abs(p.x - 1203.0) - 12.0, max(698.0 - p.y, p.y - 764.0)), 8.0, 0.7);
	put(col, ramp(TERRA * 0.7, TERRA_LIGHT * 0.92, vec3(0.95, 0.66, 0.46), clamp(0.7 - (p.x - 1184.0) / 34.0, 0.0, 1.0)), ribbon);
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
