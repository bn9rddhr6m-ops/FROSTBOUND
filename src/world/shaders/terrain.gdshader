shader_type spatial;
// Region terrain: heights come from the baked height map (vertex displacement
// on flat LOD grids), the look is procedural snow, rock, sea ice and packed
// road snow. No textures from outside: every pattern is generated noise.

render_mode diffuse_lambert, specular_schlick_ggx;

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D mask_map : filter_linear_mipmap, repeat_disable;
// Seamless normal maps generated in-engine (NoiseTexture2D).
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D drift_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;

uniform vec2 terrain_origin;   // world xz of sample (0, 0)
uniform vec2 terrain_samples;  // width, depth in samples
uniform float cell = 4.0;
uniform float skirt_depth = 8.0;
// Prevailing wind (xz, normalised): sastrugi ridges run across it.
uniform vec2 wind = vec2(0.8, 0.6);

uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 1.0);
uniform vec3 snow_shadow_tint : source_color = vec3(0.80, 0.87, 1.0);
uniform vec3 packed_color : source_color = vec3(0.74, 0.76, 0.79);
uniform vec3 rock_color : source_color = vec3(0.16, 0.15, 0.145);
uniform vec3 rock_color_2 : source_color = vec3(0.27, 0.24, 0.21);
uniform vec3 ice_color : source_color = vec3(0.42, 0.56, 0.66);
uniform float sparkle_density = 0.985;

varying vec3 world_pos;

vec2 height_uv(vec2 xz) {
	return ((xz - terrain_origin) / cell + 0.5) / terrain_samples;
}

// Beyond the baked map the land keeps going: the edge height plus distant
// ridges, so the horizon is never a cut-off. Sea ice stays flat.
float height_at(vec2 xz) {
	vec2 uv = height_uv(xz);
	vec2 inside = clamp(uv, vec2(0.0), vec2(1.0));
	float h = textureLod(height_map, inside, 0.0).r;
	float out_m = length((uv - inside) * terrain_samples) * cell;
	if (out_m > 0.0) {
		// Average the edge over a few hundred metres, or its profile would be
		// extruded outwards in long stripes.
		float avg = 0.0;
		for (int i = -2; i <= 2; i++) {
			for (int j = -2; j <= 2; j++) {
				vec2 o = vec2(float(i), float(j)) * 220.0 / cell / terrain_samples;
				avg += textureLod(height_map, clamp(inside + o, vec2(0.0), vec2(1.0)), 0.0).r;
			}
		}
		avg /= 25.0;
		h = mix(h, avg, smoothstep(0.0, 600.0, out_m));
		float sea = textureLod(mask_map, inside, 0.0).g;
		float ridge = 1.0 - abs(textureLod(variation, xz * 0.00011, 0.0).r * 2.0 - 1.0);
		float rough = textureLod(variation, xz * 0.0007 + 0.3, 0.0).r;
		h += (ridge * ridge * 520.0 + rough * 90.0) * smoothstep(0.0, 2500.0, out_m) * (1.0 - sea);
	}
	return h;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Distance to the nearest cell edge: crack lines in sea ice.
float crack(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash12(i + g), hash12(i + g + 17.0));
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

vec3 unpack(vec3 n) {
	return n * 2.0 - 1.0;
}

// Tangent-space detail (xy = slope, z up) added onto a world normal.
vec3 perturb(vec3 n, vec3 detail, float strength) {
	return normalize(n + vec3(detail.x, 0.0, detail.y) * strength);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height_at(w.xz);
	// COLOR.r marks skirt vertices: they hang below the edge to hide LOD seams.
	VERTEX.y = h - COLOR.r * skirt_depth;
	world_pos = vec3(w.x, VERTEX.y, w.z);
}

void fragment() {
	vec2 xz = world_pos.xz;
	float dist = length(world_pos - CAMERA_POSITION_WORLD);
	// Terrain normal from the height map, per pixel.
	float e = cell;
	float hl = height_at(xz - vec2(e, 0.0));
	float hr = height_at(xz + vec2(e, 0.0));
	float hd = height_at(xz - vec2(0.0, e));
	float hu = height_at(xz + vec2(0.0, e));
	vec3 n = normalize(vec3(hl - hr, 2.0 * e, hd - hu));
	vec4 m = texture(mask_map, height_uv(xz));
	float road = m.r;
	float ice = m.g;
	float exposed = m.a;
	vec2 inside_uv = height_uv(xz);
	float outside = step(0.001, length(inside_uv - clamp(inside_uv, 0.0, 1.0)));
	road *= 1.0 - outside;
	ice *= 1.0 - outside;
	exposed *= 1.0 - outside;

	// Large-scale variation so no two slopes look alike.
	float v1 = texture(variation, xz * 0.0021).r;
	float v2 = texture(variation, xz * 0.017 + 0.37).r;
	float near = 1.0 - smoothstep(60.0, 400.0, dist);

	// --- Rock: steep faces and wind-scoured crests. Snow clings to ledges.
	float steep = 1.0 - smoothstep(0.5, 0.78, n.y + (v2 - 0.5) * 0.25);
	float rock = clamp(max(steep, exposed * (0.6 + v1 * 0.8)), 0.0, 1.0);
	rock *= 1.0 - road;
	rock *= 1.0 - ice;
	// Triplanar rock detail (cliffs are vertical, so no top-down projection).
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 rx = unpack(texture(rock_normal, world_pos.zy * 0.11).rgb);
	vec3 ry = unpack(texture(rock_normal, world_pos.xz * 0.11).rgb);
	vec3 rz = unpack(texture(rock_normal, world_pos.xy * 0.11).rgb);
	vec3 rock_n = normalize(n + (vec3(0.0, rx.y, rx.x) * bw.x + vec3(ry.x, 0.0, ry.y) * bw.y + vec3(rz.x, rz.y, 0.0) * bw.z) * 0.9);
	float strata = texture(variation, vec2(world_pos.y * 0.09, v1 * 0.3)).r;
	vec3 rock_albedo = mix(rock_color, rock_color_2, strata * 0.7 + v2 * 0.3);
	// Snow settles on the upward-facing parts of the rock.
	float ledge_snow = smoothstep(0.55, 0.85, rock_n.y + (v2 - 0.5) * 0.3) * (1.0 - exposed * 0.6);
	rock *= 1.0 - ledge_snow * 0.85;

	// --- Snow: wind ripples (sastrugi) across the wind, fine grain up close.
	vec2 along = vec2(dot(xz, wind), dot(xz, vec2(-wind.y, wind.x)));
	vec3 drift = unpack(texture(drift_normal, along * vec2(0.03, 0.018)).rgb) + unpack(texture(drift_normal, along * vec2(0.11, 0.05) + 0.5).rgb) * 0.5;
	vec3 grain = unpack(texture(grain_normal, xz * 0.55).rgb);
	vec3 drift_world = vec3(drift.x * wind.x - drift.y * wind.y, 0.0, drift.x * wind.y + drift.y * wind.x);
	vec3 snow_n = normalize(n + drift_world * 0.1 * (0.3 + v1) + vec3(grain.x, 0.0, grain.y) * 0.25 * near);
	// Soft wind-packed undulations, a few metres across.
	float b0 = texture(variation, xz * 0.045).r;
	float bx = texture(variation, (xz + vec2(0.6, 0.0)) * 0.045).r;
	float bz = texture(variation, (xz + vec2(0.0, 0.6)) * 0.045).r;
	snow_n = normalize(snow_n + vec3(b0 - bx, 0.0, b0 - bz) * 0.5 * (1.0 - smoothstep(150.0, 600.0, dist)));
	vec3 snow_albedo = mix(snow_color, snow_shadow_tint, v2 * 0.25 + (1.0 - n.y) * 0.4);

	// --- Packed road snow: compacted, slightly grey, a few darker streaks.
	float streak = texture(variation, vec2(dot(xz, vec2(0.7, 0.7)) * 0.01, dot(xz, vec2(-0.7, 0.7)) * 0.25)).r;
	vec3 road_albedo = packed_color * (0.92 + streak * 0.12);
	vec3 road_n = normalize(n + vec3(grain.x, 0.0, grain.y) * 0.25 * near);

	// --- Sea ice: blue-grey plates, white crack lines, wind-blown snow patches.
	// Pressure cracks: warped cells, so the plates are irregular, not tiles.
	vec2 warp = vec2(texture(variation, xz * 0.004).r, texture(variation, xz * 0.004 + 0.5).r) - 0.5;
	float c = crack(xz * 0.022 + warp * 3.0);
	float c2 = crack(xz * 0.09 + warp * 5.0 + 3.1);
	float cracks = (1.0 - smoothstep(0.0, 0.025, c)) * 0.8 + (1.0 - smoothstep(0.0, 0.02, c2)) * 0.35 * near;
	float ice_snow = smoothstep(0.45, 0.7, v2 + texture(variation, xz * 0.006).r * 0.5 - 0.25);
	vec3 ice_albedo = mix(ice_color * (0.85 + v1 * 0.3), vec3(0.85, 0.9, 0.95), clamp(cracks, 0.0, 1.0));
	ice_albedo = mix(ice_albedo, snow_color, ice_snow);
	float ice_rough = mix(0.28, 0.75, max(ice_snow, cracks * 0.5));

	// --- Blend.
	float snow_w = (1.0 - rock) * (1.0 - road) * (1.0 - ice);
	float road_w = road * (1.0 - ice * 0.0);
	float ice_w = ice * (1.0 - road);
	vec3 albedo = snow_albedo * snow_w + road_albedo * road_w + ice_albedo * ice_w + rock_albedo * rock;
	vec3 nrm = normalize(snow_n * snow_w + road_n * road_w + n * ice_w + rock_n * rock + n * 0.001);
	float rough = 0.82 * snow_w + 0.65 * road_w + ice_rough * ice_w + 0.9 * rock;

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = mix(0.5, 0.35, rock) * (1.0 - ice_w * 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	// Light scatters inside snow: soft, slightly blue shadow edges.
	SSS_STRENGTH = 0.35 * snow_w;
	// Sparkle: a few ice crystals per square decimetre catch the light, each
	// at its own angle. Only up close, and only on fresh snow.
	vec2 cellp = floor(xz * 18.0);
	float r = hash12(cellp + floor(VIEW * 6.0).xy * 3.7);
	float glint = step(sparkle_density, r) * (1.0 - smoothstep(8.0, 45.0, dist)) * snow_w;
	SPECULAR = mix(SPECULAR, 1.0, glint);
	ROUGHNESS = mix(ROUGHNESS, 0.04, glint);
}
