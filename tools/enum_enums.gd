extends SceneTree
func _init():
	for cls in ["Environment"]:
		for prop in ["ambient_light_source", "background_mode", "tonemap_mode", "glow_blend_mode", "fog_mode"]:
			var d = ClassDB.class_get_property_info(cls, prop) if ClassDB.class_has_method(cls, "class_get_property_info") else {}
			print(cls, ".", prop)
	# enums via Dictionary hints
	var env = ClassDB.instantiate("Environment")
	var hints = ClassDB.class_get_property_usage_flags if false else null
	for prop in ["ambient_light_source", "background_mode", "tonemap_mode"]:
		var info = ClassDB.class_get_property_info("Environment", prop)
		print(prop, " => ", info)
	quit()
