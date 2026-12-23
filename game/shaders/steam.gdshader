shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
// Soft steam: two layers of the cloud texture that rise and bend. Two texture reads.
uniform float amount = 1.0;
uniform float speed = 1.0;
// How often the clouds repeat. A tall, thin steam needs many across and few along: about (1.5, 0.12).
uniform vec2 tile = vec2(0.55, 0.42);
uniform vec2 gaps = vec2(0.30, 0.66); // where a cloud begins and where it is full: more = more gaps
uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.90);
void fragment() {
	float up = 1.0 - UV.y;
	float x = UV.x - 0.5;
	float t = TIME * speed;
	float bend = (texture(brush, vec2(0.13, UV.y * 0.35 + t * 0.045)).g - 0.5) * 0.55 * up;
	float a = texture(brush, vec2((x + bend) * tile.x, UV.y * tile.y + t * 0.075) ).g;
	float width = mix(0.16, 0.42, up);
	float plume = smoothstep(width, width * 0.15, abs(x + bend));
	float wisps = smoothstep(gaps.x, gaps.y, a);
	COLOR = vec4(tint, amount * plume * wisps * smoothstep(0.0, 0.12, up) * smoothstep(1.0, 0.45, up));
}
