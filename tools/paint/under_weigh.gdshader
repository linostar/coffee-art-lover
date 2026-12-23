shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The `weigh` station: an old shop scale of brass and enamel. The needle, the ticks, the numbers, the dose
// mark, the beans and all text are live. The places come from weigh.gd: the floor of the basket at
// (640, 258), the middle of the dial at (640, 408), DIAL_RADIUS 112.
// The front of the basket is a picture of its own, because the beans fall behind it.
uniform bool basket = false;
// BAKE weigh -160 -120 1600 960
// BAKE weigh_basket 490 98 300 180 fine=0.55 basket=true

const vec2 DIAL = vec2(640.0, 408.0);

// Bands of light along polished brass, as in steel().
vec3 rolled(float t) { return old_brass((0.55 + 0.45 * cos(t * 9.0 + 0.6) * (1.0 - t * 0.5)) * 0.72 + 0.30 * (1.0 - t)); }

// The basket: half width 122 at y = 118, 108 at y = 262.
float inside(vec2 p) { return taper(p, vec2(640.0, 118.0), 145.0, 124.0, 109.0, 6.0); }
float spread(float y) { return mix(1.0, 0.88, clamp((y - 118.0) / 145.0, 0.0, 1.0)); }

vec4 front(vec2 p) {
	vec4 c = vec4(old_brass(0.5), 0.0);
	float mid = 640.0;
	float x = (p.x - mid) / spread(p.y);
	for (int i = -2; i <= 2; i++) {
		float at = float(i) * 49.0;
		float d = max(abs(x - at) - 2.1, max(116.0 - p.y, p.y - 262.0));
		lay(c, old_brass(0.62 - 0.22 * (x - at) - 0.10 * float(i)), d);
	}
	float hoop = max(abs(p.y - 190.0 - 3.0 * (1.0 - pow(x / 124.0, 2.0))) - 2.6, abs(x) - 124.0);
	lay(c, old_brass(0.68 - 0.16 * (p.y - 191.0) - 0.0022 * (p.x - mid)), hoop);
	// Side rods, the floor ring, the rolled rim.
	float rods = max(abs(abs(x) - 122.0) - 3.6, max(116.0 - p.y, p.y - 264.0));
	lay(c, old_brass(x < 0.0 ? 0.85 : 0.34), rods);
	lay(c, old_brass(0.60 - 0.09 * (p.y - 259.0) - 0.0025 * (p.x - mid)), box(p, vec2(527.0, 253.0), vec2(753.0, 265.0), 5.0));
	float rim = box(p, vec2(504.0, 109.0), vec2(776.0, 124.0), 7.0);
	lay(c, old_brass(0.66 - 0.07 * (p.y - 116.0) - 0.0024 * (p.x - mid)), rim);
	lay(c, vec3(1.0, 0.95, 0.78), max(abs(p.y - 112.8) - 1.1, abs(p.x - 606.0) - 88.0));
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	if (basket) {
		COLOR = front(wob(s, 1.4));
	} else {
		vec2 p = wob(s, 2.2);
		vec3 col = room(p);
		// Two paper cards: the recipe, and what the scale says.
		sheet(col, s, wob(s, 3.4), vec2(56.0, 132.0), vec2(454.0, 408.0));
		sheet(col, s, wob(s, 3.4), vec2(826.0, 132.0), vec2(1228.0, 408.0));
		for (int i = 0; i < 2; i++) {
			vec2 pin = vec2(i == 0 ? 255.0 : 1027.0, 146.0);
			cast(col, disk(p, pin + vec2(5.0, 8.0), 9.0), 8.0, 0.7);
			put(col, old_brass(0.62 - 0.05 * (p.x - pin.x + p.y - pin.y)), disk(p, pin, 9.5));
		}

		// The scale. Foot, enamel body, neck.
		cast(col, oval(p, vec2(668.0, 628.0), vec2(200.0, 22.0)), 26.0, 0.9);
		cast(col, taper(p, vec2(662.0, 300.0), 320.0, 132.0, 172.0, 34.0), 46.0, 0.80);
		float body = taper(p, vec2(640.0, 282.0), 330.0, 126.0, 164.0, 30.0);
		float bx = (p.x - 476.0) / 328.0;
		float t = 0.60 - 0.42 * bx + 0.20 * (fbm(p * 0.01) - 0.5) + 0.55 * (form(body, 26.0) - 0.62);
		put(col, ramp(TEAL_DARK, TEAL, TEAL_LIGHT, clamp(t, 0.0, 1.0)), body);
		// A thin brass line follows the edge, as on old enamel.
		put(col, old_brass(0.75 - 0.6 * bx), abs(body + 13.0) - 1.4);
		put(col, rolled(clamp((p.x - 462.0) / 356.0, 0.0, 1.0)), box(p, vec2(464.0, 596.0), vec2(816.0, 624.0), 11.0));
		// The dial: a brass ring and a paper face, a little deeper than the ring.
		vec2 q = p - DIAL; vec2 k = s - DIAL;
		cast(col, disk(p, DIAL + vec2(6.0, 9.0), 127.0), 14.0, 0.8);
		put(col, old_brass(0.54 - 0.44 * (q.x + q.y) / 127.0), disk(p, DIAL, 128.0));
		put(col, old_brass(0.50 + 0.46 * (q.x + q.y) / 115.0) * 0.86, disk(p, DIAL, 117.5));
		vec3 face = PAPER * (0.985 + 0.03 * fbm(s * 0.02));
		face = mix(face, vec3(0.80, 0.64, 0.50), 0.60 * smoothstep(17.0, 0.0, 112.0 - length(k + vec2(4.0, 5.5))));
		put(col, face, length(k) - 112.0);

		// The back of the basket, pale, so that the beans read well in front of it.
		cast(col, taper(p, vec2(664.0, 132.0), 145.0, 124.0, 112.0, 6.0), 34.0, 0.55);
		vec3 back = mix(vec3(0.955, 0.895, 0.790), vec3(0.850, 0.735, 0.600), smoothstep(520.0, 760.0, p.x));
		back *= mix(0.80, 1.0, smoothstep(0.0, 34.0, p.y - 118.0));
		float x = (p.x - 640.0) / spread(p.y);
		for (int i = -2; i < 2; i++) { back = mix(back, back * vec3(0.76, 0.64, 0.52), cov(abs(x - float(i) * 49.0 - 24.5) - 1.7)); }
		back = mix(back, back * vec3(0.76, 0.64, 0.52), cov(abs(p.y - 178.0) - 1.7));
		put(col, back, inside(p));
		// The plate that carries it.
		cast(col, box(p, vec2(500.0, 274.0), vec2(792.0, 290.0), 7.0), 12.0, 0.8);
		put(col, rolled(clamp((p.x - 488.0) / 304.0, 0.0, 1.0)), box(p, vec2(488.0, 261.0), vec2(792.0, 278.0), 8.0));
		put(col, vec3(1.0, 0.95, 0.78), max(abs(p.y - 264.6) - 1.2, abs(p.x - 600.0) - 92.0));

		// Outside the 16:9 stage. The table in it belongs to the bowls and the buttons.
		jar(col, p, vec2(-76.0, 634.0), vec2(42.0, 62.0), vec3(0.36, 0.19, 0.11), OAK, 0.74);
		potted_plant(col, p, vec2(1410.0, 640.0));
		evening_side(col, s);
		COLOR = vec4(col, 1.0);
	}
}
