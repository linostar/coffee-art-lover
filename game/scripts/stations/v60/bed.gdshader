shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The cone from above: paper wall, dry crumbs, wet coffee, bubbles, holes and ripples.
// Each state has its own texture, so it can be read without colour.

uniform sampler2D bed : filter_linear, repeat_disable; // V60Brew.picture()
uniform float level; // 1 = the water is at the line
uniform float clock;
uniform vec2 stream;
uniform float pouring;
uniform float reveal; // 1 = show the coffee that gave no taste

const float VIEW = 560.0 / 225.0; // the rectangle in bed units, 2 = the coffee only
const vec3 PAPER = vec3(0.992, 0.955, 0.880);
const vec3 DRY = vec3(0.70, 0.48, 0.30);
const vec3 WET = vec3(0.235, 0.110, 0.062);
const vec3 TEAL_DARK = vec3(0.157, 0.271, 0.267);
const vec3 TEAL = vec3(0.294, 0.463, 0.427);
const vec3 WATERY = vec3(0.80, 0.66, 0.48);

// A smooth (cubic B-spline) read of the coarse grid, so that its squares do not show.
vec4 read_bed(vec2 uv) {
	vec2 grid = vec2(textureSize(bed, 0));
	vec2 at = uv * grid - 0.5;
	vec2 cell = floor(at);
	vec2 f = at - cell;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 low = w0 + w1;
	vec2 high = 1.0 - low;
	vec2 a = (cell - 0.5 + w1 / low) / grid;
	vec2 b = (cell + 1.5 + w3 / high) / grid;
	return (texture(bed, a) * low.x + texture(bed, vec2(b.x, a.y)) * high.x) * low.y
			+ (texture(bed, vec2(a.x, b.y)) * low.x + texture(bed, b) * high.x) * high.y;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distance to the nearest of some random points (x) and a random number of that point (y).
vec2 crumbs(vec2 p) {
	vec2 cell = floor(p);
	vec2 best = vec2(9.0, 0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 at = cell + vec2(float(x), float(y));
			vec2 h = hash2(at);
			float d = distance(p, at + h);
			if (d < best.x) {
				best = vec2(d, h.x);
			}
		}
	}
	return best;
}

void fragment() {
	vec2 p = (UV - 0.5) * VIEW;
	float r = length(p);
	float angle = atan(p.y, p.x);

	vec4 stroke = texture(brush, p * 1.15);
	// The light comes from the upper left, so the inside of a cone is bright at the lower right.
	float sun = dot(p / max(r, 0.001), vec2(0.72, 0.69));

	// Paper wall with folds. The water leaves a wet ring that shows how high it is.
	vec3 wall = PAPER * (0.90 + 0.10 * smoothstep(0.98, 1.2, r));
	wall *= mix(vec3(0.80, 0.71, 0.66), vec3(1.0), smoothstep(-1.0, 0.45, sun));
	// Each fold has a sunny and a shaded side.
	float fold = sin(angle * 36.0);
	wall *= 1.0 + (0.055 * fold + 0.03 * smoothstep(0.75, 1.0, fold)) * smoothstep(0.97, 1.10, r);
	wall *= 0.97 + 0.05 * stroke.r;
	float shore = 1.0 + 0.13 * level + 0.006 * sin(angle * 9.0 + clock * 2.0);
	wall = mix(wall, vec3(0.64, 0.43, 0.26), (1.0 - smoothstep(shore - 0.01, shore + 0.01, r)) * 0.85 * step(0.02, level));

	// A small bend, because a smooth edge on the grid is still an octagon.
	vec2 bend = 0.018 * (sin(p.yx * vec2(13.0, 11.0) + 1.0) + sin(p.yx * vec2(29.0, 31.0)));
	vec4 state = read_bed(clamp(p + bend, -1.0, 1.0) * 0.5 + 0.5);
	vec2 grain = crumbs(p * 17.0);
	float wet = smoothstep(0.35, 0.6, state.r + (grain.y - 0.5) * 0.25);

	vec3 dry = DRY * (0.78 + 0.40 * grain.y) * (1.12 - 0.55 * grain.x);
	dry = mix(dry, dry * 1.35 + 0.05, state.a);
	dry *= 1.0 - 0.35 * state.a * (1.0 - state.a) * 4.0;

	// Wet coffee is smooth and shines. Standing water makes it lighter and moves the shine.
	float flowing = 0.5 + 0.25 * sin(p.x * 11.0 + sin(p.y * 8.0 + clock * 0.9) * 1.6 + clock * 0.6)
			+ 0.25 * sin(p.y * 13.0 + sin(p.x * 6.0 - clock * 0.7) * 1.9 - clock * 0.5);
	vec3 soaked = WET * (0.92 + 0.22 * grain.y);
	soaked = mix(soaked, vec3(0.42, 0.25, 0.15), 0.55 * clamp(level, 0.0, 1.0));
	soaked += 0.05 * smoothstep(0.65, 1.0, flowing) * (0.3 + clamp(level, 0.0, 1.0));

	float gas = state.b;
	if (gas > 0.01) {
		vec2 foam = crumbs(p * 8.0 + 0.15 * sin(vec2(clock * 1.3, clock * 1.7)));
		float size = 0.62 * sqrt(gas) * (0.55 + 0.45 * sin(clock * 3.0 + foam.y * 40.0));
		float bubble = 1.0 - smoothstep(size - 0.05, size, foam.x);
		float rim = bubble * smoothstep(size - 0.16, size - 0.06, foam.x);
		soaked = mix(soaked, vec3(0.62, 0.42, 0.27), bubble * 0.7);
		soaked = mix(soaked, vec3(0.90, 0.76, 0.58), rim * 0.8);
	}

	vec3 coffee = mix(dry, soaked, wet);

	// The bed is a shallow bowl in the morning light, painted with a broad brush.
	coffee *= mix(vec3(0.74, 0.68, 0.70), vec3(1.10, 1.05, 0.98), smoothstep(-0.95, 0.75, dot(p, vec2(0.72, 0.69)) + 0.35 * (stroke.g - 0.5)));
	coffee *= 0.90 + 0.18 * stroke.r;
	// A soft shine, where wet coffee mirrors the window.
	coffee += wet * vec3(0.075, 0.052, 0.032) * smoothstep(0.55, 0.0, length((p - vec2(-0.38, -0.42)) * vec2(1.0, 1.5))) * smoothstep(0.35, 0.65, stroke.g);

	// A hole: pale water with rings and a dark edge.
	float hole = smoothstep(0.42, 0.56, state.g);
	float lines = 0.5 + 0.5 * sin(state.g * 26.0);
	coffee = mix(coffee, WATERY * (0.78 + 0.30 * lines), hole * 0.9);
	coffee *= 1.0 - 0.5 * hole * (1.0 - hole) * 4.0;

	// Ripples run away from the stream.
	float far = distance(p, stream);
	float ring = smoothstep(0.75, 1.0, sin(far * 42.0 - clock * 13.0));
	coffee += pouring * ring * 0.16 * wet * (1.0 - smoothstep(0.05, 0.42, far));

	// After "Done": the good coffee goes back, and a light line goes around the lost coffee.
	float good = min(state.r - 0.5, 0.49 - state.g);
	float edge = 1.0 - smoothstep(0.03, 0.055, abs(good));
	coffee = mix(coffee, coffee * 0.55, reveal * smoothstep(-0.02, 0.02, good));
	coffee = mix(coffee, vec3(1.0, 0.98, 0.9), reveal * edge * (0.75 + 0.25 * sin(clock * 4.0)));

	vec3 color = mix(coffee, wall, smoothstep(0.985, 1.0, r));
	color *= 1.0 - 0.25 * smoothstep(0.90, 0.99, r) * (1.0 - smoothstep(0.99, 1.04, r));
	float border = smoothstep(1.20, 1.21, r);
	// The inside of the ceramic rim. Its outside is baked (tools/paint/under_v60.gdshader).
	color = mix(color, mix(TEAL_DARK, TEAL * 1.15, smoothstep(-0.7, 0.9, sun)) * (0.94 + 0.12 * stroke.r), border);
	COLOR = vec4(color, 1.0 - smoothstep(1.232, 1.242, r));
}
