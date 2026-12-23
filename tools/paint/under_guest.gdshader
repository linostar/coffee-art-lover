shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://paint.gdshaderinc"
// The customers, from the head to the waist. (0, 0) is the middle of the counter edge, up is minus.
// Moods: 0 waits, 1 drinks, 2 pleased, 3 delighted. Moods 2 and 3 are only the crop with the
// face, which lies over mood 0 (Customer.FACES has the same places).
uniform int who = 0;   // 0 Rosa, 1 Theo, 2 Mei, 3 Emil, 4 Amara
uniform int mood = 0;
uniform int iced = 0;  // 1: in mood 1 the drink is in a glass
// BAKE guest_rosa -190 -440 380 460 fine=0.62 who=0 mood=0
// BAKE guest_rosa_sip -190 -440 380 460 fine=0.62 who=0 mood=1
// BAKE guest_rosa_sip_glass -190 -440 380 460 fine=0.62 who=0 mood=1 iced=1
// BAKE guest_rosa_pleased -190 -440 380 460 fine=0.62 who=0 mood=2 crop=-78,-318,142,132
// BAKE guest_rosa_happy -190 -440 380 460 fine=0.62 who=0 mood=3 crop=-78,-318,142,132
// BAKE guest_theo -190 -440 380 460 fine=0.62 who=1 mood=0
// BAKE guest_theo_sip -190 -440 380 460 fine=0.62 who=1 mood=1
// BAKE guest_theo_sip_glass -190 -440 380 460 fine=0.62 who=1 mood=1 iced=1
// BAKE guest_theo_pleased -190 -440 380 460 fine=0.62 who=1 mood=2 crop=-56,-386,126,144
// BAKE guest_theo_happy -190 -440 380 460 fine=0.62 who=1 mood=3 crop=-56,-386,126,144
// BAKE guest_mei -190 -440 380 460 fine=0.62 who=2 mood=0
// BAKE guest_mei_sip -190 -440 380 460 fine=0.62 who=2 mood=1
// BAKE guest_mei_sip_glass -190 -440 380 460 fine=0.62 who=2 mood=1 iced=1
// BAKE guest_mei_pleased -190 -440 380 460 fine=0.62 who=2 mood=2 crop=-38,-318,114,112
// BAKE guest_mei_happy -190 -440 380 460 fine=0.62 who=2 mood=3 crop=-38,-318,114,112
// BAKE guest_emil -190 -440 380 460 fine=0.62 who=3 mood=0
// BAKE guest_emil_sip -190 -440 380 460 fine=0.62 who=3 mood=1
// BAKE guest_emil_sip_glass -190 -440 380 460 fine=0.62 who=3 mood=1 iced=1
// BAKE guest_emil_pleased -190 -440 380 460 fine=0.62 who=3 mood=2 crop=-62,-380,132,116
// BAKE guest_emil_happy -190 -440 380 460 fine=0.62 who=3 mood=3 crop=-62,-380,132,116
// BAKE guest_amara -190 -440 380 460 fine=0.62 who=4 mood=0
// BAKE guest_amara_sip -190 -440 380 460 fine=0.62 who=4 mood=1
// BAKE guest_amara_sip_glass -190 -440 380 460 fine=0.62 who=4 mood=1 iced=1
// BAKE guest_amara_pleased -190 -440 380 460 fine=0.62 who=4 mood=2 crop=-72,-344,134,144
// BAKE guest_amara_happy -190 -440 380 460 fine=0.62 who=4 mood=3 crop=-72,-344,134,144

const vec3 LASH = vec3(0.150, 0.075, 0.055);
const vec3 LINEN = vec3(0.955, 0.895, 0.790);
const vec3 GOLD = vec3(0.830, 0.590, 0.230);

vec3 flesh(vec3 skin, float t) { return ramp(skin * vec3(0.66, 0.47, 0.46), skin, mix(skin, vec3(1.0, 0.88, 0.70), 0.42), t); }
// A shadow that a shape throws on what is under it, down and to the right.
void under(inout vec4 c, float d, float soft, float amount) { shade(c.rgb, amount * smoothstep(soft, -soft * 0.5, d)); }
// Shoulder, elbow, cuff. The cuff is flat.
float arm(vec2 p, vec2 a, vec2 b, vec2 e, vec3 r) { return smin(limb(p, a, b, r.x, r.y), max(limb(p, b, e, r.y, r.z), dot(p - e, normalize(e - b)) - 5.0), 7.0); }
// Only the light of a coat: a tall body with round shoulders, without the inner edges of its parts.
float chest(vec2 p, float half_width, float top) { return form(box(p, vec2(-half_width, top), vec2(half_width, 400.0), half_width * 0.62), half_width * 0.60); }
// Small tight curls. `cell` is their size.
vec3 coils(vec3 hair, vec3 shine, vec2 p, float cell, float t) {
	vec2 g = floor(p / cell); float near = 9.0; float up = 0.0;
	for (int i = 0; i < 9; i++) {
		vec2 k = g + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0);
		vec2 d = p / cell - k - 0.15 - 0.7 * vec2(hash(k), hash(k + 31.0));
		float l = length(d); if (l < near) { near = l; up = -d.x - d.y; }
	}
	return ramp(hair * vec3(0.45, 0.40, 0.45), hair, shine, clamp(t * 0.62 + 0.38 * up + 0.34 * smoothstep(0.75, 0.1, near) - 0.05, 0.0, 1.0));
}
// Cloth: soft folds that run along `dir`.
vec3 folds(vec3 tone, vec2 p, vec2 dir, float amount) {
	vec2 q = vec2(dot(p, vec2(-dir.y, dir.x)), dot(p, dir));
	float f = fbm(vec2(q.x * 0.040, q.y * 0.010) + 7.0);
	return tone * mix(vec3(1.0), vec3(0.70, 0.58, 0.60), 0.75 * amount * smoothstep(0.54, 0.30, f)) * (1.0 + 0.10 * amount * smoothstep(0.50, 0.70, f));
}
// A sleeve from the shoulder `a` over the elbow `b` to `e`. At the shoulder it takes the light
// `body` of the coat, so that the arm grows out of it.
void sleeve(inout vec4 c, vec2 p, vec2 a, vec2 b, vec2 e, vec3 r, vec3 tone, float body, float fold) {
	float d = arm(p, a, b, e, r);
	float free = smoothstep(r.x * 0.35, r.x * 2.1, length(p - a));
	under(c, d - 2.0, 14.0, 0.58 * free);
	vec3 cloth = folds(tone, p, normalize(b - a), fold);
	lay(c, mix(lit(cloth, body), lit(cloth, form(d, r.y * 0.95)), free), d);
	// Creases in the bend.
	for (int i = 0; i < 3; i++) {
		vec2 at = b + normalize(a - b) * (float(i) * 9.0 - 2.0); vec2 q = turn(p, at, atan(b.y - a.y, b.x - a.x) + 1.35 + 0.25 * float(i));
		c.rgb = mix(c.rgb, c.rgb * vec3(0.66, 0.54, 0.58), 0.7 * cov(max(abs(q.y - 0.012 * q.x * q.x) - 1.1, max(abs(q.x + 3.0) - r.y * 0.55, d + 2.0))));
	}
}
vec3 locks(vec3 hair, vec3 shine, float along, float across, float t) {
	float s = fbm(vec2(across * 0.17, along * 0.018));
	return ramp(hair * vec3(0.50, 0.44, 0.50), hair, shine, clamp(t * 0.85 + 1.5 * (s - 0.5), 0.0, 1.0));
}

// Four fingers and a thumb, side = 1: thumb on the right.
void open_hand(inout vec4 c, vec2 p, vec2 at, float a, float side, vec3 skin) {
	vec2 q = turn(p, at, a); q.x *= side;
	float d = oval(q, vec2(0.0, 2.0), vec2(15.5, 17.0));
	float gaps = 99.0;
	for (int i = 0; i < 4; i++) {
		float k = float(i) - 1.5;
		float f = limb(q, vec2(k * 7.4, -6.0), vec2(k * 11.0, -37.0 + 4.0 * k * k - 1.5 * k), 5.2, 4.7);
		gaps = min(gaps, abs(f)); d = min(d, f);
	}
	d = min(d, limb(q, vec2(10.0, 8.0), vec2(27.0, -9.0), 6.4, 5.0));
	lay(c, flesh(skin, form(d, 9.0)), d);
	lay(c, skin * vec3(0.72, 0.50, 0.46), max(abs(length(q - vec2(13.0, -9.0)) - 17.0) - 0.8, max(q.x - 5.0, q.y - 4.0)));
}
// A closed hand with finger lines. The knuckles look to `a`.
void fist(inout vec4 c, vec2 p, vec2 at, float a, vec2 r, vec3 skin) {
	vec2 q = turn(p, at, a);
	float d = box(q, -r, r, min(r.x, r.y) * 0.86);
	under(c, box(q - vec2(2.0, 4.0), -r, r, r.y), 9.0, 0.55);
	lay(c, flesh(skin, form(d, r.y)), d);
	for (int i = 0; i < 3; i++) {
		float x = (float(i) - 1.0) * r.x * 0.48 + r.x * 0.10;
		lay(c, skin * vec3(0.62, 0.42, 0.40), max(abs(q.x - x - 0.06 * q.y * q.y / r.y) - 0.8, abs(q.y - r.y * 0.22) - r.y * 0.52));
	}
}
// The bare skin between a sleeve and the hand. Draw it before the sleeve and the fist.
void wrist(inout vec4 c, vec2 p, vec2 elbow, vec2 hand, vec3 skin) {
	float d = limb(p, mix(elbow, hand, 0.5), hand, 14.5, 10.5);
	under(c, d - 2.0, 9.0, 0.45);
	lay(c, flesh(skin, form(d, 12.0)), d);
}
// An iced latte: milk, coffee on top, ice. Its rim is where the rim of the cup is.
void tumbler(inout vec4 c, vec2 q) {
	float d = smin(taper(q, vec2(0.0, -19.0), 72.0, 27.0, 18.0, 7.0), oval(q, vec2(0.0, -17.0), vec2(27.0, 5.5)), 2.0);
	under(c, d - 2.0, 9.0, 0.6);
	lay(c, lit(vec3(0.780, 0.820, 0.760), 0.35 + 0.5 * tube(q.x / 25.0)), d);
	float drink = max(d + 2.2, max(q.y - 47.0, -oval(q, vec2(0.0, -17.0), vec2(26.0, 7.0))));
	float down = q.y + 3.0 * sin(q.x * 0.25);
	vec3 tone = ramp(vec3(0.470, 0.250, 0.120), vec3(0.800, 0.560, 0.340), vec3(0.970, 0.910, 0.810), smoothstep(-12.0, 34.0, down));
	lay(c, lit(tone, 0.25 + 0.65 * tube(q.x / 25.0)), drink);
	for (int i = 0; i < 3; i++) {
		vec2 k = turn(q, vec2(i == 1 ? 8.0 : -8.0, 0.0 + 12.0 * float(i)), 0.35 - 0.5 * float(i));
		float cube = max(box(k, vec2(-7.0), vec2(7.0), 3.0), drink + 1.0);
		lay(c, mix(c.rgb, vec3(1.0, 0.96, 0.88), 0.38), cube);
		lay(c, mix(c.rgb, vec3(1.0, 0.98, 0.93), 0.6), max(abs(cube + 1.0) - 0.8, k.x + k.y));
	}
	lay(c, vec3(1.0, 0.98, 0.92), abs(oval(q, vec2(0.0, -17.0), vec2(26.0, 5.0))) - 1.0);
	lay(c, vec3(1.0, 0.97, 0.90), limb(q, vec2(-20.0, -4.0), vec2(-15.5, 36.0), 1.7, 1.2));
}
void mug(inout vec4 c, vec2 p, vec2 at, float a) {
	vec2 q = turn(p, at, a);
	if (iced == 1) { tumbler(c, q); return; }
	float ring = abs(length((q - vec2(31.0, 0.0)) * vec2(1.0, 0.85)) - 11.0) - 3.6;
	lay(c, lit(LINEN * 0.92, 0.55 - q.y / 60.0), ring);
	float d = taper(q, vec2(0.0, -20.0), 42.0, 29.0, 21.0, 9.0);
	under(c, d - 2.0, 9.0, 0.6);
	solid(c, LINEN, d, 24.0);
	lay(c, lit(TEAL, tube(q.x / 27.0)), max(d, abs(q.y - 9.0) - 3.2));
	lay(c, vec3(1.0, 0.97, 0.90), max(d, abs(q.y + 18.0) - 1.6));
}

// The face, in a space where the head has a radius of 60. `look` moves it to the side.
struct Face { vec3 skin; vec3 brow; vec3 lips; float look; float gap; float lash; float thick; float age; float nose; };
void features(inout vec4 c, vec2 h, Face f) {
	float in_head = c.a;
	vec3 dark = f.skin * vec3(0.60, 0.40, 0.38);
	vec3 rose = mix(f.skin, vec3(0.86, 0.30, 0.22), 0.62);
	float glad = mood == 0 ? 0.0 : (mood == 3 ? 1.0 : 0.55);
	vec2 m = vec2(f.look, 0.0);
	// Cheeks, and a warm nose.
	c.rgb = mix(c.rgb, rose, (0.46 + 0.22 * glad) * smoothstep(19.0, 3.0, length((h - vec2(f.look - 36.0, 22.0 - 2.0 * glad)) * vec2(1.0, 1.25))));
	c.rgb = mix(c.rgb, rose, (0.40 + 0.22 * glad) * smoothstep(17.0, 3.0, length((h - vec2(f.look + 33.0, 22.0 - 2.0 * glad)) * vec2(1.15, 1.25))));
	c.rgb = mix(c.rgb, rose, 0.28 * smoothstep(12.0, 2.0, length(h - m - vec2(3.0, 13.0))));
	// The nose: light on its bridge, a shadow at the right, one warm line under it.
	c.rgb = mix(c.rgb, dark, 0.35 * smoothstep(5.0, 0.0, abs(h.x - m.x - 8.0 - 0.16 * h.y)) * smoothstep(-8.0, 6.0, h.y) * smoothstep(20.0, 12.0, h.y));
	c.rgb = mix(c.rgb, mix(f.skin, vec3(1.0, 0.92, 0.76), 0.75), 0.75 * smoothstep(5.0, 1.0, length((h - m - vec2(1.0, 9.0 + f.nose * 0.4)) * vec2(1.0, 0.6))));
	float tip = max(abs(length((h - m - vec2(2.5, 11.0 + f.nose)) * vec2(0.92, 1.0)) - 7.4) - 1.3, 13.5 + f.nose - h.y);
	lay(c, dark, tip);
	// Lines of age.
	if (f.age > 0.0) {
		float fold = 99.0;
		for (int i = 0; i < 2; i++) {
			float s = float(i) * 2.0 - 1.0;
			fold = min(fold, limb(h - m, vec2(s * 15.0 + 1.0, 17.0 + f.nose), vec2(s * 25.0 + 1.0, 33.0 + f.nose), 1.0, 0.4));
			fold = min(fold, limb(h - m, vec2(s * (f.gap - 8.0), 11.0), vec2(s * (f.gap + 5.0), 12.5), 0.5, 0.9));
			for (int k = 0; k < 2; k++) { fold = min(fold, limb(h - m, vec2(s * (f.gap + 14.0), float(k) * 5.0 - 3.0), vec2(s * (f.gap + 21.0), float(k) * 9.0 - 6.0), 0.9, 0.4)); }
		}
		c.rgb = mix(c.rgb, dark, 0.55 * f.age * cov(fold));
	}
	for (int i = 0; i < 2; i++) {
		float side = i == 0 ? -1.0 : 1.0;
		vec2 q = h - m - vec2(side * f.gap * (i == 0 ? 1.0 : 0.92), -3.0);
		q.x /= i == 0 ? 1.0 : 0.94;
		c.rgb = mix(c.rgb, dark, 0.22 * smoothstep(17.0, 6.0, length(q * vec2(0.9, 1.2))));
		if (mood == 1 || mood == 3) {
			// Closed: the lids make a smile. While drinking they rest.
			float lid = mood == 3 ? max(abs(length(q - vec2(0.0, 7.5)) - 11.0) - 1.9, q.y - 2.5) : max(abs(length(q - vec2(0.0, -6.0)) - 11.0) - 1.7, 0.5 - q.y);
			lay(c, LASH, lid);
			if (f.lash > 0.0) { lay(c, LASH, mood == 3 ? limb(q, vec2(side * 9.5, 1.0), vec2(side * 14.0, -1.5), 1.5, 0.7) : limb(q, vec2(side * 9.0, 2.0), vec2(side * 13.5, 4.0), 1.5, 0.7)); }
		} else {
			float eye = oval(q, vec2(0.0), vec2(5.6, 7.6));
			if (mood == 2) { eye = smin(eye, 99.0, 0.1); eye = -smin(-eye, 4.6 - q.y - 0.045 * q.x * q.x, 2.5); }
			lay(c, LASH, eye);
			lay(c, vec3(0.42, 0.22, 0.12), max(eye + 1.8, (mood == 2 ? 0.0 : 1.5) - q.y));
			lay(c, vec3(1.0, 0.97, 0.90), disk(q, vec2(1.9, -3.0), 2.0));
			lay(c, LASH, max(abs(length((q - vec2(0.0, 5.5)) * vec2(0.92, 1.0)) - 13.0) - 1.1, q.y + 3.5));
			if (f.lash > 0.0) { lay(c, LASH, limb(q, vec2(side * 9.0, -4.0), vec2(side * 14.0, -8.0), 1.6, 0.7)); }
		}
		float lift = mood == 3 ? 4.0 : (mood == 1 ? 3.0 : 0.0);
		vec2 b = turn(q, vec2(0.0, -19.0 - lift), side * -0.10);
		float brow = max(abs(length(b - vec2(0.0, 25.0)) - 25.0) - f.thick * smoothstep(17.0, 4.0, b.x * -side + 6.0) - 0.5, abs(b.x) - 13.0);
		lay(c, f.brow, max(brow, b.y - 8.0));
	}
	// The mouth.
	vec2 q = h - m - vec2(1.0, 0.0);
	if (mood == 3) {
		float d = max(oval(q, vec2(0.0, 31.0), vec2(18.0, 20.0)), 32.0 + 0.010 * q.x * q.x * -1.0 - q.y + 1.5);
		lay(c, vec3(0.40, 0.11, 0.10), d);
		lay(c, vec3(0.86, 0.42, 0.36), max(d + 2.2, 7.0 - length((q - vec2(0.0, 52.0)) * vec2(0.55, 1.0)) * -1.0 - 16.0));
		lay(c, vec3(1.0, 0.96, 0.88), max(d + 1.6, q.y - 36.5));
	} else if (mood == 2) {
		float line = max(abs(length(q - vec2(0.0, 16.0)) - 23.0) - 1.8 * smoothstep(21.0, 8.0, abs(q.x)) - 1.1, 26.0 - q.y);
		lay(c, mix(f.lips, LASH, 0.35), line);
		c.rgb = mix(c.rgb, f.lips, 0.5 * cov(max(abs(length(q - vec2(0.0, 15.0)) - 27.5) - 2.0, 40.0 - q.y)));
	} else if (mood == 0) {
		float line = max(abs(length(q - vec2(0.0, 13.0)) - 23.0) - 1.5 * smoothstep(17.0, 6.0, abs(q.x)) - 1.0, 29.0 - q.y);
		lay(c, mix(f.lips, LASH, 0.35), line);
		c.rgb = mix(c.rgb, f.lips, 0.5 * cov(max(abs(length(q - vec2(0.0, 12.0)) - 27.5) - 1.9, 37.5 - q.y)));
	}
	c.a = in_head;
}

// Short, round and kind: silver bun, glasses, berry cardigan, both hands on her bag.
vec4 rosa(vec2 p) {
	vec4 c = vec4(0.0);
	vec3 skin = vec3(0.880, 0.640, 0.480); vec3 hair = vec3(0.740, 0.665, 0.600); vec3 shine = vec3(0.985, 0.945, 0.870);
	vec3 wool = vec3(0.600, 0.185, 0.185);
	vec2 h = turn(p, vec2(-6.0, -254.0), -0.06);
	float bun = oval(h, vec2(14.0, -88.0), vec2(29.0, 25.0));
	lay(c, locks(hair, shine, h.y, length(h - vec2(10.0, -84.0)) * 1.5 + h.x * 0.4, form(bun, 26.0)), bun);
	lay(c, lit(TEAL, 0.5), oval(h, vec2(12.0, -65.0), vec2(20.0, 5.5)));
	float back = oval(h, vec2(1.0, -12.0), vec2(70.0, 64.0));
	lay(c, locks(hair, shine, h.y, h.x, form(back, 40.0)), back);
	// Body.
	float neck = box(p, vec2(-30.0, -210.0), vec2(24.0, -150.0), 9.0);
	lay(c, flesh(skin, 0.42), neck);
	float body = smin(oval(p, vec2(0.0, -34.0), vec2(136.0, 144.0)), box(p, vec2(-112.0, -92.0), vec2(112.0, 60.0), 40.0), 24.0);
	lay(c, lit(folds(wool, p, vec2(0.12, 1.0), 0.7), chest(p, 128.0, -172.0)), body);
	float knit = abs(fract(p.x / 9.0 + 0.1 * sin(p.y * 0.3)) - 0.5);
	c.rgb *= mix(vec3(1.0), vec3(0.86, 0.80, 0.82), smoothstep(0.25, 0.5, knit) * cov(body));
	float vee = max(abs(p.x + 3.0) - 36.0 * smoothstep(-52.0, -172.0, p.y) - 1.0, -176.0 - p.y);
	under(c, vee - 5.0, 7.0, 0.45);
	lay(c, lit(folds(LINEN, p, vec2(0.0, 1.0), 0.5), 0.60 - (p.x + 3.0) / 110.0), max(vee, body));
	lay(c, lit(wool * 0.80, 0.5), max(max(abs(vee - 6.0) - 6.0, body), -p.y - 190.0));
	for (int i = 0; i < 2; i++) { float s = float(i) * 2.0 - 1.0; lay(c, lit(LINEN, 0.75 - 0.25 * float(i)), max(oval(turn(p, vec2(-3.0 + s * 22.0, -160.0), s * 0.55), vec2(0.0), vec2(21.0, 13.0)), -178.0 - p.y)); }
	under(c, oval(p, vec2(0.0, -196.0), vec2(56.0, 30.0)), 14.0, 0.55);
	for (int i = 0; i < 9; i++) { float a = 0.25 + float(i) * 0.33; vec2 at = vec2(-3.0 + cos(a) * 25.0, -170.0 + sin(a) * 22.0); under(c, disk(p, at + 1.5, 5.0), 3.0, 0.5); lay(c, lit(TEAL * 1.15, 0.95 - 0.08 * float(i)), disk(p, at, 5.0)); }
	// Head.
	float ear = oval(h, vec2(-62.0, 8.0), vec2(9.0, 14.0));
	lay(c, flesh(skin, 0.45), ear); lay(c, GOLD, disk(h, vec2(-63.0, 24.0), 4.0));
	float head = smin(oval(h, vec2(0.0, -6.0), vec2(62.0, 58.0)), oval(h, vec2(2.0, 24.0), vec2(53.0, 37.0)), 20.0);
	lay(c, flesh(skin, form(head, 52.0)), head);
	Face f = Face(skin, hair * 0.72, vec3(0.70, 0.26, 0.22), 7.0, 24.0, 0.0, 1.9, 1.0, 0.0);
	features(c, h, f);
	// Round glasses with a glint.
	vec3 wire = vec3(0.50, 0.25, 0.12);
	for (int i = 0; i < 2; i++) {
		vec2 g = vec2(i == 0 ? -18.0 : 30.0, -2.0);
		c.rgb = mix(c.rgb, vec3(1.0, 0.97, 0.88), 0.16 * cov(disk(h, g, 18.0)) + 0.35 * cov(max(disk(h, g, 15.5), abs(h.x + h.y * 0.7 - g.x + 9.0) - 2.5)));
		lay(c, wire, abs(disk(h, g, 18.5)) - 1.7);
	}
	lay(c, wire, max(abs(length(h - vec2(6.0, 3.0)) - 7.0) - 1.4, h.y + 0.5));
	lay(c, wire, seg(h, vec2(-36.0, -4.0), vec2(-60.0, -1.0), 1.5));
	// Hair in two soft waves from a parting.
	float wave = max(head - 9.0, -min(oval(h, vec2(9.0, 24.0), vec2(52.0, 60.0)), oval(h, vec2(4.0, 48.0), vec2(82.0, 52.0))));
	lay(c, locks(hair, shine, h.x * 0.6 + h.y, length(h - vec2(-20.0, 40.0)), clamp(0.72 - h.x / 150.0 - (h.y + 30.0) / 200.0, 0.0, 1.0)), wave);
	// The bag, the arms, the hands.
	float strap = max(abs(length((p - vec2(0.0, -58.0)) * vec2(1.0, 0.9)) - 27.0) - 4.0, p.y + 54.0);
	lay(c, lit(TERRA, 0.5), strap);
	float bag = taper(p, vec2(0.0, -58.0), 80.0, 50.0, 62.0, 13.0);
	under(c, bag - 3.0, 16.0, 0.6);
	solid(c, vec3(0.330, 0.500, 0.450), bag, 34.0);
	lay(c, lit(vec3(0.260, 0.420, 0.385), form(bag, 34.0)), max(bag, p.y + 34.0 - 0.004 * p.x * p.x));
	lay(c, GOLD, oval(p, vec2(0.0, -32.0), vec2(8.0, 6.0))); lay(c, mix(GOLD, PAPER, 0.7), oval(p, vec2(-2.0, -34.0), vec2(3.0, 2.0)));
	bool sips = mood == 1;
	vec2 sip = vec2(2.0, -211.0);
	for (int i = 0; i < 2; i++) {
		float s = i == 0 ? -1.0 : 1.0;
		vec2 elbow = sips ? vec2(s * 122.0, -84.0) : vec2(s * 132.0, -40.0);
		vec2 hand = sips ? sip + vec2(s * 32.0, 16.0) : vec2(s * 21.0, -60.0);
		if (i == 1 && sips) { mug(c, p, sip, 0.0); }
		vec2 cuff = mix(elbow, hand, 0.78);
		if (sips) { wrist(c, p, elbow, hand, skin); }
		sleeve(c, p, vec2(s * 96.0, -108.0), elbow, cuff, vec3(35.0, 29.0, 19.0), wool, chest(p, 128.0, -172.0), 0.6);
		lay(c, lit(wool * 0.80, 0.55), box(turn(p, cuff, atan(hand.y - elbow.y, hand.x - elbow.x)), vec2(-6.0, -19.0), vec2(9.0, 19.0), 7.0));
		if (sips) { fist(c, p, hand, s * -1.1, vec2(17.0, 12.0), skin); } else { fist(c, p, hand, s * 0.35, vec2(22.0, 13.0), skin); }
	}
	return c;
}

// Large and calm: beard, headphones, a work jacket with rolled sleeves, arms on the counter.
vec4 theo(vec2 p) {
	vec4 c = vec4(0.0);
	vec3 skin = vec3(0.430, 0.250, 0.165); vec3 hair = vec3(0.150, 0.098, 0.088); vec3 shine = vec3(0.420, 0.290, 0.225);
	vec3 coat = vec3(0.215, 0.375, 0.375);
	vec2 h = turn(p, vec2(4.0, -318.0), 0.03) / 1.02;
	float neck = box(p, vec2(-33.0, -285.0), vec2(37.0, -200.0), 12.0);
	lay(c, flesh(skin, 0.32), neck);
	float body = smin(box(p, vec2(-150.0, -218.0), vec2(150.0, 220.0), 74.0), limb(p, vec2(0.0, -232.0), vec2(0.0, -180.0), 36.0, 80.0), 34.0);
	lay(c, lit(folds(coat, p, vec2(0.10, 1.0), 0.8), chest(p, 146.0, -222.0)), body);
	float shirt = max(max(abs(p.x - 2.0) - 40.0 - 0.10 * (p.y + 220.0), body), -p.y * 0.0 - 9.0 - (p.y + 236.0));
	under(c, max(shirt - 4.0, body), 9.0, 0.6);
	lay(c, lit(folds(LINEN, p, vec2(0.0, 1.0), 0.6), 0.66 - (p.x - 2.0) / 130.0), shirt);
	lay(c, flesh(skin, 0.42), max(oval(p, vec2(2.0, -238.0), vec2(35.0, 28.0)), -262.0 - p.y));
	lay(c, LINEN * 0.72, max(abs(oval(p, vec2(2.0, -238.0), vec2(37.0, 30.0))) - 2.0, -236.0 - p.y));
	// Collar and pocket.
	for (int i = 0; i < 2; i++) {
		float s = float(i) * 2.0 - 1.0; vec2 q = turn(p, vec2(2.0 + s * 47.0, -196.0), s * 0.34);
		float d = box(q, vec2(-14.0, -34.0), vec2(14.0, 34.0), 7.0);
		under(c, d - 3.0, 9.0, 0.5); lay(c, lit(coat * 1.12, 0.62 - 0.20 * float(i)), d);
	}
	float pocket = box(p, vec2(66.0, -146.0), vec2(116.0, -92.0), 6.0);
	lay(c, coat * vec3(0.55, 0.52, 0.55), abs(pocket) - 1.2); lay(c, coat * vec3(0.55, 0.52, 0.55), max(abs(p.y + 130.0) - 1.1, pocket));
	under(c, oval(p, vec2(4.0, -250.0), vec2(60.0, 34.0)), 16.0, 0.6);
	// Headphones around the neck.
	vec3 shell = vec3(0.880, 0.560, 0.260);
	float band = max(abs(length((p - vec2(3.0, -262.0)) * vec2(1.0, 1.25)) - 58.0) - 5.0, -238.0 - p.y);
	under(c, band - 3.0, 9.0, 0.5); lay(c, lit(vec3(0.24, 0.16, 0.14), 0.45), band);
	for (int i = 0; i < 2; i++) { float s = float(i) * 2.0 - 1.0; vec2 at = vec2(3.0 + s * 50.0, -226.0);
		float d = oval(turn(p, at, s * 0.35), vec2(0.0), vec2(17.0, 25.0)); under(c, d - 3.0, 9.0, 0.6);
		lay(c, lit(vec3(0.24, 0.16, 0.14), 0.4), d); solid(c, shell, oval(turn(p, at - vec2(2.0, 1.0), s * 0.35), vec2(0.0), vec2(12.0, 19.0)), 12.0); }
	// Head: broad jaw, short hair.
	float top = oval(h, vec2(1.0, -30.0), vec2(65.0, 50.0)) + 4.0 * (noise(h * 0.16) - 0.5);
	vec3 curly = coils(hair, shine, h, 9.5, form(top, 40.0));
	lay(c, curly, top);
	float ear = oval(h, vec2(-61.0, 6.0), vec2(10.0, 15.0));
	lay(c, flesh(skin, 0.5), ear); lay(c, skin * vec3(0.55, 0.38, 0.36), max(abs(oval(h, vec2(-60.0, 7.0), vec2(5.0, 9.0))) - 0.9, h.x + 57.0));
	float head = smin(oval(h, vec2(0.0, -8.0), vec2(59.0, 56.0)), box(h, vec2(-44.0, -10.0), vec2(48.0, 62.0), 34.0), 16.0);
	lay(c, flesh(skin, form(head, 50.0)), head);
	// Beard: from ear to ear, with a moustache and an opening for the mouth.
	float line = 6.0 + 0.0065 * (h.x - 8.0) * (h.x - 8.0) * -1.0 + 20.0;
	float beard = max(max(head - 5.0, line - h.y + 4.0 * (noise(h * 0.2) - 0.5)), -99.0);
	beard = min(beard, max(max(head - 2.0, abs(h.x - 2.0) * -1.0 + 50.0), -h.y - 12.0));
	lay(c, coils(hair, shine, h, 6.5, clamp(0.66 - h.x / 150.0 - (h.y - 30.0) / 130.0, 0.0, 1.0)), beard + 2.0 * (noise(h * 0.35) - 0.5));
	float tash = max(oval(h, vec2(9.0, 24.5), vec2(24.0, 9.0)), 6.0 - length(h - vec2(9.0, 16.0)));
	lay(c, locks(hair, shine, h.y, h.x, 0.62), tash);
	if (mood != 1) { lay(c, flesh(skin * vec3(1.28, 0.98, 0.95), 0.45), oval(h, vec2(9.0, mood == 3 ? 38.0 : 36.0), vec2(16.0, mood == 3 ? 10.0 : 6.0))); }
	Face f = Face(skin, hair, vec3(0.52, 0.22, 0.18), 8.0, 24.0, 0.0, 3.0, 0.0, 1.0);
	vec3 bearded = c.rgb;
	features(c, h, f);
	// The warm cheeks end at the beard.
	c.rgb = mix(c.rgb, bearded, cov(beard) * smoothstep(17.0, 21.0, abs(h.x - 9.0)));
	float cap = max(top, -oval(h, vec2(6.0, 28.0), vec2(57.0, 72.0)));
	lay(c, curly, max(cap, h.y + 8.0 + 4.0 * noise(h * 0.3)));
	// Arms.
	bool sips = mood == 1;
	vec2 sip = vec2(13.0, -272.0);
	for (int i = 0; i < 2; i++) {
		float s = i == 0 ? 1.0 : -1.0;
		bool up = sips && i == 1;
		vec2 elbow = up ? vec2(-146.0, -84.0) : vec2(s * 146.0, -42.0);
		vec2 hand = up ? sip + vec2(-30.0, 12.0) : vec2(s * -26.0 + 4.0, i == 0 ? -24.0 : -30.0);
		vec2 cuff = mix(elbow, hand, up ? 0.62 : 0.40);
		float fore = limb(p, elbow, hand, 25.0, 15.0);
		under(c, fore - 3.0, 16.0, 0.6);
		if (up) { mug(c, p, sip, 0.0); }
		lay(c, flesh(skin, form(fore, 22.0)), fore);
		fist(c, p, hand, up ? 1.0 : s * 0.05, vec2(24.0, 15.0), skin);
		sleeve(c, p, vec2(s * 108.0, -160.0), elbow, cuff, vec3(up ? 40.0 : 46.0, 36.0, 27.0), coat, chest(p, 146.0, -222.0), 0.8);
		vec2 q = turn(p, cuff, atan(hand.y - elbow.y, hand.x - elbow.x));
		lay(c, lit(coat * 1.22, 0.62 - q.y / 90.0), box(q, vec2(-7.0, -30.0), vec2(9.0, 30.0), 7.0));
	}
	return c;
}

// Young and quick: black bob, red beret, yellow raincoat. She waves.
vec4 mei(vec2 p) {
	vec4 c = vec4(0.0);
	vec3 skin = vec3(0.960, 0.755, 0.590); vec3 hair = vec3(0.155, 0.095, 0.095); vec3 shine = vec3(0.500, 0.330, 0.270);
	vec3 coat = vec3(0.930, 0.680, 0.190);
	vec2 h = turn(p, vec2(8.0, -286.0), 0.09) / 0.94;
	float bob = smin(oval(h, vec2(0.0, -14.0), vec2(72.0, 62.0)), box(h, vec2(-70.0, -20.0), vec2(68.0, 52.0), 20.0), 14.0);
	lay(c, locks(hair, shine, h.y, h.x, form(bob, 34.0) * 0.8), bob);
	float neck = box(p, vec2(-14.0, -240.0), vec2(20.0, -180.0), 8.0);
	lay(c, flesh(skin, 0.42), neck);
	float body = smin(taper(p, vec2(0.0, -196.0), 360.0, 72.0, 156.0, 40.0), oval(p, vec2(0.0, -168.0), vec2(96.0, 42.0)), 16.0);
	lay(c, lit(folds(coat, p, vec2(0.08, 1.0), 0.8), chest(p, 104.0, -204.0)), body);
	lay(c, coat * vec3(0.62, 0.48, 0.45), max(abs(p.x - 6.0 - 0.02 * p.y) - 1.2, max(body, -168.0 - p.y)));
	for (int i = 0; i < 3; i++) { vec2 at = vec2(20.0, -146.0 + float(i) * 48.0); under(c, disk(p, at + 2.0, 7.0), 4.0, 0.5); solid(c, vec3(0.45, 0.24, 0.14), disk(p, at, 7.0), 6.0); }
	// Hood behind the neck, striped shirt.
	float hood = max(oval(p, vec2(4.0, -192.0), vec2(66.0, 27.0)), -oval(p, vec2(4.0, -205.0), vec2(34.0, 24.0)));
	float shirt = max(oval(p, vec2(4.0, -196.0), vec2(36.0, 26.0)), -206.0 - p.y);
	lay(c, mix(LINEN, TEAL, step(0.5, fract(p.y / 11.0))) * (0.96 - 0.002 * p.x), shirt);
	lay(c, flesh(skin, 0.38), max(oval(p, vec2(4.0, -212.0), vec2(24.0, 20.0)), -226.0 - p.y));
	under(c, hood - 3.0, 10.0, 0.5);
	lay(c, lit(folds(coat, p, vec2(1.0, 0.1), 0.6), form(hood, 16.0)), hood);
	under(c, oval(p, vec2(8.0, -222.0), vec2(48.0, 24.0)), 12.0, 0.55);
	// Tote bag.
	float strap = seg(p, vec2(66.0, -186.0), vec2(112.0, -84.0), 6.0);
	under(c, strap - 2.0, 8.0, 0.5);
	float tote = box(turn(p, vec2(122.0, -30.0), 0.06), vec2(-42.0, -56.0), vec2(42.0, 60.0), 6.0);
	lay(c, lit(LINEN * 0.93, 0.5), strap);
	under(c, tote - 3.0, 14.0, 0.6);
	lay(c, lit(folds(LINEN * 0.95, p, vec2(0.0, 1.0), 0.5), 0.72 - (p.x - 90.0) / 130.0), tote);
	bean(c.rgb, p, vec2(122.0, -36.0), 17.0, 0.9, TERRA);
	// Head: small chin.
	float head = smin(oval(h, vec2(0.0, -8.0), vec2(58.0, 54.0)), oval(h, vec2(4.0, 28.0), vec2(37.0, 35.0)), 26.0);
	lay(c, flesh(skin, form(head, 50.0)), head);
	Face f = Face(skin, hair * 1.3, vec3(0.80, 0.30, 0.25), 9.0, 23.0, 1.0, 1.7, 0.0, -1.0);
	features(c, h, f);
	// Fringe and the sides of the bob.
	float fringe = max(head - 9.0, h.y + 20.0 + 0.0030 * (h.x - 8.0) * (h.x - 8.0) - 3.0 * abs(fract(h.x / 17.0) - 0.5));
	float sides = max(max(head - 14.0, 47.0 - abs(h.x - 5.0) - 0.0 + 6.0 * smoothstep(0.0, 50.0, h.y)), max(h.y - 48.0 - 0.10 * h.x, -40.0 - h.y));
	under(c, max(min(fringe, sides) - 3.0, head), 6.0, 0.4);
	lay(c, locks(hair, shine, h.y, h.x, clamp(0.72 - h.x / 150.0 - abs(h.y + 36.0) / 90.0, 0.0, 1.0)), min(fringe, sides));
	// Beret.
	vec2 q = turn(h, vec2(-4.0, -56.0), -0.17);
	float felt = smin(oval(q, vec2(-10.0, -10.0), vec2(74.0, 29.0)), oval(q, vec2(0.0, 2.0), vec2(56.0, 19.0)), 10.0);
	under(c, felt - 3.0, 9.0, 0.45);
	solid(c, vec3(0.690, 0.230, 0.160), felt, 24.0);
	lay(c, vec3(0.42, 0.13, 0.10), max(abs(q.y - 15.0 + 0.0022 * q.x * q.x) - 2.4, felt + 0.5));
	lay(c, vec3(0.50, 0.15, 0.11), limb(q, vec2(-12.0, -37.0), vec2(-8.0, -48.0), 3.6, 2.8));
	// The arm at the strap, and the arm that waves or holds the cup.
	bool sips = mood == 1;
	vec2 sip = vec2(12.0, -246.0);
	sleeve(c, p, vec2(70.0, -164.0), vec2(118.0, -86.0), vec2(84.0, -126.0), vec3(29.0, 24.0, 17.0), coat, chest(p, 104.0, -204.0), 0.6);
	lay(c, lit(coat * vec3(0.86, 0.76, 0.70), 0.5), box(turn(p, vec2(84.0, -126.0), -2.27), vec2(-5.0, -18.0), vec2(7.0, 18.0), 6.0));
	lay(c, lit(LINEN * 0.93, 0.6), limb(p, vec2(50.0, -206.0), vec2(71.0, -146.0), 6.0, 6.0));
	fist(c, p, vec2(71.0, -143.0), -0.85, vec2(16.0, 13.0), skin);
	vec2 elbow = sips ? vec2(-122.0, -104.0) : vec2(-138.0, -112.0);
	vec2 hand = sips ? sip + vec2(-29.0, 14.0) : vec2(-150.0, -236.0);
	vec2 cuff = mix(elbow, hand, sips ? 0.76 : 0.62);
	if (!sips) { float wrist = limb(p, elbow, hand, 14.0, 10.0); lay(c, flesh(skin, form(wrist, 11.0)), wrist); open_hand(c, p, hand + vec2(0.0, -8.0), 0.16, 1.0, skin); }
	if (sips) { mug(c, p, sip, 0.05); wrist(c, p, elbow, hand, skin); }
	sleeve(c, p, vec2(-68.0, -162.0), elbow, cuff, vec3(30.0, 26.0, 20.0), coat, chest(p, 104.0, -204.0), 0.6);
	lay(c, lit(coat * vec3(0.86, 0.76, 0.70), 0.55), box(turn(p, cuff, atan(hand.y - elbow.y, hand.x - elbow.x)), vec2(-4.0, -22.0), vec2(9.0, 22.0), 6.0));
	if (sips) { fist(c, p, hand, 1.0, vec2(17.0, 12.0), skin); }
	return c;
}

// Tall and thin: flat cap, grey moustache, tweed, a newspaper.
vec4 emil(vec2 p) {
	vec4 c = vec4(0.0);
	vec3 skin = vec3(0.940, 0.700, 0.570); vec3 hair = vec3(0.640, 0.590, 0.550); vec3 shine = vec3(0.950, 0.900, 0.820);
	vec3 tweed = vec3(0.500, 0.385, 0.280); vec3 wool = vec3(0.640, 0.270, 0.160);
	vec2 h = turn(p, vec2(0.0, -336.0), -0.04);
	float back = oval(h, vec2(-6.0, 0.0), vec2(58.0, 46.0));
	lay(c, locks(hair, shine, h.y, h.x, 0.5), back);
	float body = smin(taper(p, vec2(0.0, -226.0), 420.0, 74.0, 126.0, 40.0), oval(p, vec2(0.0, -196.0), vec2(108.0, 40.0)), 18.0);
	float weave = 0.5 + 0.5 * sin((p.x + p.y) * 0.9) * sin((p.x - p.y) * 0.9);
	vec3 cloth = folds(tweed, p, vec2(0.06, 1.0), 0.7) * (0.92 + 0.16 * weave);
	cloth = mix(cloth, TERRA, 0.35 * smoothstep(1.6, 0.6, abs(fract(p.x / 34.0) - 0.5) * 34.0)); cloth = mix(cloth, LEAF_DARK, 0.35 * smoothstep(1.6, 0.6, abs(fract(p.y / 34.0) - 0.5) * 34.0));
	lay(c, lit(cloth, chest(p, 112.0, -230.0)), body);
	float jumper = max(abs(p.x) - 42.0 * smoothstep(-70.0, -222.0, p.y) - 2.0, -232.0 - p.y);
	under(c, jumper - 5.0, 8.0, 0.5);
	lay(c, lit(wool * (0.90 + 0.14 * step(0.5, fract(p.x / 8.0))), 0.62 - p.x / 120.0), max(jumper, body - 4.0));
	for (int i = 0; i < 2; i++) {
		float s = float(i) * 2.0 - 1.0; vec2 q = turn(p, vec2(s * 40.0, -176.0), s * 0.32);
		float d = max(box(q, vec2(-15.0, -52.0), vec2(15.0, 58.0), 4.0), -99.0);
		under(c, d - 3.0, 9.0, 0.5); lay(c, lit(tweed * 1.14 * (0.94 + 0.12 * weave), 0.66 - 0.24 * float(i)), d);
	}
	float roll = box(p, vec2(-33.0, -276.0), vec2(35.0, -222.0), 15.0);
	under(c, roll - 3.0, 9.0, 0.5);
	lay(c, lit(wool * (0.88 + 0.16 * smoothstep(0.2, 0.5, abs(fract(p.x / 9.0) - 0.5))), form(roll, 26.0)), roll);
	lay(c, wool * vec3(0.55, 0.45, 0.50), max(abs(p.y + 246.0 + 0.004 * p.x * p.x) - 1.3, roll));
	under(c, oval(p, vec2(2.0, -272.0), vec2(48.0, 22.0)), 12.0, 0.6);
	// A long face.
	float ear = oval(h, vec2(-51.0, 8.0), vec2(10.0, 16.0));
	lay(c, flesh(skin, 0.5), ear); lay(c, skin * vec3(0.66, 0.44, 0.42), max(abs(oval(h, vec2(-50.0, 9.0), vec2(5.0, 10.0))) - 0.9, h.x + 47.0));
	float head = smin(oval(h, vec2(0.0, -10.0), vec2(51.0, 54.0)), oval(h, vec2(3.0, 34.0), vec2(38.0, 40.0)), 20.0);
	lay(c, flesh(skin, form(head, 44.0)), head);
	Face f = Face(skin, hair * 0.80, vec3(0.66, 0.28, 0.24), 8.0, 21.0, 0.0, 3.4, 1.0, 6.0);
	features(c, h, f);
	float nose = oval(h, vec2(12.0, 11.0), vec2(9.5, 9.0));
	lay(c, flesh(mix(skin, vec3(0.90, 0.40, 0.30), 0.25), form(nose, 9.0)), nose);
	// Sideburns and the moustache.
	lay(c, locks(hair, shine, h.y, h.x, 0.6), max(limb(h, vec2(-46.0, -24.0), vec2(-43.0, 16.0), 9.0, 5.0), head - 4.0));
	for (int i = 0; i < 2; i++) { float s = float(i) * 2.0 - 1.0;
		float d = limb(h, vec2(9.0 + s * 6.0, 25.0), vec2(9.0 + s * 25.0, 32.0 - (mood == 3 ? 5.0 : 0.0)), 8.0, 3.0);
		lay(c, locks(hair, shine, h.x * s, h.y * 1.4 + h.x * s * 0.6, form(d, 7.0) + 0.12), d); }
	// Flat cap.
	vec3 felt = vec3(0.340, 0.300, 0.250);
	vec2 q = turn(h, vec2(2.0, -44.0), 0.05);
	float brim = max(oval(q, vec2(14.0, 6.0), vec2(56.0, 15.0)), -4.0 - q.y);
	under(c, max(brim - 5.0, head), 11.0, 0.6);
	lay(c, lit(felt * 0.72, 0.45), brim);
	float dome = oval(q, vec2(0.0, -4.0), vec2(65.0, 34.0));
	float crown = max(dome, q.y - 4.0 - 0.0012 * q.x * q.x);
	lay(c, lit(felt * (0.92 + 0.16 * weave), form(dome, 32.0)), crown);
	lay(c, felt * 0.55, max(max(abs(q.x + 4.0 - 0.02 * q.y * q.y) - 0.9, crown + 2.0), -99.0));
	solid(c, felt * 0.9, oval(q, vec2(-4.0, -37.0), vec2(6.0, 3.5)), 4.0);
	// Arms. The left one holds the folded newspaper.
	bool sips = mood == 1;
	vec2 sip = vec2(12.0, -290.0);
	if (!sips) {
		sleeve(c, p, vec2(82.0, -186.0), vec2(120.0, -92.0), vec2(92.0, -34.0), vec3(30.0, 25.0, 19.0), cloth, chest(p, 112.0, -230.0), 0.4);
		vec2 q = turn(p, vec2(84.0, -26.0), -0.12);
		float flap = box(q, vec2(-32.0, -9.0), vec2(34.0, 60.0), 5.0);
		under(c, flap - 2.0, 9.0, 0.5); lay(c, lit(tweed * (0.94 + 0.12 * weave), 0.40), flap); lay(c, tweed * vec3(0.55, 0.45, 0.45), max(abs(q.y - 5.0) - 1.0, flap));
	} else {
		vec2 elbow = vec2(124.0, -146.0); vec2 hand = sip + vec2(30.0, 14.0);
		mug(c, p, sip, 0.0);
		wrist(c, p, elbow, hand, skin);
		sleeve(c, p, vec2(82.0, -186.0), elbow, mix(elbow, hand, 0.78), vec3(30.0, 25.0, 17.0), cloth, chest(p, 112.0, -230.0), 0.4);
		lay(c, lit(LINEN, 0.6), box(turn(p, mix(elbow, hand, 0.84), atan(hand.y - elbow.y, hand.x - elbow.x)), vec2(-6.0, -15.0), vec2(7.0, 15.0), 5.0));
		fist(c, p, hand, -1.0, vec2(18.0, 12.5), skin);
	}
	vec2 n = turn(p, vec2(-8.0, -84.0), -0.20);
	float paper = box(n, vec2(-56.0, -44.0), vec2(56.0, 44.0), 5.0);
	under(c, box(n - vec2(5.0, 8.0), vec2(-56.0, -44.0), vec2(56.0, 44.0), 5.0), 14.0, 0.65);
	lay(c, vec3(0.80, 0.71, 0.60), box(n - vec2(2.0, 4.0), vec2(-56.0, -44.0), vec2(56.0, 44.0), 5.0));
	lay(c, vec3(0.945, 0.890, 0.790) * (0.94 + 0.08 * noise(n * 0.05)), paper);
	float print = max(abs(n.y + 29.0) - 5.5, abs(n.x + 6.0) - 38.0);
	for (int i = 0; i < 5; i++) { print = min(print, max(abs(n.y + 11.0 - float(i) * 10.0) - 1.5, abs(n.x - 24.0) - 23.0)); }
	lay(c, vec3(0.42, 0.34, 0.31), print);
	lay(c, vec3(0.62, 0.55, 0.48), box(n, vec2(-46.0, -14.0), vec2(-8.0, 32.0), 2.0)); lay(c, vec3(0.42, 0.34, 0.31), taper(n, vec2(-27.0, 2.0), 18.0, 12.0, 8.0, 3.0));
	vec2 elbow = vec2(-124.0, -70.0); vec2 hand = vec2(-60.0, -92.0);
	sleeve(c, p, vec2(-82.0, -186.0), elbow, mix(elbow, hand, 0.62), vec3(30.0, 25.0, 19.0), cloth, chest(p, 112.0, -230.0), 0.4);
	lay(c, lit(LINEN, 0.6), box(turn(p, mix(elbow, hand, 0.70), -0.33), vec2(-5.0, -17.0), vec2(8.0, 17.0), 5.0));
	fist(c, p, hand, 1.2, vec2(17.0, 14.0), skin);
	return c;
}

// Her left arm: it holds the chin, behind the jaw, or the cup, in front of all.
void amara_arm(inout vec4 c, vec2 p, vec3 skin, vec3 cloth, bool sips) {
	vec2 sip = vec2(4.0, -240.0);
	vec2 elbow = sips ? vec2(122.0, -92.0) : vec2(112.0, -20.0);
	vec2 hand = sips ? sip + vec2(31.0, 14.0) : vec2(25.0, -219.0);
	float cover = limb(p, vec2(96.0, -118.0), elbow, 28.0, 25.0);
	float fore = limb(p, elbow, hand, 21.0, 12.5);
	under(c, min(fore, cover) - 2.0, 14.0, 0.5);
	if (sips) { mug(c, p, sip, 0.0); }
	lay(c, flesh(skin, form(fore, 18.0)), fore);
	lay(c, lit(folds(cloth, p, vec2(0.3, 1.0), 0.9), form(cover, 26.0)), cover);
	vec2 q = turn(p, mix(elbow, hand, 0.16), atan(hand.y - elbow.y, hand.x - elbow.x));
	lay(c, lit(cloth * 1.15, 0.5), box(q, vec2(-9.0, -27.0), vec2(9.0, 27.0), 8.0));
	fist(c, p, hand, sips ? -1.0 : -1.25, vec2(20.0, 13.0), skin);
}
// Bright and warm: a high headwrap, hoops, green blouse, her chin in her hand.
vec4 amara(vec2 p) {
	vec4 c = vec4(0.0);
	vec3 skin = vec3(0.590, 0.350, 0.225); vec3 hair = vec3(0.140, 0.085, 0.078); vec3 shine = vec3(0.400, 0.250, 0.190);
	vec3 cloth = vec3(0.330, 0.470, 0.260); vec3 wrap = vec3(0.900, 0.570, 0.200);
	vec2 h = turn(p, vec2(-8.0, -282.0), 0.10) / 0.98;
	// The wrap: a tall knot of cloth with a pattern.
	float knot = smin(oval(h, vec2(12.0, -88.0), vec2(54.0, 42.0)), oval(h, vec2(2.0, -48.0), vec2(64.0, 36.0)), 18.0);
	vec2 w = turn(h, vec2(10.0, -60.0), -0.5);
	float bands = sin(length((h - vec2(-46.0, -30.0)) * vec2(1.0, 0.9)) * 0.21);
	vec3 print = mix(wrap, vec3(0.660, 0.220, 0.130), smoothstep(0.55, 0.75, bands)); print = mix(print, vec3(0.210, 0.380, 0.360), smoothstep(-0.62, -0.80, bands));
	print = mix(print, LINEN, 0.9 * cov(length((fract(w / vec2(21.0, 21.0)) - 0.5) * 21.0) - 3.0) * step(abs(bands), 0.5));
	lay(c, lit(print, form(knot, 40.0)), knot);
	float curls = oval(h, vec2(2.0, 4.0), vec2(67.0, 48.0)) + 9.0 * (noise(h * 0.13) - 0.6);
	// No loose curl inside the ring of the ear.
	curls = max(curls, -disk(h, vec2(-60.0, 41.0), 19.0));
	lay(c, coils(hair, shine, h, 9.0, form(curls, 30.0)), curls);
	float neck = limb(p, vec2(-6.0, -240.0), vec2(-2.0, -170.0), 23.0, 27.0);
	lay(c, flesh(skin, form(neck, 24.0) * 0.75), neck);
	float bust = smin(oval(p, vec2(0.0, -120.0), vec2(112.0, 66.0)), taper(p, vec2(0.0, -130.0), 330.0, 92.0, 116.0, 30.0), 20.0);
	lay(c, flesh(skin, chest(p, 112.0, -186.0)), bust);
	under(c, oval(p, vec2(0.0, -222.0), vec2(48.0, 36.0)), 16.0, 0.6);
	float top = max(bust - 3.0, -oval(p, vec2(-2.0, -196.0), vec2(80.0, 62.0)));
	lay(c, lit(folds(cloth, p, vec2(0.10, 1.0), 0.9), chest(p, 112.0, -186.0)), top);
	float frill = max(abs(oval(p, vec2(-2.0, -196.0), vec2(88.0, 70.0))) - 10.0 - 2.0 * sin(p.x * 0.24), bust - 6.0);
	under(c, frill - 3.0, 8.0, 0.5);
	lay(c, lit(cloth * 1.16 * (0.92 + 0.12 * sin(p.x * 0.24)), chest(p, 112.0, -186.0) + 0.08), max(frill, -198.0 - p.y));
	// A thin chain.
	lay(c, GOLD, max(abs(length((p - vec2(-3.0, -196.0)) * vec2(1.0, 0.86)) - 36.0) - 1.3, -184.0 - p.y)); lay(c, mix(GOLD, PAPER, 0.35), disk(p, vec2(-3.0, -152.0), 4.6));
	if (mood != 1) { amara_arm(c, p, skin, cloth, false); }
	float head = smin(oval(h, vec2(0.0, -8.0), vec2(56.0, 56.0)), oval(h, vec2(3.0, 30.0), vec2(39.0, 36.0)), 22.0);
	float ear = oval(h, vec2(-56.0, 10.0), vec2(8.0, 13.0));
	lay(c, flesh(skin, 0.5), ear);
	lay(c, flesh(skin, form(head, 48.0)), head);
	Face f = Face(skin, hair, vec3(0.62, 0.12, 0.10), 8.0, 23.0, 1.0, 2.1, 0.0, 0.0);
	features(c, h, f);
	// The front fold of the wrap, over the forehead.
	float fold = max(smin(oval(h, vec2(2.0, -48.0), vec2(65.0, 34.0)), oval(h, vec2(-12.0, -52.0), vec2(56.0, 34.0)), 8.0), -oval(h, vec2(12.0, 26.0), vec2(74.0, 58.0)));
	under(c, max(fold - 4.0, head), 9.0, 0.5);
	lay(c, lit(print, form(knot, 40.0) * 0.8 + 0.12), fold);
	lay(c, print * vec3(0.55, 0.42, 0.45), max(abs(h.y + 44.0 + 0.30 * h.x + 0.004 * h.x * h.x) - 1.2, fold + 1.0));
	float loop = abs(oval(h, vec2(-58.0, 41.0), vec2(14.0, 17.0))) - 2.5;
	under(c, loop - 2.0, 5.0, 0.4); lay(c, lit(GOLD, 0.75 - (h.y - 30.0) / 60.0), loop);
	// One arm lies on the counter, the other one holds the chin (or the cup).
	bool sips = mood == 1;
	float low = limb(p, vec2(-128.0, -30.0), vec2(28.0, -20.0), 24.0, 14.0);
	float upper = limb(p, vec2(-96.0, -118.0), vec2(-128.0, -34.0), 28.0, 24.0);
	under(c, min(low, upper) - 2.0, 14.0, 0.55);
	lay(c, flesh(skin, form(low, 20.0)), low);
	lay(c, lit(folds(cloth, p, vec2(-0.35, 1.0), 0.9), form(upper, 26.0)), upper);
	lay(c, lit(cloth * 1.15, 0.55), box(turn(p, vec2(-112.0, -30.0), 0.06), vec2(-8.0, -28.0), vec2(9.0, 27.0), 8.0));
	fist(c, p, vec2(36.0, -20.0), 0.06, vec2(23.0, 13.0), skin);
	for (int i = 0; i < 2; i++) { lay(c, lit(i == 0 ? GOLD : TERRA_LIGHT, 0.6), max(abs(p.x - 2.0 - float(i) * 8.0 + 0.1 * p.y) - 2.6, low - 1.2)); }
	if (sips) { amara_arm(c, p, skin, cloth, true); }
	return c;
}

void fragment() {
	vec2 s = origin + UV * extent;
	vec2 p = wob(s + vec2(0.0, 900.0), 1.8) - vec2(0.0, 900.0);
	vec4 c;
	if (who == 0) { c = rosa(p); } else if (who == 1) { c = theo(p); } else if (who == 2) { c = mei(p); } else if (who == 3) { c = emil(p); } else { c = amara(p); }
	// The light of the shop comes from the window: the lower right falls into the shade.
	shade(c.rgb, 0.22 * smoothstep(0.0, 260.0, s.x + 0.6 * (s.y + 200.0)));
	COLOR = c;
}
