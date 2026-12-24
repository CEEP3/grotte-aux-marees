// Le sol de la grotte : couleur des sommets, grille visible en mode construction, reflets humides en bas.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform float grille = 0.0;
uniform float eau = -0.35;

varying vec3 pos_monde;
varying vec3 nrm_monde;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nrm_monde = NORMAL;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rugosite = 0.9;
	if (nrm_monde.y > 0.9) {
		vec2 f = abs(fract(pos_monde.xz) - 0.5);
		float ligne = smoothstep(0.455, 0.5, max(f.x, f.y));
		c = mix(c, c * 1.5 + vec3(0.03, 0.10, 0.11), ligne * grille);
	}
	// Les cases que la mer a quittées restent mouillées un moment : plus sombres et brillantes.
	float mouille = 1.0 - smoothstep(0.0, 0.08, pos_monde.y - 0.02);
	c *= mix(1.0, 0.8, mouille * 0.6);
	rugosite = mix(rugosite, 0.35, mouille * 0.6);
	ALBEDO = c;
	ROUGHNESS = rugosite;
}
