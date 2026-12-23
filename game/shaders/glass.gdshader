shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The glass of `extract`: coffee, crema, stream, drops, walls and light. Two texture reads. The
// station sets the levels from its rules, in stage units.
uniform vec4 glass = vec4(170.0, 336.0, 340.0, 550.0); // left, top, right, bottom, in stage units
uniform vec4 area = vec4(110.0, 226.0, 290.0, 336.0); // the quad: left, top, width, height
uniform vec2 crema = vec2(538.0, 538.0); // top, bottom
uniform vec4 tone : source_color = vec4(0.8, 0.48, 0.15, 1.0);
uniform float stream = 0.0;   // half width, 0 = none
uniform float sway = 1.5;
uniform float drops = 0.0;
uniform float gush = 0.0;
uniform float clock = 0.0;
uniform float brim = 0.0;     // 1 = there is coffee

void fragment() {
	vec2 p = area.xy + UV * area.zw;
	vec4 b = texture(brush, p / 190.0);
	vec4 b2 = texture(brush, vec2(p.x / 150.0 + 0.3, p.y / 120.0 - clock * 0.012));
	float w = (b.g - 0.5) * 5.0;      // brush wobble of the edges
	vec4 c = vec4(0.0);
	float mid = (glass.x + glass.z) * 0.5; float half_w = (glass.z - glass.x) * 0.5;
	float x = (p.x - mid) / half_w;
	float inside = half_w - 8.0 - abs(p.x - mid) + w * 0.25;
	float floor_y = glass.w - 12.0;
	float round_bottom = p.y - floor_y + 9.0 * pow(abs(x), 6.0);
	// Glass body: a thin warm veil, darker at the edges.
	float body = max(abs(p.x - mid) - half_w + w * 0.2, max(glass.y - p.y, p.y - glass.w + 8.0 * pow(abs(x), 8.0)));
	over(c, vec3(0.52, 0.60, 0.56), cov(body) * (0.10 + 0.22 * pow(abs(x), 5.0)));
	// The far rim.
	float curve = sqrt(max(0.0, 1.0 - x * x));
	over(c, vec3(0.45, 0.52, 0.50), cov(abs(p.y - glass.y + 5.0 * curve) - 1.4) * step(abs(x), 1.0) * 0.7);
	// Stream, behind the front wall. It leaves the spout and gets thinner.
	float part = clamp((p.y - 232.0) / max(crema.x - 232.0, 1.0), 0.0, 1.0);
	if (stream > 0.0 && p.y > 230.0 && p.y < crema.x + 4.0) {
		float sx = p.x - mid - sin(p.y * 0.09 - clock * 22.0) * sway * part;
		float hw = stream * (1.0 - 0.35 * part);
		float s = sx / hw;
		vec3 paint = tone.rgb * (0.80 + 0.45 * (1.0 - smoothstep(-0.7, 0.9, s))) * (0.92 + 0.2 * b2.r);
		paint = mix(paint, vec3(1.0, 0.93, 0.74), 0.55 * smoothstep(0.30, 0.0, abs(s + 0.35)));
		// A thin dark edge: a golden stream has nearly the colour of the wall.
		over(c, tone.rgb * vec3(0.40, 0.32, 0.30), cov(abs(sx) - hw - 1.4) * 0.9);
		over(c, paint, cov(abs(sx) - hw));
	}
	if (drops > 0.0) {
		for (int i = 0; i < 3; i++) {
			float fall = fract(clock * 1.3 + float(i) / 3.0);
			vec2 d = p - vec2(mid, mix(238.0, crema.x, fall * fall));
			float r = 7.0 * (d.y < 0.0 ? clamp(1.0 + d.y / 20.0, 0.0, 1.0) : 1.0);
			float dist = length(vec2(d.x, max(d.y, d.y * 0.25))) - r;
			over(c, tone.rgb * vec3(0.40, 0.32, 0.30), cov(dist - 1.4) * 0.9);
			over(c, mix(tone.rgb * 0.9, vec3(1.0, 0.9, 0.7), 0.5 * smoothstep(4.0, 0.0, length(d + vec2(2.5, 1.0)))), cov(dist));
		}
	}
	if (gush > 0.0) {
		for (int i = 0; i < 6; i++) {
			float hop = fract(clock * 2.4 + float(i) / 6.0);
			vec2 d = p - vec2(mid + (float(i) - 2.5) * 22.0 * hop, crema.x - sin(hop * 3.1416) * 26.0);
			over(c, tone.rgb, cov(length(d) - 4.0));
		}
	}
	// Coffee: nearly black, with a red glow where light comes through the glass.
	if (brim > 0.0 && inside > -1.0) {
		float below = min(inside, -round_bottom);
		// The surface is an oval, seen a little from above. Its far edge is at crema.x, not over it, so
		// that the picture shows the level of the rules. The front of the crema begins at its near edge.
		float flat_ = clamp((crema.y - crema.x) * 0.3, 0.0, 3.0);
		float far = smoothstep(-0.8, 0.8, p.y - crema.x - flat_ * (1.0 - curve));
		vec3 coffee = vec3(0.155, 0.068, 0.043) * (0.85 + 0.35 * b2.r);
		coffee += vec3(0.30, 0.11, 0.035) * (0.55 * smoothstep(-0.55, -1.0, x) + 0.45 * smoothstep(0.62, 1.0, x)) * (0.6 + 0.6 * b.r);
		coffee += vec3(0.20, 0.07, 0.02) * smoothstep(floor_y - 34.0, floor_y, p.y) * (0.5 + b.g);
		over(c, coffee, cov(-below) * far);
		// Crema: golden, marbled, soft into the coffee.
		float thick = max(crema.y - crema.x, 0.5);
		float k = (p.y - crema.x) / thick;
		vec3 foam = mix(vec3(0.80, 0.48, 0.16), tone.rgb, 0.45);
		foam = mix(foam, foam * vec3(0.62, 0.48, 0.42), smoothstep(0.45, 0.75, b2.r) * 0.75);
		foam = mix(foam, vec3(0.99, 0.84, 0.55), 0.8 * smoothstep(0.42, 0.05, k) * (0.5 + 0.7 * b.r));
		foam *= 1.08 - 0.22 * smoothstep(-0.6, 1.0, x);
		float edge = (b2.g - 0.5) * min(thick * 0.35, 7.0);
		over(c, foam, cov(-below) * far * smoothstep(1.5, -1.5, p.y - crema.y - edge));
		over(c, vec3(0.94, 0.74, 0.42) * (0.9 + 0.2 * b2.r), cov(-below) * far * smoothstep(0.8, -0.8, p.y - crema.x - flat_ * (1.0 + curve)) * smoothstep(3.0, 6.0, thick));
	}
	// Thick glass floor with caught light, walls and the front rim.
	float base = max(abs(p.x - mid) - half_w + 1.0, max(floor_y - p.y, p.y - glass.w + 7.0 * pow(abs(x), 8.0)));
	vec3 gem = mix(vec3(0.60, 0.68, 0.64), vec3(1.0, 0.95, 0.80), smoothstep(0.35, 0.75, b.r + 0.25 * sin(p.x * 0.09)));
	gem = mix(gem, vec3(0.80, 0.45, 0.20), brim * 0.45 * smoothstep(0.7, 0.2, abs(x + 0.25)));
	over(c, gem, cov(base) * 0.92);
	float wall = abs(abs(p.x - mid) - half_w + 4.0 + w * 0.2) - 3.6;
	float wall_y = max(glass.y - p.y, p.y - glass.w + 10.0);
	vec3 rim = mix(vec3(0.42, 0.50, 0.48), vec3(0.93, 0.95, 0.88), x < 0.0 ? smoothstep(-0.93, -0.965, x) : 0.35 * b.r);
	over(c, rim, cov(max(wall, wall_y)) * 0.85);
	over(c, vec3(1.0, 0.98, 0.92), cov(abs(p.y - glass.y - 5.0 * curve + 1.0) - 1.5) * step(abs(x), 1.0) * (0.55 + 0.45 * smoothstep(0.3, -0.7, x)));
	// Brushed highlights on the front.
	float glint = cov(abs(p.x - glass.x - 25.0 + w * 0.6) - 5.0) * smoothstep(glass.y + 14.0, glass.y + 34.0, p.y) * smoothstep(floor_y - 18.0, floor_y - 60.0, p.y);
	over(c, vec3(1.0, 0.97, 0.90), glint * (0.22 + 0.36 * b.r));
	glint = cov(abs(p.x - glass.z + 22.0 + w * 0.5) - 2.5) * smoothstep(glass.y + 50.0, glass.y + 80.0, p.y) * smoothstep(floor_y - 40.0, floor_y - 90.0, p.y);
	over(c, vec3(1.0, 0.93, 0.80), glint * 0.35);
	COLOR = c;
}
