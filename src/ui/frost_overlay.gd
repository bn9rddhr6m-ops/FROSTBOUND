class_name FrostOverlay
extends CanvasLayer
## Frost creeping in from the screen edges: the warning that Світлоїди are
## close. Procedural shader, no texture, nothing to license.

const SHADER: String = """
shader_type canvas_item;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float time = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.1; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 uv = UV;
	float edge = max(abs(uv.x - 0.5), abs(uv.y - 0.5)) * 2.0;
	float crystals = fbm(uv * 9.0) * 0.6 + fbm(uv * 31.0 + time * 0.01) * 0.4;
	float reach = 1.0 - amount * 0.75;
	float frost = smoothstep(reach - 0.15, reach + 0.1, edge + (crystals - 0.5) * 0.35);
	COLOR = vec4(0.82, 0.9, 1.0, frost * (0.25 + 0.55 * crystals) * amount);
}
"""

var amount: float = 0.0
var _target: float = 0.0
var _rect: ColorRect
var _material: ShaderMaterial


func _ready() -> void:
	layer = 5
	_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	_rect = ColorRect.new()
	_rect.name = "Frost"
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)


func set_target(value: float) -> void:
	_target = value


func _process(delta: float) -> void:
	# Frost forms slowly and melts slowly.
	amount = move_toward(amount, _target, delta * 0.5)
	_material.set_shader_parameter(&"amount", amount)
	_material.set_shader_parameter(&"time", Time.get_ticks_msec() / 1000.0)
	_rect.visible = amount > 0.01
