shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/brush.gdshaderinc"
// A baked picture on paper: the grain hides the borders between baked and live parts. It is in the
// pass of the backdrop, because one more pass over the full screen is slow on a weak phone.
void fragment() {
	float grain = texture(brush, FRAGCOORD.xy * SCREEN_PIXEL_SIZE.y * 720.0 / 210.0).b;
	COLOR = vec4(COLOR.rgb * (vec3(0.970, 0.963, 0.953) + vec3(0.030, 0.037, 0.047) * smoothstep(0.1, 0.8, grain)), 1.0);
}
