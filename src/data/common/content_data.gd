class_name ContentData
extends Resource
## Base class for every piece of game content stored as .tres.
##
## The id is the stable key: save files and network messages send the id,
## never the resource path, so files can be moved or renamed freely.

## Unique within its content type, snake_case, never changed after release.
@export var id: StringName = &""
## Player-facing name. Ukrainian text or a translation key.
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Free-form tags for filters and generation rules, e.g. &"starter", &"fragile".
@export var tags: Array[StringName] = []

static var _ID_PATTERN: RegEx = RegEx.create_from_string("^[a-z][a-z0-9_]*$")


func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## Returns a list of problems. Empty means the data is usable.
## Subclasses call super() and append their own checks.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id == &"":
		errors.append("id is empty")
	elif not _ID_PATTERN.search(String(id)):
		errors.append("id '%s' must be lowercase snake_case (a-z, 0-9, _)" % id)
	if display_name.is_empty():
		errors.append("display_name is empty")
	return errors
