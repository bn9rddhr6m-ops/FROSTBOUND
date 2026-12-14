class_name CrawlerConfig
extends Resource
## Tuning data for a tracked crawler. One .tres per vehicle variant,
## so balancing never needs code changes.

@export_group("Body")
@export var mass: float = 12000.0
## Outer hull size in metres (x = width, y = height, z = length; forward is -Z).
@export var hull_size: Vector3 = Vector3(5.0, 3.2, 12.0)
@export var center_of_mass: Vector3 = Vector3(0.0, -1.0, 0.0)

@export_group("Suspension")
@export_range(2, 12) var wheels_per_side: int = 5
@export var track_half_width: float = 2.4
## Height of ray origins above the hull bottom.
@export var ray_height: float = 0.6
@export var suspension_rest_length: float = 1.0
@export var wheel_radius: float = 0.5
## Spring force per contact, N per metre of compression.
@export var spring_stiffness: float = 45000.0
## Damper force per contact, N per m/s of vertical speed.
@export var damping: float = 9000.0

@export_group("Drive")
## Total track force at full throttle, N.
@export var max_drive_force: float = 70000.0
## Top speed in m/s (12 m/s ~ 43 km/h).
@export var max_speed: float = 11.0
## Sideways grip per contact, N per m/s of sliding.
@export var lateral_grip: float = 7000.0
## Drag while coasting, N per m/s per contact.
@export var rolling_resistance: float = 300.0
## Drag while no input is held (engine brake), N per m/s per contact.
@export var brake_grip: float = 2500.0
## Max horizontal track force as a fraction of contact load (snow friction).
@export var friction_coefficient: float = 0.9
## Extra yaw torque when steering, N*m. Real tracks skid-steer; this keeps it responsive.
@export var turn_assist_torque: float = 260000.0

@export_group("Crew")
## The rear hatch only lets people climb in at or below this speed, km/h.
@export var hatch_entry_max_speed_kmh: float = 5.0
