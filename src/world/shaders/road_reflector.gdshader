shader_type spatial;
// Retro-reflector plate on a road pole. It sends the roof searchlight straight
// back, so in the beam it blazes through any fog; outside the beam it is a
// dull dark plate that the fog swallows like everything else.
render_mode unshaded, cull_disabled, fog_disabled;

uniform float beam_on = 0.0;
uniform vec3 beam_origin = vec3(0.0);
uniform vec3 beam_forward = vec3(0.0, 0.0, -1.0);
uniform float beam_cos = 0.9;
uniform float beam_range = 100.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.55, 0.12);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to_plate = world_pos - beam_origin;
	float dist = length(to_plate);
	float inside = smoothstep(beam_cos - 0.01, beam_cos + 0.01, dot(normalize(to_plate), normalize(beam_forward)));
	float reach = 1.0 - smoothstep(beam_range * 0.8, beam_range, dist);
	float lit = beam_on * inside * reach;
	// Fog is off for this pass, so an unlit plate must not show at all:
	// out of the beam it is simply not there (the fogged post still is).
	if (lit < 0.02) {
		discard;
	}
	ALBEDO = glow_color * 6.0 * lit;
}
