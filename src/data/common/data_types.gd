class_name DataTypes
extends RefCounted
## Shared enums for all content Resources.
##
## IMPORTANT: .tres files store enum values as plain ints. Only ever APPEND new
## values at the end of an enum; reordering or deleting silently breaks content.

## The six vehicle module slots of the KV-4 "Mammoth".
## GUESS: the design doc only says "6 vehicle slots"; these names are a proposal.
enum ModuleSlot {
	DRIVE,      ## Engine, transmission, tracks.
	POWER,      ## Generator, batteries.
	HEAT,       ## Stove, cabin and glass heating.
	SENSORS,    ## Searchlight, sonar, radio.
	EXTERIOR,   ## Winch, ram, plough, tether anchors.
	UTILITY,    ## Cargo racks, workshop, tie-down points.
}

## Generator output is split across these electrical lines (design pillar 2).
enum PowerLine {
	NONE,             ## Module draws no generator power.
	TRACTION_BOOST,
	CABIN_HEATING,    ## Cabin and windshield heating.
	SEARCHLIGHT_SONAR,
	EXTERNAL_SYSTEMS, ## Winch and other exterior gear.
}

## The three progression resources.
enum Currency {
	SCRAP,          ## "Брухт": field crafting and repairs during a run.
	GUILD_CREDITS,  ## "Кредити Гільдії": spent at the hub.
	ANOMALY_CORES,  ## "Ядра Аномалій / Креслення": unlock modules.
}

## The four climatic regions on the way to "Полюс-0", in campaign order.
enum Region {
	COASTAL_SHELF,    ## Прибережний Шельф
	RUSTED_CANYON,    ## Іржавий Каньйон
	SHARD_SEA,        ## Мертве Море Осколків
	ZERO_RING,        ## Кільце Нуля
}

## Threat families. Each reacts to a different signal.
enum Threat {
	BLIZZARD_LISTENERS,  ## Слухачі Хуртовини: sound and engine vibration.
	LIGHT_EATERS,        ## Світлоїди: drain heat in darkness, fear searchlights.
	ETHER_MIMICS,        ## Міміки Ефіру: fake signals and lights in storms.
}

## Broad cargo categories, used by UI, loot tables and hub shops.
enum CargoCategory {
	FUEL,
	SCRAP,
	SUPPLIES,  ## Food, medkits, flares, spare parts.
	CONTRACT,  ## Guild delivery jobs, often with handling rules.
	ANOMALY,   ## Anomaly cores and blueprints.
	INTEL,     ## Logbooks, maps, forecasts: reveal slot states and weather ahead.
}

## What a sector mostly is. GUESS: a first list to drive generation and map icons.
enum SectorKind {
	TRAVERSE,   ## Open ground between points of interest.
	RUINS,      ## Lootable structures, exterior work.
	OUTPOST,    ## Safe-ish stop: trade, refuel, contracts.
	HAZARD,     ## Thin ice, crevasses, storms.
	LAIR,       ## Heavy threat presence, high reward.
	FINALE,     ## Region boss or the run's end point.
}

## Numeric stats that modules and weather can modify.
## GUESS: initial list, grow it as systems appear.
enum Stat {
	MAX_SPEED,             ## CrawlerConfig.max_speed
	DRIVE_FORCE,           ## CrawlerConfig.max_drive_force
	FUEL_CONSUMPTION,      ## Litres per minute at full throttle.
	GENERATOR_OUTPUT,      ## kW available for power lines.
	HEAT_OUTPUT,           ## kW of heat into the cabin.
	CABIN_INSULATION,      ## Heat loss multiplier (lower is better).
	ENGINE_NOISE,          ## Attracts Blizzard Listeners.
	SEARCHLIGHT_RANGE,     ## Metres.
	SONAR_RANGE,           ## Metres.
	HULL_ARMOR,            ## Damage reduction from impacts.
	CARGO_SLOTS,           ## Secured tie-down slots.
	WINCH_LENGTH,          ## Metres.
	VISIBILITY,            ## Metres, mostly from weather.
	OUTSIDE_TEMPERATURE,   ## Celsius, mostly from weather.
}


## The five kinds of place on every region map. A region slot fixes the family;
## the run seed picks which PoiData of that family stands there and its state.
enum PoiFamily {
	STATION,    ## Станція магістралі: fuel, supplies. On the main road.
	INDUSTRY,   ## Промисел: port, mine, ship, lab. Deep interiors, best loot.
	SIGNAL,     ## Звʼязок: weather station, radio mast. Intel.
	TRACES,     ## Сліди експедицій: convoys, camps. Contracts, logbooks.
	HAZARD,     ## Небезпека: thin ice, bridge, rockfall. A shortcut, little loot.
}

## What the seed did to a place this run. Same scene, different loot and price.
enum PoiState {
	LOOTED,     ## Little loot, nearly safe.
	INTACT,     ## Normal loot, costs search time.
	BURIED,     ## Normal loot, the entrance must be dug out first.
	OCCUPIED,   ## Lots of loot, the region's threat waits inside.
}

## The three kinds of road between region nodes.
enum RoadKind {
	MAIN,       ## Магістраль: longest and safest. Never closed by the seed.
	DETOUR,     ## Обʼїзд: long, passes the loot-rich slots.
	SHORTCUT,   ## Навпростець: short, runs through the hazard.
}

## Distance band of a loot marker from where the crawler parks.
enum LootZone {
	NEAR,       ## In the crawler's light, up to ~30 m.
	EDGE,       ## Edge of visibility, ~30-100 m, shrinks in storms.
	INSIDE,     ## Inside buildings, out of the crawler's light.
}
