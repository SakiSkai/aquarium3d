extends SceneTree
func _init():
	var env = ClassDB.instantiate("Environment")
	print("background prop exists: ", env.get("background") != null or "background" in env)
	var d = ClassDB.class_get_property_list("Environment")
	for p in d:
		if p["name"] == "background": print("FOUND background type=", p["type"])
	var sm = ClassDB.instantiate("StandardMaterial3D")
	for p in ClassDB.class_get_property_list("StandardMaterial3D"):
		var n: String = p["name"]
		if n.containsn("transp") or n.containsn("refract") or n.containsn("depth") or n.containsn("cull") or n.containsn("shading") or n.containsn("emission") or n.containsn("alpha") or n.containsn("ao") or n.containsn("texture") or n.containsn("normal") or n.containsn("metallic") or n.containsn("roughness") or n.containsn("vertex_color") or n.containsn("point_size") or n.containsn("disabled") or n.containsn("distance_fade") or n.containsn("projection"):
			print(n, " : ", p["type"])
	quit()
