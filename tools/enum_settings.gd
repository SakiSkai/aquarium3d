extends SceneTree
func _init():
	var want := ["msaa", "ssil", "ssao", "sdfgi", "volumetric", "glow", "tonemap", "reflect", "ssr", "fog", "glance", "anti_aliasing", "dof", "dot_product", "transp", "refraction", "camera_feed", "physics/common", "physics/interpolation", "rendering/2d", "gui/theme"]
	for p in ProjectSettings.get_property_list():
		var n: String = p["name"]
		for w in want:
			if n.containsn(w):
				print(n)
				break
	quit()
