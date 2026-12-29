shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

#include "res://scenes/expedition_room/storybook_ink.gdshaderinc"

void fragment() {
	vec2 center_uv = UV;
#include "res://assets/shaders/expedition_sample.gdshaderinc"
	COLOR = pigment * ink_tint;
}
