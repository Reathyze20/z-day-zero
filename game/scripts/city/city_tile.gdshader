// Dlaždice města (0.0.4b, pravidlo 14; Pilot ve městě, pravidlo 5): barva z vrcholů, matná (jako
// `CityMesh.vertex_color_material`). Budova, které vznikl interiér, má id + 1 v UV2.x mezi `hidden_ids`:
// její vrcholy se slijí do jednoho bodu (nulové trojúhelníky), takže zmizí i ze stínu.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float hidden_ids[32];
uniform int hidden_count = 0;

void vertex() {
	for (int i = 0; i < hidden_count; i++) {
		if (abs(UV2.x - hidden_ids[i]) < 0.5) {
			VERTEX = vec3(0.0);
		}
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
