shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The side view of `v60`, cut open: ceramic cone, paper, coffee, water, stream, server. V60Station sets all
// heights from V60Brew. A few texture reads on a small quad.
uniform vec4 cone = vec4(705.0, 118.0, 310.0, 230.0); // the inside: left, top, width, height
uniform float tip = 30.0;       // half the width at the lower end
uniform vec4 server = vec4(765.0, 372.0, 190.0, 190.0);
uniform vec4 area = vec4(690.0, 86.0, 340.0, 484.0);  // the quad
uniform float bed_top = 0.4;    // 0 = lower end of the cone, 1 = rim
uniform float water_top = 0.4;  // the same, bed_top = no water
uniform float bubbling = 0.0;
uniform float pouring = 0.0;
uniform float stream_x = 0.0;   // from the middle of the cone, in units
uniform float served = 0.0;     // height of the coffee in the server, in units
uniform float dripping = 0.0;
uniform float clock = 0.0;

const vec3 TEAL_DARK = vec3(0.157, 0.271, 0.267);
const vec3 TEAL = vec3(0.294, 0.463, 0.427);
const vec3 TEAL_LIGHT = vec3(0.600, 0.745, 0.655);

float box(vec2 p, vec2 a, vec2 b, float r) { vec2 h = (b - a) * 0.5; vec2 q = abs(p - (a + b) * 0.5) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = area.xy + UV * area.zw;
	vec4 b = texture(brush, p / 190.0);
	vec4 b2 = texture(brush, vec2(p.x / 140.0 + 0.3, p.y / 120.0 - clock * 0.008));
	vec4 c = vec4(0.0);
	float mid = cone.x + cone.z * 0.5;
	float foot = cone.y + cone.w;
	float up = (foot - p.y) / cone.w;
	float slope = (cone.z * 0.5 - tip) / cone.w;
	float lean = 1.0 / sqrt(1.0 + slope * slope);
	float side = (abs(p.x - mid) - mix(tip, cone.z * 0.5, up)) * lean; // 0 = the inside of the cone

	// --- The server: a round glass pot with a neck, behind its handle. ---
	float sx = p.x - server.x - server.z * 0.5;
	float down = clamp((p.y - server.y) / server.w, 0.0, 1.0);
	float wide = server.z * 0.5 - 24.0 * smoothstep(0.24, 0.0, down) - 14.0 * pow(smoothstep(0.86, 1.0, down), 2.0);
	float x = sx / wide;
	float curve = sqrt(max(1.0 - x * x, 0.0));
	float end = server.y + server.w;
	float body = max(abs(sx) - wide, max(server.y - p.y, p.y - end + 5.0 - 5.0 * curve));
	vec2 grip_at = (p - vec2(server.x + server.z + 1.0, server.y + 88.0)) / vec2(1.0, 1.25);
	float grip = max(abs(length(grip_at) - 36.0) - 5.5, -2.0 - grip_at.x);
	vec3 pale = mix(vec3(0.40, 0.51, 0.48), vec3(0.95, 0.98, 0.92), smoothstep(-1.0, 3.5, 36.0 - length(grip_at) + 3.0 * (b.g - 0.5)) * smoothstep(20.0, -25.0, grip_at.y) * 0.8);
	over(c, pale, 0.90 * cov(grip));
	over(c, vec3(0.62, 0.71, 0.66), cov(body) * (0.16 + 0.30 * pow(min(abs(x), 1.0), 5.0)));
	float surface = end - 9.0 - served;
	float glass_in = max(abs(sx) - wide + 6.0, p.y - end + 14.0 - 5.0 * curve);
	if (served > 1.0) {
		vec3 coffee = vec3(0.21, 0.088, 0.050) * (0.85 + 0.35 * b2.g);
		coffee += vec3(0.46, 0.17, 0.05) * (0.60 * smoothstep(-0.45, -1.0, x) + 0.40 * smoothstep(0.60, 1.0, x)) * (0.6 + 0.6 * b.r);
		coffee += vec3(0.30, 0.11, 0.03) * smoothstep(end - 46.0, end - 8.0, p.y) * (0.5 + b.g);
		over(c, coffee, cov(glass_in) * smoothstep(-0.9, 0.9, p.y - surface));
		float top = (p.y - surface) / 5.0;
		over(c, vec3(0.62, 0.36, 0.18), cov(glass_in) * step(top, 0.0) * smoothstep(0.2, -0.2, abs(top) - curve));
		// Rings where the drops fall.
		float ring = fract(clock * 2.2) * 40.0;
		over(c, vec3(0.93, 0.74, 0.48), dripping * (1.0 - ring / 40.0) * cov(abs(abs(sx) - ring) - 2.5) * cov(abs(p.y - surface + 1.5) - 1.6));
	}
	if (dripping > 0.0) {
		float fall = fract(clock * 2.2);
		vec2 d = p - vec2(mid, mix(foot + 16.0, surface, fall * fall));
		over(c, vec3(0.27, 0.12, 0.06), cov(length(vec2(d.x, d.y > 0.0 ? d.y : d.y * 0.5)) - 5.5));
		over(c, vec3(0.95, 0.72, 0.45), 0.8 * cov(length(d + vec2(1.8, 1.0)) - 1.4));
	}
	float floor_d = max(body, end - 13.0 + 5.0 * curve - p.y);
	vec3 gem = mix(vec3(0.55, 0.64, 0.60), vec3(1.0, 0.96, 0.84), smoothstep(0.35, 0.75, b.r + 0.25 * sin(p.x * 0.09)));
	over(c, mix(gem, vec3(0.62, 0.32, 0.14), 0.45 * step(1.0, served) * smoothstep(0.9, 0.2, abs(x + 0.2))), 0.92 * cov(floor_d));
	vec3 rim = mix(vec3(0.38, 0.48, 0.46), vec3(0.95, 0.97, 0.90), x < 0.0 ? smoothstep(-0.95, -0.985, x) : 0.35 * b.r);
	over(c, rim, 0.88 * cov(max(body, wide - 4.5 - abs(sx))));
	over(c, vec3(0.34, 0.43, 0.41), 0.75 * cov(max(body, end - 2.6 + 5.0 * curve - 5.0 - p.y)));
	float glint = cov(abs(sx + wide - 21.0 + 3.0 * (b.g - 0.5)) - 4.5) * smoothstep(server.y + 38.0, server.y + 60.0, p.y) * smoothstep(end - 24.0, end - 60.0, p.y);
	over(c, vec3(1.0, 0.98, 0.92), glint * (0.35 + 0.40 * b.r));
	glint = cov(abs(sx - wide + 17.0) - 2.2) * smoothstep(server.y + 60.0, server.y + 80.0, p.y) * smoothstep(end - 40.0, end - 80.0, p.y);
	over(c, vec3(1.0, 0.95, 0.84), glint * 0.4);
	// Its collar of walnut.
	float collar = box(p, vec2(mid - 76.0, server.y - 6.0), vec2(mid + 76.0, server.y + 9.0), 5.0);
	over(c, mix(vec3(0.62, 0.35, 0.20), vec3(0.27, 0.12, 0.09), smoothstep(-0.7, 0.9, (p.x - mid) / 76.0 + 0.5 * (b.r - 0.5))), cov(collar));
	over(c, vec3(0.92, 0.68, 0.45), 0.6 * cov(max(abs(p.y - server.y + 3.0) - 1.2, abs(p.x - mid + 14.0) - 50.0)));

	// --- The cone, cut open. ---
	float cut = max(side, max(cone.y - p.y, p.y - foot));
	// The filter, with folds that run to the tip.
	float fan = (p.x - mid) / mix(tip, cone.z * 0.5, clamp(up, 0.0, 1.0));
	vec3 paper = vec3(0.985, 0.950, 0.880) * (0.97 + 0.05 * b.r);
	float fold = abs(fract(fan * 3.5 + 0.5) - 0.5) * 2.0;
	paper *= mix(1.0, 0.90, smoothstep(0.55, 1.0, fold) * smoothstep(0.3, 0.7, up));
	paper *= mix(vec3(1.0), vec3(0.90, 0.83, 0.78), smoothstep(-0.2, -1.0, fan) * 0.75 + 0.35 * smoothstep(0.90, 1.0, up));
	over(c, paper, cov(cut));
	// Paper that was wet is darker over the water.
	over(c, vec3(0.80, 0.66, 0.50), cov(cut) * 0.55 * step(0.012, water_top - bed_top) * smoothstep(water_top + 0.05 + 0.02 * b.g, water_top, up));
	if (water_top - bed_top > 0.003) {
		float wave = sin(fan * 9.0 + clock * 5.0) * mix(1.0, 2.5, pouring);
		float over_y = p.y - (foot - water_top * cone.w) - wave;
		vec3 brew = mix(vec3(0.70, 0.46, 0.27), vec3(0.50, 0.29, 0.16), smoothstep(water_top, bed_top, up)) * (0.94 + 0.16 * b2.g);
		brew += vec3(0.12, 0.09, 0.05) * smoothstep(0.1, -0.9, fan);
		over(c, brew, cov(cut) * smoothstep(-0.9, 0.9, over_y));
		over(c, vec3(1.0, 0.95, 0.84), cov(cut) * 0.9 * cov(abs(over_y - 1.0) - 1.6));
	}
	// The bed of coffee: grains, with light on the left.
	float hill = p.y - (foot - bed_top * cone.w) - 1.5 * sin(fan * 6.0) - 2.5 * (b.g - 0.5);
	vec3 bed = mix(vec3(0.335, 0.185, 0.110), vec3(0.165, 0.080, 0.050), smoothstep(-0.8, 0.9, fan + 0.5 * (b2.g - 0.5)));
	bed *= 0.62 + 0.62 * (0.6 * noise(p / 4.6) + 0.4 * noise(p.yx / 2.3 + 7.0));
	bed += vec3(0.16, 0.09, 0.05) * smoothstep(9.0, 0.0, hill);
	over(c, bed, cov(cut) * smoothstep(-1.0, 1.0, hill));
	if (bubbling > 0.02) {
		float half_w = mix(tip, cone.z * 0.5, bed_top) * 0.85;
		int many = int(bubbling * 14.0 + 0.5);
		for (int i = 0; i < 14; i++) {
			if (i < many) {
				float pop = fract(clock * 0.9 + float(i) * 0.37);
				vec2 d = p - vec2(mid + (fract(float(i) * 0.618) * 2.0 - 1.0) * half_w, foot - bed_top * cone.w - 2.0 - pop * 6.0);
				float r = 3.0 + 6.0 * pop;
				over(c, mix(vec3(0.74, 0.52, 0.33), vec3(1.0, 0.90, 0.72), smoothstep(r, 0.0, length(d + vec2(r * 0.35)))), (1.0 - pop * 0.7) * cov(length(d) - r));
			}
		}
	}
	// The stream: clear and warm, with dark edges.
	if (pouring > 0.0) {
		float d = abs(p.x - mid - stream_x - 1.2 * sin(p.y * 0.08 - clock * 14.0));
		float reach = foot - max(water_top, bed_top) * cone.w - p.y;
		vec3 water = mix(vec3(0.98, 0.99, 0.95), vec3(0.36, 0.50, 0.47), smoothstep(1.0, 4.2, d));
		over(c, water, cov(d - 4.4) * smoothstep(-1.0, 1.0, reach) * step(cone.y - 28.0, p.y));
	}
	// The ceramic wall: lit on the left, round at the rim.
	float wall = max(max(-side, side - 11.0), max(cone.y - 3.0 - p.y, p.y - foot - 3.0));
	wall = min(wall, length(vec2(side - 5.5, p.y - cone.y + 1.0)) - 7.5);
	float across = clamp(side / 11.0, 0.0, 1.0);
	float light = p.x < mid ? mix(0.35, 1.0, smoothstep(0.35, 0.8, across)) : mix(0.65, 0.12, across);
	light += 0.30 * (texture(brush, vec2(p.y / 190.0, side / 60.0)).r - 0.5);
	over(c, light < 0.5 ? mix(TEAL_DARK, TEAL, light * 2.0) : mix(TEAL, TEAL_LIGHT, light * 2.0 - 1.0), cov(wall));
	// Its foot, a plate that lies on the server.
	float plate = min(box(p, vec2(mid - 88.0, foot), vec2(mid + 88.0, foot + 13.0), 6.0), box(p, vec2(mid - 44.0, foot - 3.0), vec2(mid + 44.0, foot + 20.0), 4.0));
	light = clamp(0.80 - 0.40 * (p.x - mid) / 88.0 - (p.y - foot) / 22.0 + 0.3 * (b.r - 0.5), 0.0, 1.0);
	over(c, light < 0.5 ? mix(TEAL_DARK, TEAL, light * 2.0) : mix(TEAL, TEAL_LIGHT, light * 2.0 - 1.0), cov(plate));
	COLOR = c;
}
