shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// Bristles on flat shapes that a script draws (Art.layer). One texture read.
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec4 b = texture(brush, at / vec2(230.0, 170.0));
	// Pale foam and paper stay calm.
	float calm = smoothstep(0.70, 0.95, dot(COLOR.rgb, vec3(0.35, 0.5, 0.15)));
	COLOR.rgb *= mix(0.86 + 0.24 * b.r + 0.06 * b.g, 0.97 + 0.05 * b.r, calm);
}
