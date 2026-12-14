class_name StatModifier
extends Resource
## One change to one stat. Shared by modules, weather and anything else that
## tweaks numbers. Apply all ADD modifiers first, then all MULTIPLY.

enum Op {
	ADD,       ## value is added to the base.
	MULTIPLY,  ## base is multiplied by value (1.2 = +20%).
}

@export var stat: DataTypes.Stat = DataTypes.Stat.MAX_SPEED
@export var op: Op = Op.ADD
@export var value: float = 0.0


## Applies a list of modifiers to a base value for one stat.
static func apply_all(base: float, stat_id: DataTypes.Stat, modifiers: Array[StatModifier]) -> float:
	var added: float = 0.0
	var factor: float = 1.0
	for modifier: StatModifier in modifiers:
		if modifier == null or modifier.stat != stat_id:
			continue
		if modifier.op == Op.ADD:
			added += modifier.value
		else:
			factor *= modifier.value
	return (base + added) * factor
