// La mer qui entre dans la grotte : transparente, vagues douces, reflets qui dansent comme sous une lumière.
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform vec4 couleur : source_color = vec4(0.03, 0.24, 0.31, 0.45);
uniform vec3 lueur : source_color = vec3(0.12, 0.55, 0.55);

varying vec3 pos_monde;

void vertex() {
	pos_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(pos_monde.x * 0.9 + TIME * 1.1) * 0.02 + cos(pos_monde.z * 0.8 + TIME * 0.9) * 0.02;
}

// Des reflets en taches, sans motif régulier.
float taches(vec2 p) {
	float a = sin(p.x * 1.7 + TIME * 0.6) + sin(p.y * 1.9 - TIME * 0.5);
	float b = sin((p.x + p.y) * 1.3 + TIME * 0.8) + sin((p.x - p.y) * 2.1 - TIME * 0.4);
	return (a + b) * 0.25;
}

void fragment() {
	float r = taches(pos_monde.xz) + taches(pos_monde.xz * 1.9 + 3.0) * 0.5;
	float eclat = smoothstep(0.55, 0.95, r);
	ALBEDO = couleur.rgb;
	ALPHA = couleur.a;
	EMISSION = couleur.rgb * 0.15 + lueur * eclat * 0.22;
	ROUGHNESS = 0.1;
	SPECULAR = 0.6;
}
