// Les filaments lumineux : des traits qui avancent dans le sens du flux, à la vitesse des objets.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 couleur : source_color = vec3(0.20, 0.88, 0.80);
uniform float vitesse = 1.5;
uniform float actif = 1.0;

void fragment() {
	float x = UV.x * 3.0 - TIME * vitesse * 3.0 * actif;
	float trait = smoothstep(0.35, 0.5, fract(x)) * (1.0 - smoothstep(0.7, 0.85, fract(x)));
	float bord = smoothstep(0.30, 0.5, abs(UV.y - 0.5));
	vec3 c = couleur * (0.35 + 0.25 * (1.0 - bord)) + couleur * trait * 1.4;
	ALBEDO = c;
	EMISSION = c;
}
