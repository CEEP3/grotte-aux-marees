// Les filaments lumineux : des traits qui avancent dans le sens du flux, à la vitesse des objets.
// La couleur des sommets porte le niveau du filament (rouge = niveau / 3) : Mk2 et Mk3 vont plus vite et changent de teinte.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 couleur : source_color = vec3(0.20, 0.88, 0.80);
uniform float vitesse = 1.5;
uniform float actif = 1.0;

void fragment() {
	float niv = clamp(round(COLOR.r * 3.0), 1.0, 3.0);
	vec3 teinte = niv < 1.5 ? couleur : (niv < 2.5 ? vec3(0.35, 0.65, 1.0) : vec3(0.85, 0.45, 1.0));
	float x = UV.x * 3.0 - TIME * vitesse * niv * 3.0 * actif;
	float trait = smoothstep(0.35, 0.5, fract(x)) * (1.0 - smoothstep(0.7, 0.85, fract(x)));
	float bord = smoothstep(0.30, 0.5, abs(UV.y - 0.5));
	vec3 c = teinte * (0.35 + 0.25 * (1.0 - bord)) + teinte * trait * 1.4;
	ALBEDO = c;
	EMISSION = c;
}
