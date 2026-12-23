shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `grind` station. The dial, its ticks and numbers, the ground coffee, the time scale and all text are live.
// The places come from DIAL_CENTER and NUMBER_RADIUS of grind.gd.
// BAKE grind -160 -120 1600 960

const vec2 DIAL = vec2(300.0, 340.0);

void screw(inout vec3 col, vec2 p, vec2 c, float a) {
	cast(col, disk(p, c + vec2(3.0, 4.0), 10.0), 7.0, 0.7);
	float d = disk(p, c, 10.0);
	put(col, old_brass(clamp(0.55 - 0.045 * (p.x - c.x + p.y - c.y), 0.0, 1.0)), d);
	vec2 u = vec2(cos(a), sin(a)) * 7.0;
	put(col, vec3(0.28, 0.15, 0.09), seg(p, c - u, c + u, 1.4));
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s, 2.2);
	vec3 col = room(p);

	// The crank at the side: an old grinder that is turned by hand.
	cast(col, limb(p, vec2(44.0, 380.0), vec2(48.0, 214.0), 14.0, 18.0), 26.0, 0.55);
	float axle = box(p, vec2(8.0, 342.0), vec2(70.0, 362.0), 5.0);
	put(col, steel(clamp((p.y - 342.0) / 20.0, 0.0, 1.0)), axle);
	float arm = limb(p, vec2(17.0, 352.0), vec2(23.0, 212.0), 9.5, 6.5);
	put(col, steel(clamp((p.x - 8.0) / 24.0, 0.0, 1.0)), arm);
	put(col, old_brass(clamp(0.62 - 0.03 * (p.x - 17.0 + p.y - 352.0), 0.0, 1.0)), disk(p, vec2(17.0, 352.0), 16.0));
	put(col, vec3(0.36, 0.20, 0.10), disk(p, vec2(17.5, 352.5), 5.5));
	float knob = limb(p, vec2(23.0, 200.0), vec2(25.0, 142.0), 12.0, 18.0);
	put(col, ramp(vec3(0.20, 0.09, 0.07), vec3(0.44, 0.21, 0.12), vec3(0.84, 0.52, 0.32), tube((p.x - 24.0) / 18.0) * 0.95), knob);
	put(col, old_brass(0.75), box(p, vec2(11.0, 205.0), vec2(36.0, 213.0), 3.0));

	// The body: enamel, with a round front that carries the dial.
	float body = smin(disk(p, DIAL, 249.0), box(p, vec2(44.0, 392.0), vec2(556.0, 612.0), 26.0), 34.0);
	float foot = box(p, vec2(32.0, 588.0), vec2(568.0, 622.0), 12.0);
	cast(col, oval(p, vec2(330.0, 624.0), vec2(300.0, 22.0)), 26.0, 0.9);
	cast(col, smin(disk(p, DIAL + vec2(20.0, 20.0), 249.0), box(p, vec2(64.0, 400.0), vec2(576.0, 620.0), 26.0), 34.0), 44.0, 0.85);
	float bx = (p.x - 44.0) / 512.0;
	float t = 0.60 - 0.42 * bx + 0.20 * (fbm(p * 0.01) - 0.5) + 0.55 * (form(body, 26.0) - 0.62);
	put(col, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(t, 0.0, 1.0)), body);
	put(col, steel(0.1 + 0.8 * bx) * 0.95, foot);
	put(col, vec3(1.0, 0.97, 0.89), max(abs(p.y - 592.0) - 1.5, abs(p.x - 230.0) - 180.0));
	// One light line where the sun meets the edge.
	vec2 q = p - DIAL; float turn_ = atan(q.y, q.x);
	glaze(col, vec3(1.0, 0.97, 0.88), 0.85 * cov(abs(length(q) - 243.5) - 1.7) * smoothstep(0.75, 0.25, abs(turn_ + 2.35)));

	// The face: a brass ring and dark enamel, so that the pale numbers are easy to read.
	float ring = disk(p, DIAL, 239.0);
	cast(col, disk(p, DIAL + vec2(3.0, 5.0), 240.0), 8.0, 0.6);
	put(col, old_brass(clamp(0.52 - 0.40 * (q.x + q.y) / 239.0 + 0.25 * (fbm(vec2(turn_ * 6.0, 1.0)) - 0.5), 0.0, 1.0)), ring);
	vec3 face = ramp(TEAL_DARK * 0.62, TEAL_DARK * 0.86, TEAL_DARK * 1.18, clamp(0.55 + 0.38 * (q.x + q.y) / 230.0 + 0.5 * (fbm(p * 0.012) - 0.5), 0.0, 1.0));
	face *= mix(0.62, 1.0, smoothstep(0.0, 26.0, 231.0 - length(q + vec2(7.0, 9.0))));
	put(col, face, disk(p, DIAL, 231.0));
	cast(col, disk(p, DIAL + vec2(10.0, 15.0), 172.0), 20.0, 0.95);

	// A plate for the name of the bean, and two screws.
	cast(col, box(p, vec2(158.0, 522.0), vec2(454.0, 574.0), 12.0), 12.0, 0.8);
	put(col, old_brass(clamp(0.80 - 0.8 * (p.y - 512.0) / 56.0 - 0.25 * (p.x - 300.0) / 150.0, 0.0, 1.0)), box(p, vec2(148.0, 513.0), vec2(452.0, 567.0), 13.0));
	float card = box(p, vec2(155.0, 520.0), vec2(445.0, 560.0), 8.0);
	put(col, mix(PAPER, vec3(0.930, 0.830, 0.690), 0.7 * smoothstep(-9.0, 0.0, card)), card);
	screw(col, p, vec2(78.0, 548.0), 0.5);
	screw(col, p, vec2(522.0, 548.0), -0.7);

	sheet(col, s, wob(s, 3.4), vec2(600.0, 94.0), vec2(1245.0, 550.0));
	// A few beans that fell beside the grinder.
	for (int i = 0; i < 5; i++) {
		vec2 at = vec2(560.0 + 13.0 * float(i % 3) + 3.0 * float(i), 640.0 + 17.0 * float(i));
		bean(col, p, at, 11.0, float(i) * 1.9, vec3(0.42, 0.22, 0.13));
	}
	// Outside the 16:9 stage.
	potted_plant(col, p, vec2(1410.0, 640.0));
	evening_side(col, s);
	COLOR = vec4(col, 1.0);
}
