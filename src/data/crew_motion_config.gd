class_name CrewMotionConfig
extends Resource
## How the crawler's motion reaches a crew member walking inside it.
## All numbers are first guesses, tune them in play.

@export_group("Push")
## Horizontal felt acceleration a standing player resists without sliding, m/s^2.
## Above it, the rest pushes the player (hard braking, sharp turns, steep slopes).
@export var floor_grip: float = 2.0
## Fraction of the excess acceleration that turns into a push while on the floor.
@export_range(0.0, 1.0) var floor_push_scale: float = 0.7
## Fraction applied while airborne (jumping): no grip, so you drift with physics.
@export_range(0.0, 1.0) var air_push_scale: float = 1.0
## How fast a player regains footing, 1/s (friction on the push). Under a
## steady push the player drifts at push / recovery m/s.
@export var stagger_recovery: float = 2.5
## Hard cap on stagger speed, m/s.
@export var max_stagger_speed: float = 3.0

@export_group("Camera sway")
## Head offset per m/s^2 of felt acceleration (beyond plain gravity), metres.
@export var sway_offset_gain: float = 0.012
## Head tilt per m/s^2, radians.
@export var sway_tilt_gain: float = 0.006
@export var max_sway_offset: float = 0.12
@export var max_sway_tilt: float = 0.08
## Spring stiffness and damping of the head (1/s^2 and 1/s).
@export var sway_stiffness: float = 90.0
@export var sway_damping: float = 12.0

@export_group("Engine rumble")
## Head shake amplitude at full speed, metres. Zero disables it.
@export var rumble_amplitude: float = 0.006
@export var rumble_frequency: float = 11.0
