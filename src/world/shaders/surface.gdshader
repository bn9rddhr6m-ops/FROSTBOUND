shader_type spatial;
// One procedural material for everything built by hand at a station: painted
// or bare steel, corrugated sheeting, concrete, wood. World-space triplanar
// noise, rust where water runs, grime near the floor, snow on top outdoors.
// No textures from outside.

uniform vec3 base_color : source_color = vec3(0.4);
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
// 0 = none. Rust streaks run down from edges and bolts.
uniform float rust : hint_range(0.0, 1.0) = 0.0;
// Corrugation: ridge period in metres (0 = flat) and the axis the profile
// varies along (0 = auto: vertical ridges on walls, 1 = world x, 2 = world z).
uniform float corrugation = 0.0;
uniform int corrugation_axis = 0;
// Concrete-like speckle and pores.
uniform float speckle : hint_range(0.0, 1.0) = 0.0;
// Wood grain along the given axis (0 = none, 1 = x, 2 = y, 3 = z).
uniform int wood_axis = 0;
// Dark grime this high above the floor (0 = none).
uniform float grime_height = 0.0;
uniform float floor_level = 0.0;
// Snow settles on upward faces outdoors.
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
// Paint chipping to the colour below.
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform vec3 under_color : source_color = vec3(0.32, 0.22, 0.16);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float tri(vec3 p, vec3 n, float scale) {
	vec3 b = pow(abs(n), vec3(4.0));
	b /= b.x + b.y + b.z;
	return texture(noise_tex, p.zy * scale).r * b.x + texture(noise_tex, p.xz * scale).r * b.y + texture(noise_tex, p.xy * scale).r * b.z;
}

void fragment() {
	vec3 n = normalize(wnrm);
	float big = tri(wpos, n, 0.07);
	float mid = tri(wpos, n, 0.45);
	float fine = tri(wpos, n, 3.1);
	vec3 albedo = base_color * (0.86 + big * 0.18 + fine * 0.08);
	float rough = roughness;
	float metal = metallic;
	vec3 nrm = n;

	if (corrugation > 0.0) {
		// Direction across the ridges. Walls get vertical ridges.
		vec3 across = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		if (corrugation_axis == 1) { across = vec3(1.0, 0.0, 0.0); }
		if (corrugation_axis == 2) { across = vec3(0.0, 0.0, 1.0); }
		float ph = dot(wpos, across) / corrugation * 6.2831853;
		nrm = normalize(nrm + across * sin(ph) * 0.55);
		albedo *= 0.94 + 0.06 * cos(ph);
	}
	if (speckle > 0.0) {
		float pores = smoothstep(0.62, 0.7, fine) * speckle;
		albedo *= 1.0 - pores * 0.35 + (mid - 0.5) * 0.15 * speckle;
		rough = clamp(rough + pores * 0.1, 0.0, 1.0);
		nrm = normalize(nrm + (vec3(fine, 0.0, mid) - 0.5) * 0.12 * speckle);
	}
	if (wood_axis > 0) {
		float along = wood_axis == 1 ? wpos.x : (wood_axis == 2 ? wpos.y : wpos.z);
		vec2 cross_p = wood_axis == 1 ? wpos.yz : (wood_axis == 2 ? wpos.xz : wpos.xy);
		float grain = texture(noise_tex, vec2(along * 0.08, dot(cross_p, vec2(2.7, 3.1)))).r;
		albedo *= 0.8 + grain * 0.35;
	}
	if (wear > 0.0) {
		// Small chips, mostly on edges of noise blobs: coverage grows with wear.
		float t = 0.74 - wear * 0.16;
		float chip = smoothstep(t, t + 0.02, mid * 0.45 + fine * 0.55);
		albedo = mix(albedo, under_color * (0.8 + fine * 0.3), chip);
		rough = mix(rough, 0.85, chip);
	}
	if (rust > 0.0) {
		// Streaks: noise stretched vertically, stronger lower down a surface.
		// Narrow vertical runs, denser where the big noise says water collects.
		float streak = texture(noise_tex, vec2(dot(wpos.xz, vec2(0.9, 0.7)) * 3.2, wpos.y * 0.06)).r;
		float r = smoothstep(0.62, 0.82, streak * 0.75 + big * 0.35) * rust;
		vec3 rust_col = mix(vec3(0.33, 0.14, 0.06), vec3(0.52, 0.27, 0.12), fine);
		albedo = mix(albedo, rust_col, r);
		rough = mix(rough, 0.92, r);
		metal = mix(metal, 0.0, r);
	}
	if (grime_height > 0.0) {
		float g = 1.0 - smoothstep(floor_level, floor_level + grime_height * (0.6 + mid * 0.8), wpos.y);
		albedo *= 1.0 - g * 0.45;
	}
	if (snow_cover > 0.0) {
		float up = smoothstep(0.35, 0.75, n.y + (mid - 0.5) * 0.4);
		float sn = up * snow_cover;
		albedo = mix(albedo, vec3(0.9, 0.93, 0.98), sn);
		rough = mix(rough, 0.8, sn);
		metal = mix(metal, 0.0, sn);
		nrm = normalize(mix(nrm, n, sn));
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	EMISSION = emission_color * emission_energy;
}
