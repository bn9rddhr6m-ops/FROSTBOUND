class_name WindshieldConfig
extends Resource
## How fast the cab's windshield ices over and what clears it.
## Numbers are guesses until the first playtest.

## The glass only ices below this outside temperature, °C.
@export var freeze_below: float = -5.0
## Frost added per second in calm air (0..1 per s): ~2 min to ice over.
@export var frost_rate: float = 0.0085
## Wind speeds it up: rate x (1 + wind_factor x wind), wind 0..1.
@export var wind_factor: float = 0.8
## Each division of the heating line melts this much per second. Two
## divisions keep the glass clear even in the blizzard; one only in calm air.
@export var clear_per_division: float = 0.008
## One person scraping from the cab step clears this much per second.
@export var scrape_rate: float = 0.35
## Scraping is only possible when the crawler is this slow, km/h.
@export var scrape_max_speed_kmh: float = 5.0
## How far from the scrape point a player can reach the glass, m.
@export var scrape_reach: float = 1.6
