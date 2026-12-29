shader_type canvas_item;
render_mode unshaded;

uniform vec2 view_size;
uniform int target_count;
uniform bool separate_outlines;
uniform vec4 shapes[8]; // centre in viewport pixels, then half extents
uniform float radii[8];
uniform vec4 shade : source_color = vec4(0.035, 0.065, 0.055, 0.33);
uniform vec4 outline : source_color = vec4(0.914, 0.729, 0.388, 1.0);

void fragment() {
	vec2 p = UV * view_size;
	float closest = 1e6;
	float edge = 1e6;
	for (int i = 0; i < target_count; i++) {
		vec2 half_size = shapes[i].zw;
		float radius = radii[i];
		// This rounded-box distance becomes a circle when both half extents
		// equal the radius. Distances scale with the UI, including on resize.
		vec2 q = abs(p - shapes[i].xy) - (half_size - radius);
		float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
		closest = min(closest, dist);
		edge = min(edge, abs(dist));
	}
	// Merge adjacent offers, but keep controls inside a highlighted panel outlined.
	if (!separate_outlines) {
		edge = abs(closest);
	}
	// A two-unit gold stroke, with only one display pixel of edge antialiasing.
	float pixel = max(fwidth(edge), 0.0001);
	float stroke = clamp(0.5 + (1.0 - edge) / pixel, 0.0, 1.0);
	COLOR = mix(vec4(shade.rgb, shade.a * step(0.0, closest)), outline, stroke);
}
