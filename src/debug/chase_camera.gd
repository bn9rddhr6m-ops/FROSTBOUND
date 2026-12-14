class_name ChaseCamera
extends Camera3D
## Debug/showcase camera: circles the crawler from outside (--chase-cam).
## Handy for checking the exterior model and its animation, and for recording
## demo videos with --write-movie.

var crawler: Crawler
var distance: float = 17.0
var height: float = 3.5
## Degrees per second around the crawler.
var orbit_speed: float = 14.0
var _angle: float = 35.0


func _ready() -> void:
	# Moved every rendered frame from the interpolated hull pose, so it must
	# not be interpolated a second time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	if crawler == null:
		return
	if not current:
		make_current()  # the local player's camera claims itself on spawn
	_angle += orbit_speed * delta
	var centre: Vector3 = crawler.get_global_transform_interpolated().origin + Vector3(0.0, 1.0, 0.0)
	var dir := Vector3(sin(deg_to_rad(_angle)), 0.0, cos(deg_to_rad(_angle)))
	global_position = centre + dir * distance + Vector3(0.0, height, 0.0)
	look_at(centre, Vector3.UP)
