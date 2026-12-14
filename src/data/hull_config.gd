class_name HullConfig
extends Resource
## How the crawler takes and shrugs off blows, and what scrap repairs.
## Numbers are guesses until the first playtest.

## A hit counts when the crawler loses at least this much speed in one physics
## tick, m/s. Hard braking loses ~0.1; a block of ice at 20 km/h about 4.
@export var impact_threshold: float = 1.2
## Integrity lost per m/s of speed lost above the threshold.
@export var damage_per_mps: float = 6.0
## Two hits closer than this count as one, s.
@export var impact_cooldown: float = 0.6
## Cracks let the cold in: °C/s of extra cabin loss at 0 % integrity (linear).
@export var leak_at_zero: float = 0.05
## Below this integrity the tracks and drive suffer, %.
@export var drive_damage_below: float = 50.0
## Drive force left at 0 % integrity (limping home).
@export var drive_factor_at_zero: float = 0.35
## One scrap crate at the workbench mends this much, %.
@export var repair_per_scrap: float = 40.0
