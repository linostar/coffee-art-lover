shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
#include "res://scripts/stations/ice/ice.gdshaderinc"
// The glass of the build station with the drink, the ice and the stream. Heights are 0 (bottom) to 1 (full).
// Each layer has a colour and a top. Its lower border is soft and moves slowly, so the
// upper layer sinks into the lower one in thin fingers. The station sets the levels from its rules.

uniform vec4 glass = vec4(230.0, 250.0, 460.0, 630.0); // the inside: left, top, right, bottom, in stage units
uniform vec4 area = vec4(212.0, 190.0, 266.0, 480.0);  // the quad: left, top, width, height
uniform int count = 0;
uniform float tops[6];
uniform float blends[6];
uniform vec4 tints[6];
uniform float crema = 0.0;
uniform float stir = 0.0;
uniform vec4 surface = vec4(0.42, 0.24, 0.15, 1.0); // the line at the top of the drink
uniform int cube_count = 0;
uniform vec3 cubes[15];       // centre in stage units, angle
uniform float stream = 0.0;   // half width, 0 = none
uniform vec4 stream_tint = vec4(1.0);

const float CUBE = 29.0;
const float WALL = 9.0;
const float FLOOR = 24.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = area.xy + UV * area.zw;
	vec2 size = glass.zw - glass.xy;
	vec2 at = (p - glass.xy) / size;
	float height = 1.0 - at.y;
	float mid = (glass.x + glass.z) * 0.5;
	float x = (p.x - mid) / (size.x * 0.5);
	float curve = sqrt(max(1.0 - x * x, 0.0));
	vec4 b = texture(brush, p / 190.0);
	vec4 b2 = texture(brush, vec2(p.x / 150.0 + 0.3, p.y / 130.0 - TIME * 0.006));
	vec4 c = vec4(0.0);

	// The empty glass: a thin warm veil and the far rim.
	float outer = size.x * 0.5 + WALL;
	float body = max(abs(p.x - mid) - outer, max(glass.y - 14.0 - p.y, p.y - glass.w - FLOOR + 9.0 * pow(min(abs(p.x - mid) / outer, 1.0), 8.0)));
	over(c, vec3(0.52, 0.60, 0.56), cov(body) * (0.07 + 0.20 * pow(min(abs(x), 1.0), 5.0)));
	float rim_y = glass.y - 14.0;
	over(c, vec3(0.45, 0.52, 0.50), cov(abs(p.y - rim_y + 5.0 * curve) - 1.4) * step(abs(x), 1.0) * 0.7);

	// The inside of the glass, with round corners at the floor.
	vec2 low = vec2(abs(p.x - mid) - size.x * 0.5 + 24.0, 24.0 - (glass.w - p.y));
	float inside = max(length(max(low, vec2(0.0))) - 24.0, abs(p.x - mid) - size.x * 0.5);

	float level = count > 0 ? tops[count - 1] : 0.0;
	level += (sin(at.x * 7.0 + TIME * 1.7) * 0.002 + sin(at.x * 21.0 - TIME * 8.0) * 0.006 * stir) * step(0.001, level);
	float level_y = glass.w - level * size.y;
	// Tall, thin noise: the fingers of the upper liquid.
	float drift = noise(vec2(at.x * 7.0, height * 5.0 + TIME * 0.10)) * 0.65
			+ noise(vec2(at.x * 17.0 + 9.0, height * 8.0 + TIME * 0.17)) * 0.35 - 0.5;
	vec4 color = tints[0];
	for (int i = 1; i < 6; i++) {
		if (i < count) {
			float soft = blends[i];
			float upper = smoothstep(-soft, soft, height - tops[i - 1] + drift * soft * 2.0);
			// Coffee and milk meet in caramel, not in grey.
			float caramel = 4.0 * upper * (1.0 - upper) * length(color.rgb - tints[i].rgb);
			color = mix(color, tints[i], upper);
			color.rgb += caramel * vec3(0.19, 0.05, -0.07);
		}
	}
	// The light of the morning in it. Dark coffee glows red where the light comes through, milk is
	// warm in the shade, water is clear.
	float dark = 1.0 - smoothstep(0.10, 0.45, dot(color.rgb, vec3(0.35, 0.5, 0.15)));
	float sun = 0.5 - 0.5 * x;
	vec3 wet = color.rgb * (0.94 + 0.03 * b2.r + 0.12 * b2.g);
	wet *= mix(vec3(0.80, 0.68, 0.62), vec3(1.05, 1.03, 1.0), smoothstep(0.0, 0.55, sun));
	wet = mix(wet, color.rgb * vec3(0.55, 0.50, 0.50), dark * 0.6);
	wet += dark * vec3(0.36, 0.13, 0.04) * (0.60 * smoothstep(-0.50, -1.0, x) + 0.45 * smoothstep(0.60, 1.0, x)) * (0.6 + 0.6 * b.r);
	float clear = smoothstep(0.95, 0.6, color.a);
	wet = mix(wet, color.rgb, clear * 0.6);
	// Light bends in clear water: soft slanted bands, and a bright floor.
	wet = mix(wet, vec3(1.0, 0.98, 0.90), clear * 0.40 * smoothstep(0.45, 0.75, texture(brush, vec2((p.x + p.y * 0.5) / 210.0, p.y / 420.0 + TIME * 0.01)).g));
	wet = mix(wet, vec3(0.42, 0.50, 0.44), clear * 0.45 * pow(min(abs(x), 1.0), 5.0));
	float wetness = cov(inside) * smoothstep(-0.9, 0.9, p.y - level_y) * step(0.001, level);
	over(c, wet, color.a * wetness);

	// The ice. Under the surface it takes the colour of the drink.
	float near = 1e6;
	vec2 cube_at = vec2(0.0);
	float turn = 0.0;
	float number = 0.0;
	for (int i = 0; i < cube_count; i++) {
		vec2 q = p - cubes[i].xy;
		if (dot(q, q) < 1800.0) {
			float s = sin(cubes[i].z); float k = cos(cubes[i].z);
			q = vec2(k * q.x + s * q.y, k * q.y - s * q.x);
			vec2 e = abs(q) - CUBE + 11.0;
			float d = length(max(e, vec2(0.0))) + min(max(e.x, e.y), 0.0) - 11.0;
			if (d < near) { near = d; cube_at = q; turn = cubes[i].z; number = float(i); }
		}
	}
	if (near < 1.0) {
		vec2 e = abs(cube_at) - CUBE + 11.0;
		vec2 way = (max(e.x, e.y) < 0.0 ? (e.x > e.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0)) : normalize(max(e, vec2(0.0)) + 0.001)) * sign(cube_at);
		way = vec2(cos(turn) * way.x - sin(turn) * way.y, sin(turn) * way.x + cos(turn) * way.y);
		vec4 ice = ice_look(near, way, cube_at + number * vec2(61.0, 37.0), 20.0, 0.34);
		float under = wetness * color.a;
		// In milk only a cold light shows, in coffee it is amber.
		ice.rgb = mix(ice.rgb, vec3(0.84, 0.94, 0.95), 0.62 * under * (1.0 - dark));
		vec3 drowned = mix(ice.rgb, wet, 0.45) + dark * vec3(0.16, 0.08, 0.02);
		over(c, mix(ice.rgb, drowned, under), ice.a * mix(0.86, 0.72, under) * cov(inside));
	}

	// The crema: golden, marbled, with a soft lower edge.
	float foam_depth = 0.045 + drift * 0.012;
	float k = clamp((level - height) / 0.045, 0.0, 1.0);
	vec3 foam = mix(vec3(0.86, 0.58, 0.24), vec3(0.60, 0.33, 0.13), smoothstep(0.42, 0.72, b2.r) * 0.65);
	foam = mix(foam, vec3(0.99, 0.85, 0.56), 0.75 * smoothstep(0.55, 0.05, k) * (0.5 + 0.7 * b.r));
	foam *= 1.06 - 0.20 * smoothstep(-0.5, 1.0, x);
	over(c, foam, crema * wetness * smoothstep(level - foam_depth - 0.004, level - foam_depth + 0.012, height));
	// The surface, seen a little from above. Its front edge is the level of the rules: a dark line that
	// climbs a little at the walls, as a real drink does, with a light edge under it. So it is clear on
	// each drink, and it does not look like the straight lines of the mark.
	if (level > 0.001) {
		float top = (p.y - level_y) / 5.5;
		vec3 shine = mix(mix(wet, vec3(1.0, 0.98, 0.90), 0.45), vec3(0.96, 0.77, 0.45) * (0.9 + 0.2 * b2.r), crema);
		over(c, shine, 0.95 * cov(inside) * step(top, 0.0) * smoothstep(0.2, -0.2, abs(top) - curve));
		float line = p.y - level_y + 6.0 * pow(min(abs(x), 1.0), 18.0);
		over(c, mix(wet, vec3(1.0, 0.96, 0.84), 0.65), 0.8 * cov(inside) * cov(abs(line - 3.4) - 1.2));
		over(c, surface.rgb * (0.94 + 0.12 * b2.r), cov(inside) * cov(abs(line) - 2.0));
	}

	// The stream falls in front of the ice, and gets thinner.
	if (stream > 0.0 && p.y < level_y + 3.0) {
		float part = clamp((p.y - glass.y + 52.0) / max(level_y - glass.y + 52.0, 1.0), 0.0, 1.0);
		float sx = p.x - mid - sin(part * 7.0 - TIME * 11.0) * 1.8 * part;
		float wide = stream * (1.0 - 0.35 * part);
		vec3 paint = stream_tint.rgb * (0.78 + 0.34 * (1.0 - smoothstep(-0.7, 0.9, sx / wide))) * (0.94 + 0.14 * b2.r);
		paint = mix(paint, vec3(1.0, 0.95, 0.80), 0.55 * smoothstep(0.32, 0.0, abs(sx / wide + 0.35)));
		// Clear water shows by its edges.
		float thin = smoothstep(0.95, 0.6, stream_tint.a);
		paint = mix(paint, vec3(0.44, 0.53, 0.47), thin * 0.75 * smoothstep(0.35, 0.95, abs(sx / wide)));
		over(c, paint, mix(1.0, 0.72, thin) * cov(abs(sx) - wide) * smoothstep(-2.0, 2.0, p.y - glass.y + 52.0));
	}

	// The thick floor with caught light, the walls, the front rim, two touches of light.
	float base = max(body, -(length(max(low, vec2(0.0))) - 24.0));
	base = max(base, glass.w - 26.0 - p.y);
	vec3 gem = mix(vec3(0.55, 0.64, 0.60), vec3(1.0, 0.96, 0.84), smoothstep(0.35, 0.75, b.r + 0.25 * sin(p.x * 0.07)));
	gem = mix(gem, color.rgb * 1.15, 0.45 * step(0.02, level) * color.a * smoothstep(0.95, 0.2, abs(x + 0.15)));
	over(c, gem, cov(base) * 0.92);
	over(c, vec3(0.34, 0.42, 0.40), cov(max(body, abs(p.y - glass.w - FLOOR + 3.0) - 2.0)) * 0.65);
	float wall = max(abs(abs(p.x - mid) - outer + WALL * 0.5) - WALL * 0.5, max(rim_y - p.y, p.y - glass.w + 2.0));
	float across = (abs(p.x - mid) - size.x * 0.5) / WALL;
	vec3 side = mix(vec3(0.42, 0.51, 0.48), vec3(0.95, 0.97, 0.90), x < 0.0 ? smoothstep(0.30, 0.75, across) : 0.45 * b.r * smoothstep(0.8, 0.3, across));
	over(c, side, cov(wall) * 0.82);
	over(c, vec3(1.0, 0.98, 0.92), cov(abs(p.y - rim_y - 5.0 * curve + 1.0) - 1.6) * step(abs(x), 1.05) * (0.60 + 0.40 * smoothstep(0.3, -0.7, x)));
	float glint = cov(abs(p.x - glass.x - 20.0 + 3.0 * (b.g - 0.5)) - 5.5) * smoothstep(glass.y + 14.0, glass.y + 40.0, p.y) * smoothstep(glass.w - 30.0, glass.w - 90.0, p.y);
	over(c, vec3(1.0, 0.98, 0.92), glint * (0.24 + 0.36 * b.r));
	glint = cov(abs(p.x - glass.z + 16.0 + 3.0 * (b.g - 0.5)) - 2.5) * smoothstep(glass.y + 50.0, glass.y + 90.0, p.y) * smoothstep(glass.w - 60.0, glass.w - 120.0, p.y);
	over(c, vec3(1.0, 0.94, 0.82), glint * 0.36);
	COLOR = c;
}
