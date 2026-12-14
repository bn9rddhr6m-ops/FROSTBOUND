class_name CargoData
extends ContentData
## A type of physical cargo: fuel cans, scrap crates, supplies, contract crates.
## Every instance in the world is a RigidBody3D built from `scene`.

@export_group("Physical")
@export var category: DataTypes.CargoCategory = DataTypes.CargoCategory.SUPPLIES
## RigidBody3D scene for the item. Mass and size below override the scene.
@export var scene: PackedScene
@export_range(0.1, 2000.0, 0.1, "suffix:kg") var mass_kg: float = 10.0
## Bounding box, used for slot fitting and placeholder collision, metres.
@export var size: Vector3 = Vector3(0.5, 0.5, 0.5)
## Tie-down slots it takes when secured. GUESS: 1 slot ~ one standard crate.
@export_range(1, 8) var slots: int = 1
## Players needed to carry it. 2 = must be carried together.
@export_range(1, 4) var carriers: int = 1
@export_range(1.0, 1000.0) var max_integrity: float = 100.0

@export_group("Contents")
## What the item turns into when used or sold. Zero = nothing.
## For FUEL cargo: litres of diesel.
@export_range(0.0, 1000.0, 0.5, "suffix:L") var fuel_litres: float = 0.0
## Value when broken down or sold. Damaged cargo pays in proportion to integrity.
@export var value: Cost

@export_group("Handling")
## Special rules. Empty for ordinary cargo.
@export var handling: CargoHandling


func is_special() -> bool:
	return handling != null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = super()
	if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
		errors.append("size must be positive on every axis")
	if category == DataTypes.CargoCategory.FUEL and is_zero_approx(fuel_litres):
		errors.append("FUEL cargo with 0 fuel_litres")
	if handling != null:
		errors.append_array(handling.validate())
	return errors
