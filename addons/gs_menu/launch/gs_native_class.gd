extends RefCounted
## A script by its `class_name`, or null: the launcher parses and runs in a project without that addon.


static func find(class_id: String) -> GDScript:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if str(c.get("class", "")) == class_id:
			return load(str(c["path"])) as GDScript
	return null
