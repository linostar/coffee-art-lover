// Clear ice with painted light inside, for `ice` and `build`. Needs brush.gdshaderinc. Two texture reads.
// `d` is the distance to the edge in units (below 0 is inside), `way` its direction (outwards),
// `q` a place that moves with the ice, `size` how far the rounding goes in, `body` how much of the
// ground it hides.
vec4 ice_look(float d, vec2 way, vec2 q, float size, float body) {
	vec4 b = texture(brush, q / 170.0);
	vec4 b2 = texture(brush, q.yx / 120.0 + 0.37);
	float sun = dot(way, vec2(-0.72, -0.69)) + 0.35 * (b2.g - 0.5); // 1 = the edge that looks at the window
	float depth = clamp((-d + 5.0 * (b.g - 0.5)) / size, 0.0, 1.0); // 0 at the edge, 1 in the flat middle
	// The clear body: broad diagonal planes, as light breaks in it, from pale to deep.
	float across = (q.x + q.y) * 0.707 + 34.0 * (b2.g - 0.5);
	float plane = abs(fract(across / 74.0) - 0.5) * 2.0;
	vec3 deep = mix(vec3(0.55, 0.71, 0.69), vec3(0.76, 0.87, 0.84), b.g);
	vec4 c = vec4(mix(deep, vec3(0.94, 0.98, 0.94), 0.80 * smoothstep(0.35, 0.62, plane + 0.25 * (b.r - 0.5))), body);
	// Light goes in at the upper left and comes out at the lower right.
	over(c, vec3(0.27, 0.46, 0.45), 0.55 * smoothstep(0.0, 0.9, sun) * smoothstep(0.85, 0.15, depth) * (0.6 + 0.6 * b.r));
	over(c, vec3(0.92, 1.0, 0.95), 0.90 * smoothstep(0.05, 0.85, -sun) * smoothstep(1.0, 0.1, depth) * (0.6 + 0.7 * b.r));
	// One broad touch of the brush along the sunny side.
	float touch = smoothstep(0.30, 0.42, depth) * smoothstep(0.80, 0.62, depth);
	over(c, vec3(1.0, 1.0, 0.98), touch * smoothstep(0.42, 0.80, sun) * smoothstep(0.30, 0.55, b.r + 0.35 * b2.g));
	// The edge: dark, so that the shape is clear on every ground, with a light line inside it.
	over(c, vec3(1.0, 1.0, 0.98), 0.75 * smoothstep(2.2, 3.4, -d) * smoothstep(6.4, 4.4, -d));
	over(c, vec3(0.16, 0.28, 0.27), 0.92 * smoothstep(3.6, 2.2, -d));
	c.a *= cov(d);
	return c;
}
