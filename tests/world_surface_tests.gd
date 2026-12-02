extends RefCounted
## Checks for the built world surfaces (`Look.SURFACES`, drawn by
## `surface.gdshader`): every kind names a texture set that is there, and the
## sets made for the project in Material Maker (`tools/materials/`) carry a
## roughness map as well as colour and relief.

const MADE := ["ConcreteCast", "SteelWorn"]


static func run(t: Node) -> void:
	for kind: String in Look.SURFACES:
		var dir: String = Look.TEXTURES + str(Look.SURFACES[kind]["tex"]) + "/"
		t.check(ResourceLoader.exists(dir + "Color.jpg") and ResourceLoader.exists(dir + "NormalGL.jpg"),
				"the %s surface has its colour and relief maps" % kind)
	for set_name: String in MADE:
		t.check(ResourceLoader.exists(Look.TEXTURES + set_name + "/Roughness.jpg"),
				"the %s set has its roughness map" % set_name)
	t.check(Look.SURFACES["concrete"]["tex"] == "ConcreteCast", "concrete is cast concrete with formwork joints")
	t.check(Look.SURFACES["metal"]["tex"] == "SteelWorn", "metal is worn painted steel")
