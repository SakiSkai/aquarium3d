extends SceneTree
func _init():
	var env := Environment.new()
	for p in ClassDB.class_get_property_list("Environment"):
		var n: String = p["name"]
		if n.containsn("background") or n.containsn("tonemap") or n.containsn("glow") or n.containsn("ssil") or n.containsn("sdfgi") or n.containsn("volumetric") or n.containsn("ambient") or n.containsn("fog") or n.containsn("ssao") or n.containsn("sky") or n.containsn("反光") or n.containsn("reflect"):
			print(n, " : ", p["type"])
	quit()
