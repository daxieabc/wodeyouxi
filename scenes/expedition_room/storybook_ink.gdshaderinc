// Apply opacity, lighting and canvas modulation after resolving each cell.
varying vec4 ink_tint;
void vertex() {
	ink_tint = COLOR;
}
