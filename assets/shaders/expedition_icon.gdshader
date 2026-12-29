shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

varying vec4 icon_tint;
void vertex() {
	icon_tint = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	COLOR = vec4(expedition_color(source.rgb), source.a) * icon_tint;
}
