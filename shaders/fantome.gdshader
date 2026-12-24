// L'aperçu d'un bâtiment avant de le poser : vert si c'est possible, rouge sinon.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 couleur : source_color = vec3(0.3, 1.0, 0.6);

void fragment() {
	float b = 0.55 + 0.25 * sin(TIME * 5.0);
	ALBEDO = couleur * b;
	ALPHA = 0.55;
}
