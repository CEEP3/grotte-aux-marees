// Le sol de la grotte : couleur des sommets, grille visible en mode construction, reflets humides en bas.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

uniform float grille = 0.0;
uniform float eau = -0.35;
uniform float personne = 0.0;   // 1 à la première personne : sol vu de près, sans reflet éblouissant

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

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
	// De près, la roche a du grain (deux échelles de bruit).
	float grain = bruit(pos_monde.xz * 3.0 + pos_monde.y * 2.0) * 0.6 + bruit(pos_monde.xz * 11.0) * 0.4;
	c *= mix(1.0, 0.7 + grain * 0.55, personne);
	ALBEDO = c;
	ROUGHNESS = mix(rugosite, 0.95, personne);
	SPECULAR = mix(0.5, 0.12, personne);
}
