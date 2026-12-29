shader_type canvas_item;
render_mode unshaded;
#include "res://assets/shaders/expedition_pixel.gdshaderinc"

uniform vec4 portrait_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool chamfered = false;

void fragment() {
	float grid = chamfered ? 48.0 : 40.0;
	vec2 offset = abs((floor(UV * grid) + vec2(0.5)) / grid - vec2(0.5));
	float mask = chamfered ? step(offset.x + offset.y, 1.0 - 8.0 / 48.0) : step(length(offset), 0.5);
	vec4 portrait = texture(TEXTURE, portrait_region.xy + UV * portrait_region.zw);
	COLOR = vec4(expedition_color(portrait.rgb), portrait.a * mask);
}
