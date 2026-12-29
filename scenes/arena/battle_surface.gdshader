shader_type canvas_item;
render_mode unshaded;

#include "res://assets/shaders/expedition_pixel.gdshaderinc"

void fragment() {
	// The controls already use nearest filtering. Keep each line and cutout intact.
	COLOR.rgb = expedition_color(COLOR.rgb);
}
