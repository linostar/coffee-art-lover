shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The step icons: one brush mark for each step, white, so that the game gives it any colour
// (ProgressRow.draw_icon). Cells of 80 units, 4 in a row, in the order of ProgressRow.NAMES. The gaps
// in a mark are 4 units or wider: they must stay open at 48 units on a phone.
// BAKE steps 0 0 320 240 scale=2 fine=0.4

// `a` without `b`.
float cut(float a, float b) { return max(a, -b); }
float heart(vec2 q, float r) {
	q /= r; q.y -= 0.18; float x = abs(q.x);
	return (length(vec2(x, -q.y - 0.62 * sqrt(x + 0.0004) + 0.12)) - 0.92) * r * 0.62;
}
float drop(vec2 q, vec2 c, float r) { return smin(disk(q, c, r), taper(q, c - vec2(0.0, r * 2.5), r * 2.4, 0.4, r * 0.80, 0.2), 2.0); }

float mark(int i, vec2 q) {
	float d = 100.0;
	if (i == 0) { // bean
		vec2 k = turn(q, vec2(0.0), -0.75);
		d = cut(oval(k, vec2(0.0), vec2(32.0, 22.0)), abs(k.y - 5.0 * sin(k.x * 0.105)) - 2.6);
	} else if (i == 1) { // scale: dish, neck, body with a dial
		d = max(oval(q, vec2(0.0, -26.0), vec2(31.0, 13.0)), -26.0 - q.y);
		d = min(d, box(q, vec2(-5.0, -16.0), vec2(5.0, -4.0), 1.0));
		float body = taper(q, vec2(0.0, -8.0), 39.0, 17.0, 29.0, 6.0);
		body = cut(body, disk(q, vec2(0.0, 11.0), 13.5));
		d = min(min(d, body), limb(q, vec2(0.0, 13.0), vec2(5.5, 3.0), 3.6, 1.8));
	} else if (i == 2) { // hand grinder: crank, bowl, box with a drawer
		d = min(seg(q, vec2(0.0, -14.0), vec2(0.0, -26.0), 3.0), limb(q, vec2(0.0, -26.0), vec2(24.0, -29.0), 3.2, 2.8));
		d = min(d, oval(q, vec2(26.0, -24.0), vec2(5.5, 7.0)));
		d = min(d, max(oval(q, vec2(0.0, 0.0), vec2(21.0, 16.0)), q.y + 2.0));
		float body = box(q, vec2(-22.0, 2.0), vec2(22.0, 30.0), 3.0);
		body = cut(body, abs(box(q, vec2(-14.0, 11.0), vec2(14.0, 24.0), 2.0)) - 1.7);
		d = min(d, min(body, box(q, vec2(-28.0, 28.0), vec2(28.0, 34.0), 3.0)));
		d = cut(d, disk(q, vec2(0.0, 17.5), 2.9));
	} else if (i == 3) { // needle tool over three clumps
		d = limb(q, vec2(0.0, -32.0), vec2(0.0, -15.0), 5.0, 7.5);
		d = min(d, box(q, vec2(-19.0, -11.5), vec2(19.0, -4.5), 3.0));
		for (int k = 0; k < 4; k++) { float x = -15.0 + 10.0 * float(k); d = min(d, limb(q, vec2(x, -6.0), vec2(x * 1.12, 15.0), 2.3, 1.5)); }
		d = min(d, oval(q, vec2(-23.0, 26.0), vec2(9.0, 7.0)));
		d = min(d, oval(q, vec2(0.0, 28.0), vec2(8.0, 6.0)));
		d = min(d, oval(q, vec2(22.0, 26.0), vec2(9.5, 7.5)));
	} else if (i == 4) { // tamper on the coffee
		d = smin(oval(q, vec2(0.0, -21.0), vec2(12.0, 12.0)), limb(q, vec2(0.0, -14.0), vec2(0.0, 6.0), 5.0, 6.0), 7.0);
		d = smin(d, box(q, vec2(-25.0, 5.0), vec2(25.0, 17.0), 3.0), 5.0);
		d = min(d, box(q, vec2(-30.0, 22.0), vec2(30.0, 32.0), 4.0));
	} else if (i == 5) { // portafilter, two streams, cup
		d = box(q, vec2(-27.0, -32.0), vec2(8.0, -19.0), 3.0);
		d = min(d, limb(q, vec2(6.0, -26.0), vec2(31.0, -29.0), 3.4, 5.0));
		d = min(d, box(q, vec2(-18.0, -20.0), vec2(-1.0, -13.0), 2.0));
		d = min(d, min(seg(q, vec2(-14.0, -9.0), vec2(-14.0, 3.0), 2.3), seg(q, vec2(-5.0, -9.0), vec2(-5.0, 3.0), 2.3)));
		d = min(d, max(oval(q, vec2(-9.0, 9.0), vec2(20.0, 22.0)), 9.0 - q.y));
		d = min(d, abs(disk(q, vec2(12.0, 16.0), 7.0)) - 2.2);
		d = min(d, box(q, vec2(-26.0, 30.0), vec2(9.0, 34.5), 2.0));
	} else if (i == 6) { // milk jug, steam
		d = taper(q, vec2(-5.0, -8.0), 41.0, 16.0, 22.0, 5.0);
		d = smin(d, limb(q, vec2(-14.0, 0.0), vec2(-27.0, -9.0), 7.0, 2.0), 4.0);
		d = min(d, abs(oval(q, vec2(17.0, 11.0), vec2(12.0, 13.0))) - 2.7);
		for (int k = 0; k < 3; k++) { float x = -15.0 + 11.0 * float(k); d = min(d, max(abs(q.x - x - 3.2 * sin(q.y * 0.36 + float(k))) - 2.5, abs(q.y + 23.0) - 9.5)); }
	} else if (i == 7) { // cup from above with a heart
		d = cut(disk(q, vec2(-4.0, 0.0), 28.0), abs(disk(q, vec2(-4.0, 0.0), 22.6)) - 1.7);
		d = cut(d, heart(q - vec2(-4.0, -1.0), 14.0));
		d = min(d, abs(oval(q, vec2(27.0, 0.0), vec2(6.5, 8.0))) - 2.6);
	} else if (i == 8) { // cone, drop, server
		d = taper(q, vec2(-3.0, -32.0), 27.0, 27.0, 8.0, 3.0);
		for (int k = -1; k < 2; k++) { d = cut(d, seg(q, vec2(-3.0 + 13.0 * float(k), -26.0), vec2(-3.0 + 5.0 * float(k), -11.0), 1.6)); }
		d = min(d, abs(oval(q, vec2(22.0, -21.0), vec2(8.0, 7.0))) - 2.4);
		d = min(d, box(q, vec2(-20.0, -4.0), vec2(14.0, 1.5), 2.5));
		d = min(d, drop(q, vec2(-3.0, 12.5), 3.6));
		float pot = taper(q, vec2(-3.0, 6.0), 28.0, 13.0, 23.0, 7.0);
		d = min(d, cut(pot, taper(q, vec2(-3.0, 4.0), 17.0, 9.0, 15.5, 2.0)));
	} else if (i == 9) { // three pieces of ice
		for (int k = 0; k < 3; k++) {
			vec2 c = k == 0 ? vec2(-15.5, 15.0) : k == 1 ? vec2(17.0, 15.5) : vec2(1.0, -16.5);
			vec2 r = turn(q, c, k == 0 ? -0.10 : k == 1 ? 0.14 : 0.42);
			float cube = box(r, vec2(-14.0), vec2(14.0), 4.5);
			d = min(d, cut(cube, min(seg(r, vec2(-7.5, -7.5), vec2(3.0, -7.5), 1.9), seg(r, vec2(-7.5, -7.5), vec2(-7.5, 2.5), 1.9))));
		}
	} else { // glass with layers and a straw
		float glass = taper(q, vec2(-3.0, -22.0), 56.0, 21.0, 16.0, 4.0);
		d = cut(glass, taper(q, vec2(-3.0, -30.0), 59.0, 17.5, 11.5, 2.0));
		float inside = taper(q, vec2(-3.0, -26.0), 53.0, 13.5, 8.5, 2.0);
		d = min(d, max(inside, 13.0 - q.y));
		d = min(d, max(inside, max(-8.0 - q.y, q.y - 8.5 + 1.2 * sin(q.x * 0.4))));
		d = min(d, max(seg(q, vec2(1.0, -13.0), vec2(14.0, -34.0), 2.8), q.y + 12.5));
	}
	return d;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 cell = floor(s / 80.0);
	int i = int(cell.x + 4.0 * cell.y);
	vec2 q = s - (cell + 0.5) * 80.0;
	q += 1.5 * (vec2(noise(s * 0.11), noise(s * 0.11 + 50.0)) - 0.5);
	float d = i < 11 ? mark(i, q) : 100.0;
	// The hairs of a loaded brush: a few dry lines along the stroke.
	float hair = noise(vec2((q.x + q.y * 0.35) * 0.05 + float(i) * 7.0, (q.y - q.x * 0.35) * 0.85));
	COLOR = vec4(vec3(0.93 + 0.07 * hair), smoothstep(0.7, -0.7, d) * mix(1.0, 0.80, smoothstep(0.70, 0.92, hair)));
}
