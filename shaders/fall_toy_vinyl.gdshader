shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool has_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_depth : hint_range(0.0, 2.0) = 0.55;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.85;
uniform vec4 crevice_tint : source_color = vec4(0.68, 0.82, 0.98, 1.0);
uniform float roughness_val : hint_range(0.04, 1.0) = 0.34;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.48;
uniform vec4 rim_color : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform float rim_power : hint_range(0.5, 8.0) = 2.6;
uniform bool use_vertex_ao = true;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (has_albedo_tex) {
		base_col *= texture(albedo_tex, UV).rgb;
	}

	float v_ao = 1.0;
	if (use_vertex_ao) {
		v_ao = clamp(COLOR.r, 0.38, 1.0);
		float ao_factor = mix(1.0, v_ao, ao_strength);
		// Pastel sky-blue crevice modulation keeps shadows plump and creamy instead of muddy gray
		vec3 ao_tint = mix(crevice_tint.rgb, vec3(1.0), ao_factor);
		base_col *= ao_tint * mix(0.80, 1.0, ao_factor);
		AO = mix(1.0, v_ao, ao_strength * 0.55);
	}

	ALBEDO = base_col;
	METALLIC = metallic_val;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.48;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, rim_power);
	float ao_rim_mask = use_vertex_ao ? mix(0.55, 1.0, v_ao) : 1.0;
	EMISSION = rim_color.rgb * (fres * rim_strength * 0.34 * ao_rim_mask);
}
