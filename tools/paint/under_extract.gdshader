shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `extract` station. The glass, the coffee, the stream, the lamp, the marks and all numbers are live.
// BAKE extract -160 -120 1600 960

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);
	// The espresso machine. The back plate is pale, so that the glass reads well in front of it.
	cast(col, box(p, vec2(40.0, 112.0), vec2(512.0, 640.0), 40.0), 46.0, 0.85);
	float body = box(p, vec2(22.0, 94.0), vec2(488.0, 612.0), 34.0);
	float bx = (p.x - 22.0) / 466.0;
	vec3 enamel = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, 0.72 - 0.50 * bx + 0.22 * (fbm(p * 0.01) - 0.5));
	put(col, enamel, body);
	float back = box(p, vec2(66.0, 168.0), vec2(444.0, 566.0), 16.0);
	vec3 plate = mix(vec3(0.955, 0.900, 0.795), vec3(0.895, 0.810, 0.690), smoothstep(80.0, 440.0, p.x));
	plate *= 0.96 + 0.08 * fbm(vec2(p.x * 0.05, p.y * 0.006));
	cast(plate, p.y - 166.0, 120.0, 0.6);
	cast(plate, p.x - 66.0, 40.0, 0.45);
	cast(plate, box(p, vec2(196.0, 190.0), vec2(352.0, 285.0), 20.0), 40.0, 0.5);
	put(col, TEAL_DARK, back - 5.0);
	put(col, plate, back);
	// Housing on top, with a rolled edge that catches the light.
	float head = box(p, vec2(12.0, 92.0), vec2(498.0, 162.0), 24.0);
	cast(col, box(p, vec2(16.0, 104.0), vec2(496.0, 176.0), 24.0), 14.0, 0.6);
	float hy = (p.y - 92.0) / 70.0;
	vec3 top = ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(0.98 - 0.85 * hy + 0.25 * (0.5 - bx), 0.0, 1.0));
	put(col, top, head);
	put(col, mix(TEAL_LIGHT, vec3(1.0, 0.97, 0.88), 0.65), max(abs(p.y - 101.0) - 2.8, abs(p.x - 210.0) - 170.0 - 20.0 * noise(p * 0.05)));
	put(col, steel(0.2 + 0.4 * bx), box(p, vec2(12.0, 147.0), vec2(498.0, 160.0), 6.0));
	// Lamp socket, name plate, pressure gauge.
	put(col, STEEL_DARK, disk(p, vec2(66.0, 123.0), 18.0));
	put(col, STEEL_LIGHT, disk(p, vec2(64.5, 121.5), 14.5));
	put(col, PAPER * 0.55, disk(p, vec2(66.0, 123.0), 11.0));
	vec2 g = vec2(426.0, 122.0);
	put(col, STEEL_DARK, disk(p, g + vec2(1.5, 2.0), 25.0));
	put(col, HONEY * 0.86, disk(p, g, 23.5));
	put(col, PAPER, disk(p, g, 18.5));
	for (int i = 0; i < 7; i++) { float a = 2.5 + float(i) * 0.72; vec2 d = vec2(cos(a), sin(a)); put(col, INK, seg(p, g + d * 12.0, g + d * 15.5, 1.0)); }
	put(col, TERRA, seg(p, g, g + vec2(7.0, -9.5), 1.7));
	put(col, INK, disk(p, g, 3.0));
	// Group head, portafilter, walnut handle, spout. The spout ends at y = 232 as in the game.
	float gx = (p.x - 255.0) / 84.0;
	cast(col, box(p, vec2(186.0, 172.0), vec2(350.0, 226.0), 12.0), 18.0, 0.55);
	put(col, steel(0.5 + 0.5 * gx) * 0.82, taper(p, vec2(255.0, 156.0), 26.0, 86.0, 78.0, 5.0));
	put(col, STEEL_DARK, box(p, vec2(174.0, 176.0), vec2(336.0, 182.0), 2.0));
	put(col, steel(0.5 + 0.5 * gx), taper(p, vec2(255.0, 181.0), 34.0, 74.0, 60.0, 9.0));
	float grip = limb(p, vec2(346.0, 197.0), vec2(478.0, 203.0), 10.0, 16.0);
	cast(col, limb(p, vec2(346.0, 212.0), vec2(478.0, 222.0), 10.0, 14.0), 14.0, 0.6);
	put(col, steel(0.15), seg(p, vec2(316.0, 196.0), vec2(346.0, 197.0), 9.0));
	put(col, ramp(vec3(0.20, 0.09, 0.07), vec3(0.42, 0.20, 0.12), vec3(0.80, 0.48, 0.28), clamp(0.62 - (p.y - 198.0) / 26.0 + 0.3 * (fbm(vec2(p.x * 0.03, p.y * 0.3)) - 0.5), 0.0, 1.0)), grip);
	put(col, HONEY * 0.8, max(grip, abs(p.x - 350.0) - 3.5));
	put(col, steel(0.5 + 0.5 * (p.x - 255.0) / 16.0) * 0.9, taper(p, vec2(255.0, 212.0), 21.0, 20.0, 13.0, 4.0));
	put(col, STEEL_DARK * 0.7, oval(p, vec2(255.0, 232.0), vec2(11.0, 3.0)));

	// Scale: dark slate body with a steel plate. Rects as in the game.
	cast(col, box(p, vec2(92.0, 590.0), vec2(470.0, 706.0), 24.0), 30.0, 0.95);
	put(col, ramp(vec3(0.11, 0.07, 0.07), vec3(0.215, 0.16, 0.15), vec3(0.43, 0.34, 0.29), clamp(0.72 - 0.5 * (p.x - 85.0) / 340.0 - 0.35 * (p.y - 560.0) / 126.0, 0.0, 1.0)), box(p, vec2(85.0, 560.0), vec2(425.0, 690.0), 20.0));
	put(col, vec3(0.115, 0.075, 0.07), box(p, vec2(101.0, 580.0), vec2(409.0, 678.0), 12.0));
	cast(col, box(p, vec2(75.0, 560.0), vec2(435.0, 574.0), 8.0), 9.0, 0.7);
	put(col, steel((p.x - 75.0) / 360.0), box(p, vec2(75.0, 548.0), vec2(435.0, 569.0), 9.0));
	put(col, vec3(1.0, 0.98, 0.92), max(abs(p.y - 552.0) - 1.6, abs(p.x - 210.0) - 120.0));
	cast(col, oval(p, vec2(266.0, 552.0), vec2(104.0, 7.0)), 8.0, 0.7);

	sheet(col, s, wob(s, 3.4), vec2(528.0, 98.0), vec2(1245.0, 545.0));
	// Props that fill the quiet corner of the table: a sack of beans and a spoon.
	vec2 k = p - vec2(652.0, 640.0);
	cast(col, oval(p, vec2(676.0, 694.0), vec2(120.0, 20.0)), 26.0, 0.9);
	float sack = smin(oval(k, vec2(0.0, 12.0), vec2(82.0, 50.0)), box(k, vec2(-60.0, -46.0), vec2(60.0, 30.0), 20.0), 18.0);
	float weave = 0.5 + 0.25 * sin(k.x * 1.1) * sin(k.y * 1.1);
	put(col, ramp(vec3(0.45, 0.30, 0.20), vec3(0.76, 0.58, 0.39), vec3(0.96, 0.83, 0.62), clamp(0.62 - k.x / 150.0 - k.y / 220.0 + 0.30 * (fbm(k * vec2(0.05, 0.02)) - 0.5) + 0.06 * weave, 0.0, 1.0)), sack);
	put(col, vec3(0.62, 0.44, 0.29), oval(k, vec2(0.0, -44.0), vec2(64.0, 17.0)));
	put(col, vec3(0.15, 0.075, 0.05), oval(k, vec2(1.0, -42.0), vec2(54.0, 12.0)));
	for (int i = 0; i < 16; i++) {
		float a = float(i) * 2.4; float r = sqrt(float(i) / 16.0);
		bean(col, p, vec2(652.0, 596.0) + vec2(cos(a) * 46.0, sin(a) * 8.0 - 3.0) * r, 10.5, a * 1.7, vec3(0.42, 0.22, 0.13));
	}
	bean(col, p, vec2(560.0, 682.0), 12.0, 0.6, vec3(0.42, 0.22, 0.13));
	bean(col, p, vec2(586.0, 698.0), 12.0, 2.2, vec3(0.47, 0.25, 0.14));
	bean(col, p, vec2(772.0, 688.0), 12.0, 1.1, vec3(0.42, 0.22, 0.13));
	// Outside the 16:9 stage.
	potted_plant(col, p, vec2(1410.0, 640.0));
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
