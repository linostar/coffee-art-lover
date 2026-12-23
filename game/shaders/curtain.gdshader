shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// The same as backdrop.gdshader, but it can fade. Only for the short transition between two stations.
void fragment() {
	float grain = texture(brush, FRAGCOORD.xy * SCREEN_PIXEL_SIZE.y * 720.0 / 210.0).b;
	COLOR.rgb *= vec3(0.970, 0.963, 0.953) + vec3(0.030, 0.037, 0.047) * smoothstep(0.1, 0.8, grain);
}
