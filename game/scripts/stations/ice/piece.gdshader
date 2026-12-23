shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/brush.gdshaderinc"
#include "res://scripts/stations/ice/ice.gdshaderinc"
// One piece of ice. The station gives the corners of its cells, moved in by ROUND + GAP. That is the
// outline of IceStation._carve(), so the picture and the grid agree.
uniform vec2 corners[8];
uniform int count = 4;
uniform vec2 area = vec2(100.0); // the size of the quad, with (0, 0) in its middle
uniform float round_by = 14.0;
uniform vec2 grain = vec2(0.0);

void fragment() {
	vec2 p = (UV - 0.5) * area;
	// The distance to a polygon.
	float near = 1e9; vec2 to = vec2(0.0); float side = 1.0;
	for (int i = 0; i < count; i++) {
		vec2 a = corners[i]; vec2 b = corners[(i + count - 1) % count];
		vec2 e = b - a; vec2 w = p - a;
		vec2 away = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		float far = dot(away, away);
		if (far < near) { near = far; to = away; }
		bvec3 cut = bvec3(p.y >= a.y, p.y < b.y, e.x * w.y > e.y * w.x);
		if (all(cut) || all(not(cut))) { side = -side; }
	}
	float d = side * sqrt(near) - round_by;
	COLOR = ice_look(d, side * to / max(sqrt(near), 0.001), p + grain, 26.0, 0.80);
}
