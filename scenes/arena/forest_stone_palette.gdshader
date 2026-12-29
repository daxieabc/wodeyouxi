shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/expedition_pixel.gdshaderinc"

uniform vec4 shadow : source_color;
uniform vec4 side : source_color;
uniform vec4 facet : source_color;
uniform vec4 face : source_color;
uniform vec4 light : source_color;
uniform vec4 moss : source_color;

void fragment() {
	vec3 source = COLOR.rgb;
	float value = dot(source, vec3(0.2126, 0.7152, 0.0722));
	vec3 stone = shadow.rgb;
	if (value >= 0.30) {
		stone = side.rgb;
	}
	if (value >= 0.46) {
		stone = facet.rgb;
	}
	if (value >= 0.55) {
		stone = face.rgb;
	}
	if (value >= 0.66) {
		stone = light.rgb;
	}
	if (source.g > source.r - 0.035 && source.g - source.b > 0.12) {
		stone = moss.rgb;
	}
	COLOR.rgb = expedition_color(stone);
}
