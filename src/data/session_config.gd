class_name SessionConfig
extends Resource
## Rules of one match. Numbers are guesses until the first playtest.

## Briefing before the engine unlocks, s. The host can skip it (Enter).
@export var briefing_seconds: float = 20.0
## The crawler wins when its centre is this close to the evac beacon, m.
@export var evac_radius: float = 14.0
## Defeat when every player has been frozen (warmth 0) for this long, s.
## Placeholder until body heat and revival arrive in milestone M2.
@export var freeze_defeat_seconds: float = 30.0
