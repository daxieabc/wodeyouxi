shader_type canvas_item;

uniform vec4 title_bounds;
uniform vec4 paper_tone : source_color;
varying vec2 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 fade_in = smoothstep(title_bounds.xy - vec2(18.0, 4.0), title_bounds.xy + vec2(0.0, 8.0), local_position);
	vec2 fade_out = vec2(1.0) - smoothstep(title_bounds.zw - vec2(0.0, 8.0), title_bounds.zw + vec2(20.0, 1.0), local_position);
	float title_area = fade_in.x * fade_in.y * fade_out.x * fade_out.y;
	// Lift the printed trees and hills while keeping the light fibers and torn edge.
	float luminance = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	float ink = 1.0 - smoothstep(0.36, 0.86, luminance);
	COLOR.rgb = mix(COLOR.rgb, paper_tone.rgb, title_area * ink * 0.88);
}
