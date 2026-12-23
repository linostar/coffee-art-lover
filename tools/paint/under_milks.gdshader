shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The milks of the milk choice and the recipe book: a bottle and a jug for each, (0, 0) is the middle
// of the lower edge. The name is live, the label has only a picture.
uniform bool oat = false;
// BAKE milk_whole -100 -250 200 270 fine=0.55 oat=false
// BAKE milk_oat -100 -250 200 270 fine=0.55 oat=true

void veil(inout vec4 c, vec3 paint, float a) {
	float all = a + c.a * (1.0 - a);
	c.rgb = mix(c.rgb, paint, a / max(all, 0.0001)); c.a = all;
}

void cow(inout vec4 c, vec2 q) {
	vec3 dark = vec3(0.30, 0.17, 0.12);
	for (int k = 0; k < 2; k++) {
		vec2 m = vec2(k == 0 ? q.x : -q.x, q.y);
		lay(c, vec3(0.82, 0.66, 0.46), limb(m, vec2(-10.0, -15.0), vec2(-14.0, -23.0), 3.2, 1.2));
		lay(c, k == 0 ? dark : vec3(0.74, 0.52, 0.37), oval(turn(m, vec2(-19.0, -10.0), 0.35), vec2(0.0), vec2(8.5, 4.6)));
	}
	float head = smin(oval(q, vec2(0.0, -6.0), vec2(14.0, 15.0)), oval(q, vec2(0.0, 11.0), vec2(13.0, 9.0)), 5.0);
	lay(c, vec3(0.62, 0.43, 0.31), head - 1.3);
	lay(c, vec3(1.0, 0.975, 0.92), head);
	lay(c, dark, max(head + 0.6, oval(q, vec2(-9.0, -9.0), vec2(9.5, 12.0)) + 1.6 * sin(q.y * 0.5)));
	lay(c, vec3(0.90, 0.63, 0.52), max(oval(q, vec2(0.0, 12.0), vec2(11.0, 7.0)), head + 1.2));
	lay(c, dark, min(oval(q, vec2(-4.5, 11.0), vec2(1.8, 2.3)), oval(q, vec2(4.5, 11.0), vec2(1.8, 2.3))));
	lay(c, vec3(1.0, 0.975, 0.92), disk(q, vec2(-6.0, -5.0), 2.9));
	lay(c, INK, min(disk(q, vec2(-6.0, -5.0), 1.9), disk(q, vec2(6.5, -5.0), 2.1)));
}
void ear(inout vec4 c, vec2 q) {
	vec3 gold = vec3(0.800, 0.560, 0.230);
	float bend = 0.010 * q.y * q.y;
	vec2 m = vec2(q.x - bend + 5.0, q.y);
	lay(c, vec3(0.52, 0.42, 0.20), max(abs(m.x) - 1.4, abs(m.y - 2.0) - 25.0));
	for (int k = 0; k < 9; k++) {
		float side = mod(float(k), 2.0) < 0.5 ? -1.0 : 1.0;
		vec2 at = vec2(side * 6.4, -22.0 + 4.1 * float(k));
		if (k == 0) { at = vec2(0.0, -28.0); side = 0.0; }
		vec2 g = turn(m, at, side * 0.55);
		lay(c, vec3(0.50, 0.30, 0.13), oval(g, vec2(0.0), vec2(4.6, 8.4)));
		solid(c, gold, oval(g, vec2(0.0), vec2(3.5, 7.3)), 4.0);
	}
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s + vec2(0.0, 400.0), 1.3) - vec2(0.0, 400.0);
	vec4 c = vec4(vec3(0.27, 0.13, 0.12), 0.0);
	veil(c, vec3(0.27, 0.13, 0.12), 0.62 * smoothstep(1.12, 0.35, length((p - vec2(16.0, -2.0)) / vec2(80.0, 16.0))));
	vec3 milk = oat ? vec3(0.930, 0.835, 0.680) : vec3(0.985, 0.950, 0.880);
	// Whole: a dairy bottle with a wide lip. Oat: a slim one with a cork and square shoulders.
	float body = oat ? smin(box(p, vec2(-47.0, -160.0), vec2(47.0, -1.0), 15.0), box(p, vec2(-17.0, -214.0), vec2(17.0, -140.0), 5.0), 12.0)
			: smin(box(p, vec2(-52.0, -138.0), vec2(52.0, -1.0), 20.0), taper(p, vec2(0.0, -212.0), 100.0, 23.0, 30.0, 5.0), 30.0);
	float x = p.x / 52.0;
	if (oat) { solid(c, vec3(0.70, 0.48, 0.30), box(p, vec2(-13.0, -232.0), vec2(13.0, -206.0), 4.0), 9.0); }
	lay(c, vec3(0.47, 0.55, 0.51), body);
	lay(c, vec3(0.86, 0.89, 0.82), body + 3.0);
	float full = max(body + 5.0, (oat ? -190.0 : -178.0) - p.y);
	lay(c, ramp(milk * vec3(0.66, 0.54, 0.48), milk * 0.97, vec3(1.0, 0.985, 0.94), clamp(0.18 + 0.78 * tube(x * 0.95), 0.0, 1.0)), full);
	lay(c, mix(milk, vec3(1.0), 0.45), oval(p, vec2(0.0, oat ? -189.0 : -177.0), vec2(oat ? 11.5 : 19.5, 3.4)));
	// Thick glass at the foot, a lip, brushed light.
	lay(c, vec3(0.66, 0.74, 0.69), max(body + 2.5, -8.0 - p.y));
	if (!oat) {
		lay(c, vec3(0.47, 0.55, 0.51), box(p, vec2(-29.0, -220.0), vec2(29.0, -207.0), 5.5));
		lay(c, vec3(0.90, 0.92, 0.85), box(p, vec2(-26.5, -218.0), vec2(24.0, -210.5), 3.5));
	}
	veil(c, vec3(1.0, 0.99, 0.95), 0.80 * cov(seg(p, vec2(-39.0, -118.0), vec2(-38.5, -24.0), 3.0)));
	veil(c, vec3(1.0, 0.99, 0.95), 0.70 * cov(seg(p, vec2(-11.0 - (oat ? 0.0 : 6.0), -196.0), vec2(-11.0 - (oat ? 0.0 : 8.0), -164.0), 2.4)));
	// The label.
	vec2 a = vec2(-36.0, -108.0); vec2 b = vec2(40.0, -26.0);
	lay(c, vec3(0.62, 0.46, 0.34), box(p, a - 1.4, b + 1.8, 7.0));
	lay(c, PAPER * mix(1.0, 0.92, smoothstep(0.0, 40.0, p.x)), box(p, a, b, 6.0));
	vec3 band = oat ? vec3(0.62, 0.44, 0.17) : TEAL;
	lay(c, band, max(box(p, a + 4.0, b - 4.0, 4.0), -box(p, a + 6.0, b - 6.0, 3.0)));
	vec2 q = p - vec2(2.0, -66.0);
	if (oat) { ear(c, q * 1.02); } else { cow(c, q * 1.02 + vec2(0.0, -2.0)); }
	COLOR = c;
}
