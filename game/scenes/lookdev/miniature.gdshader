// Shader „miniatura“ pro prostředí v look-dev: barva z palety (nebo pevná), na ní procedurální
// detail bez ručně malovaných textur:
//  - triplanární šum ve světových souřadnicích (variace barvy a jemná nerovnost povrchu),
//  - falešné AO u paty stěn podle výšky ve světě,
//  - světlejší hrany podle normály (okraje ploch, které se od kamery odvracejí),
//  - posun odstínu a světlosti podle instance.
// Logiku zrcadlí statické funkce v lookdev_level.gd (triplanar_weights, ground_ao, instance_seed).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D palette_tex : source_color, filter_nearest, hint_default_white;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness = 0.9;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
// Hustota šumu (opakování na metr) a druhá, jemnější oktáva.
uniform float noise_scale = 0.25;
uniform float noise_detail_scale = 1.6;
// Variace jasu barvy (0 = žádná).
uniform float noise_color = 0.18;
// Nerovnost povrchu (výška v metrech pro bump).
uniform float noise_bump = 0.015;
uniform float triplanar_sharpness = 4.0;

uniform float ao_height = 1.2;
uniform float ao_strength = 0.35;

uniform float edge_light = 0.18;
uniform float edge_power = 3.0;

// Největší posun odstínu (v radiánech kolem šedé osy) a světlosti.
uniform float hue_shift = 0.12;
uniform float value_shift = 0.08;

instance uniform float instance_seed = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 triplanar_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(triplanar_sharpness));
	return w / max(w.x + w.y + w.z, 0.0001);
}

float triplanar_noise(vec3 p, vec3 w, float scale) {
	float nx = texture(noise_tex, p.zy * scale).r;
	float ny = texture(noise_tex, p.xz * scale).r;
	float nz = texture(noise_tex, p.xy * scale).r;
	return nx * w.x + ny * w.y + nz * w.z;
}

float ground_ao(float y, float normal_y) {
	float near_ground = 1.0 - smoothstep(0.0, max(ao_height, 0.001), y);
	float vertical = 1.0 - smoothstep(0.5, 0.9, abs(normal_y));
	return 1.0 - ao_strength * near_ground * vertical;
}

// Otočení odstínu kolem šedé osy (Rodriguesova rotace), jas zůstává skoro stejný.
vec3 rotate_hue(vec3 c, float angle) {
	vec3 k = vec3(0.57735);
	float ca = cos(angle);
	return c * ca + cross(k, c) * sin(angle) + k * dot(k, c) * (1.0 - ca);
}

void fragment() {
	vec3 albedo = texture(palette_tex, UV).rgb * base_color.rgb;

	vec3 w = triplanar_weights(world_normal);
	float n = triplanar_noise(world_pos, w, noise_scale) * 0.65
		+ triplanar_noise(world_pos, w, noise_scale * noise_detail_scale * 4.0) * 0.35;
	albedo *= 1.0 + (n - 0.5) * 2.0 * noise_color;

	albedo = rotate_hue(albedo, instance_seed * hue_shift);
	albedo *= 1.0 + fract(instance_seed * 7.31 + 0.5) * 2.0 * value_shift - value_shift;

	albedo *= ground_ao(world_pos.y, world_normal.y);

	// Nerovnost: výšková mapa z šumu převedená na normálu přes derivace v obrazovce
	// (bump mapping bez tangent, Mikkelsen 2010).
	float h = n * noise_bump;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	vec3 bumped = normalize(abs(det) * NORMAL - grad);

	// Světlejší hrany: plochy skloněné od kamery zesvětlí (náhrada odřených hran z vertex colors).
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), edge_power);
	albedo = mix(albedo, min(albedo * 1.6 + 0.08, vec3(1.0)), rim * edge_light);

	ALBEDO = clamp(albedo, 0.0, 1.0);
	NORMAL = bumped;
	ROUGHNESS = roughness;
}
