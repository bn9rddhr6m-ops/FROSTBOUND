shader_type spatial;
// Surfaces of modelled station buildings (glTF from tools/blender/station).
// UV is a box projection in metres (tiles a photo-scan), UV2 is an atlas of
// baked masks: R ambient occlusion, G edge curvature, B crevice occlusion.
// The masks drive grime in corners, worn paint on edges and snow that
// settles only on exposed upward faces outdoors.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : hint_default_white, filter_linear_mipmap;
uniform bool has_arm = false;
uniform float uv_scale = 0.5;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float normal_strength = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.9;
uniform float grime : hint_range(0.0, 1.0) = 0.4;
uniform vec4 grime_color : source_color = vec4(0.16, 0.13, 0.1, 1.0);
uniform float edge_wear : hint_range(0.0, 1.0) = 0.5;
uniform vec4 edge_color : source_color = vec4(0.32, 0.3, 0.28, 1.0);
uniform float edge_roughness : hint_range(0.0, 1.0) = 0.45;
uniform float edge_metallic : hint_range(0.0, 1.0) = 0.6;
uniform float macro : hint_range(0.0, 0.5) = 0.12;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform vec4 snow_color : source_color = vec4(0.88, 0.92, 0.98, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03) * 0.28 + vnoise(p * 4.1) * 0.17;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 alb = texture(albedo_tex, uv).rgb * tint.rgb;
	vec3 arm = has_arm ? texture(arm_tex, uv).rgb : vec3(1.0, roughness, metallic);
	vec4 m = texture(mask_tex, UV2);
	float big = fbm(wpos * 0.35);
	float fine = fbm(wpos * 4.0);

	// Break up tiling with a slow tone drift.
	alb *= 1.0 + (big - 0.5) * 2.0 * macro;

	// Grime collects in crevices and occluded corners and runs down a bit.
	float streak = vnoise(vec3(wpos.x * 6.0, wpos.y * 0.35, wpos.z * 6.0));
	float g = (1.0 - m.b) * 1.2 + (1.0 - m.r) * 0.45;
	g *= 0.55 + fine * 0.6 + streak * 0.35;
	g = clamp(g * grime * 1.4, 0.0, 1.0);
	alb = mix(alb, alb * grime_color.rgb * 2.2, g);

	// Worn paint on exposed edges.
	float e = smoothstep(0.42, 0.8, m.g * (0.45 + fine * 1.1)) * edge_wear;
	alb = mix(alb, edge_color.rgb, e);
	float rough = mix(arm.g, edge_roughness, e) + g * 0.15;
	float metal = mix(arm.b, edge_metallic, e);

	// Snow sits on exposed faces that point up (outdoor parts only).
	float up = wnrm.y + (big - 0.5) * 0.35 + (fine - 0.5) * 0.15;
	float s = snow_cover * smoothstep(0.5, 0.78, up) * smoothstep(0.35, 0.75, m.r);
	alb = mix(alb, snow_color.rgb, s);
	rough = mix(rough, 0.72, s);
	metal = mix(metal, 0.0, s);

	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = metal;
	NORMAL_MAP = mix(texture(normal_tex, uv).rgb, vec3(0.5, 0.5, 1.0), s * 0.8);
	NORMAL_MAP_DEPTH = normal_strength;
	AO = mix(1.0, m.r * mix(1.0, m.b, 0.6) * arm.r, ao_strength);
	AO_LIGHT_AFFECT = 0.35;
	SSS_STRENGTH = s * 0.3;
}
