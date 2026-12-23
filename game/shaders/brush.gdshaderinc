// Shared by the live shaders. Art.live() and Art.paint() set `brush`: red = bristles along x,
// green = soft clouds, blue = paper grain. It repeats. Without the picture it is white.
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;

// The cover of a shape from its distance (below 0 is inside), and a colour on top of `c`.
float cov(float d) { return smoothstep(0.9, -0.9, d); }
void over(inout vec4 c, vec3 rgb, float a) { c.rgb = mix(c.rgb * c.a, rgb, a); c.a = a + c.a * (1.0 - a); c.rgb /= max(c.a, 0.001); }
