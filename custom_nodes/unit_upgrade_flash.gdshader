shader_type canvas_item;
render_mode unshaded;

uniform vec4 flash_color : source_color = vec4(1.0);

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	COLOR = vec4(flash_color.rgb, pixel.a * COLOR.a);
}
