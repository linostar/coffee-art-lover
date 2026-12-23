shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The page "Please rotate your phone": an upright picture, for a stage of 1280 units in width. A tablet
// sees only its middle (y -140 to 860). The words are live, at y 600 to 860.
// BAKE rotate 0 -1040 1280 2800 scale=0.6

const vec2 MID = vec2(640.0, 230.0);

void arrow(inout vec3 col, vec2 p, float from, float to) {
	vec2 q = p - MID; float a = atan(q.y, q.x); float r = length(q);
	float t = clamp((a - from) / (to - from), 0.0, 1.0);
	vec2 near = MID + 352.0 * vec2(cos(mix(from, to, t)), sin(mix(from, to, t)));
	float d = length(p - near) - mix(6.0, 14.0, t);
	vec2 tip = MID + 352.0 * vec2(cos(to), sin(to)); vec2 way = vec2(-sin(to), cos(to)); vec2 out_way = vec2(cos(to), sin(to));
	vec2 k = vec2(dot(p - tip, out_way), dot(p - tip, way));
	d = min(d, max(max(-k.y - 6.0, abs(k.x) * 1.05 + k.y - 46.0) * 0.72, -100.0));
	put(col, TERRA * (0.94 + 0.2 * fbm(p * 0.03)), d);
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 3.0);
	vec3 col = room(p - vec2(0.0, 474.0));
	// A lamp and a shelf over the middle, for a tall phone.
	col += HONEY * 0.12 * smoothstep(420.0, 0.0, length(p - vec2(930.0, -520.0)));
	put(col, INK, seg(p, vec2(930.0, -1100.0), vec2(930.0, -690.0), 4.0));
	put(col, vec3(1.0, 0.93, 0.70), oval(p, vec2(930.0, -566.0), vec2(48.0, 28.0)));
	put(col, ramp(TERRA * 0.55, TERRA, TERRA_LIGHT, tube((p.x - 930.0) / 130.0)), taper(p, vec2(930.0, -690.0), 124.0, 34.0, 136.0, 16.0));
	put(col, HONEY, max(abs(p.y + 569.0) - 5.0, abs(p.x - 930.0) - 128.0));
	cast(col, box(p, vec2(90.0, -332.0), vec2(720.0, -270.0), 6.0), 40.0, 0.6);
	jar(col, p, vec2(186.0, -344.0), vec2(62.0, 84.0), vec3(0.36, 0.19, 0.11), OAK, 0.72);
	jar(col, p, vec2(346.0, -344.0), vec2(58.0, 68.0), vec3(0.60, 0.37, 0.20), OAK, 0.78);
	cup(col, p, vec2(500.0, -412.0), 60.0, TERRA_LIGHT);
	cup(col, p, vec2(500.0, -470.0), 60.0, vec3(0.93, 0.87, 0.76));
	put(col, ramp(OAK_DARK, OAK, OAK_LIGHT, 0.45 + 0.4 * fbm(p * vec2(0.012, 0.2))), box(p, vec2(70.0, -346.0), vec2(700.0, -312.0), 5.0));
	put(col, mix(OAK_LIGHT, HONEY, 0.35), box(p, vec2(70.0, -346.0), vec2(700.0, -338.0), 4.0));

	// The phone as it is now, only a shape, and as it must be.
	float now = box(p, MID - vec2(148.0, 292.0), MID + vec2(148.0, 292.0), 44.0);
	col = mix(col, vec3(0.66, 0.47, 0.35), 0.38 * cov(now));
	put(col, vec3(0.52, 0.33, 0.24), abs(now + 6.0) - 5.0);
	arrow(col, p, -1.16, -0.10);
	arrow(col, p, -1.16 + 3.1416, -0.10 + 3.1416);
	float body = box(p, MID - vec2(292.0, 148.0), MID + vec2(292.0, 148.0), 44.0);
	cast(col, box(p, MID - vec2(270.0, 118.0), MID + vec2(318.0, 184.0), 46.0), 34.0, 0.85);
	put(col, lit(vec3(0.29, 0.16, 0.11), 0.52 - (p.x + p.y - 870.0) / 900.0), body);
	float glass = box(p, MID - vec2(262.0, 126.0), MID + vec2(262.0, 126.0), 24.0);
	vec3 shop = mix(vec3(0.985, 0.915, 0.780), WALL * 0.96, smoothstep(340.0, 900.0, p.x));
	sunlit(shop, 0.45 * panes(p, vec2(420.0, 110.0), vec2(90.0, 90.0), 0.4, 12.0));
	put(shop, oak(p, 26.0) * 1.08, MID.y + 62.0 - p.y);
	put(shop, mix(OAK_LIGHT, HONEY, 0.35), abs(p.y - MID.y - 63.0) - 3.0);
	// A cup on the small screen.
	vec2 c = MID + vec2(0.0, -12.0);
	cast(shop, oval(p, c + vec2(16.0, 92.0), vec2(116.0, 16.0)), 12.0, 0.9);
	put(shop, lit(vec3(0.800, 0.470, 0.320), 0.62 - (p.x - c.x) / 300.0), oval(p, c + vec2(0.0, 86.0), vec2(108.0, 17.0)));
	cup(shop, p, c, 72.0, vec3(0.955, 0.895, 0.800));
	put(shop, vec3(0.42, 0.22, 0.12), oval(p, c + vec2(0.0, 1.0), vec2(64.0, 9.5)));
	put(shop, vec3(0.70, 0.44, 0.25), oval(p, c + vec2(0.0, 2.0), vec2(59.0, 7.5)));
	for (int k = -1; k < 2; k++) {
		float x = c.x + 26.0 * float(k);
		shop = mix(shop, vec3(1.0, 0.98, 0.93), 0.85 * smoothstep(7.0, 2.0, abs(p.x - x - 8.0 * sin(p.y * 0.07 + float(k)))) * smoothstep(-96.0, -60.0, p.y - c.y) * smoothstep(-10.0, -34.0, p.y - c.y));
	}
	put(col, shop, glass);

	// On the table, only on a tall phone.
	potted_plant(col, (p - vec2(1080.0, 1250.0)) / 1.4, vec2(0.0));
	cup(col, p, vec2(250.0, 1168.0), 82.0, TEAL_LIGHT);
	bean(col, p, vec2(560.0, 1300.0), 30.0, 0.5, vec3(0.42, 0.22, 0.12));
	bean(col, p, vec2(640.0, 1344.0), 28.0, 2.2, vec3(0.38, 0.19, 0.11));
	bean(col, p, vec2(500.0, 1370.0), 28.0, 1.3, vec3(0.45, 0.24, 0.13));
	shade(col, 0.30 * smoothstep(700.0, 1700.0, length(s - vec2(420.0, 100.0))));
	COLOR = vec4(col, 1.0);
}
