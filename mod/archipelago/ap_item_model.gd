extends Node3D
## The "Archipelago item" you reel in from a treasure ring that hasn't been checked yet.
## In the mod folder, it uses (first one found):
##   ap_item.glb - a 3D model, any size (it's scaled to fit)
##   ap_item.png - a picture, shown facing the camera (e.g. the Archipelago logo)
## otherwise a simple placeholder built out of basic shapes.

const CUSTOM_MODEL := "ap_item.glb"
const CUSTOM_PICTURE := "ap_item.png"
const TARGET_SIZE := 0.45  # meters across, about the size of a trinket
const SPIN_SPEED := 1.5

static var _custom_scene: Node3D = null
static var _custom_picture: Texture2D = null
static var _custom_checked := false


func _ready() -> void:
	name = "APItemModel"
	var custom := _load_custom()
	if custom:
		add_child(custom)
		_fit(custom)
	elif _custom_picture:
		_build_picture()
	else:
		_build_placeholder()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		rotate_y(delta * SPIN_SPEED)


## Loads ap_item.glb from the same folder as this script, once per game.
func _load_custom() -> Node3D:
	if not _custom_checked:
		_custom_checked = true
		var folder: String = (get_script() as Script).resource_path.get_base_dir()
		var path := folder.path_join(CUSTOM_MODEL)
		var pic_path := folder.path_join(CUSTOM_PICTURE)
		if not FileAccess.file_exists(path) and FileAccess.file_exists(pic_path):
			var img := Image.load_from_file(pic_path)
			if img:
				_custom_picture = ImageTexture.create_from_image(img)
				print("[Archipelago] using custom item picture ", pic_path)
		if FileAccess.file_exists(path):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(path, state) == OK:
				_custom_scene = doc.generate_scene(state) as Node3D
				print("[Archipelago] using custom item model ", path)
			else:
				push_warning("[Archipelago] could not load " + path)
	if _custom_scene:
		return _custom_scene.duplicate() as Node3D
	return null


## Scale and center a loaded model so it fits in TARGET_SIZE.
func _fit(model: Node3D) -> void:
	var box := _aabb(model, Transform3D.IDENTITY)
	var longest: float = max(box.size.x, max(box.size.y, box.size.z))
	if longest <= 0.0:
		return
	var s := TARGET_SIZE / longest
	model.scale = Vector3.ONE * s
	model.position = -box.get_center() * s


func _aabb(node: Node, xf: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var here := xf
	if node is Node3D:
		here = xf * (node as Node3D).transform
	if node is VisualInstance3D:
		var box: AABB = here * (node as VisualInstance3D).get_aabb()
		result = box
		first = false
	for c in node.get_children():
		var child_box := _aabb(c, here)
		if child_box.size != Vector3.ZERO:
			result = child_box if first else result.merge(child_box)
			first = false
	return result


## A picture that always faces the camera, with a soft glow behind it.
func _build_picture() -> void:
	var sprite := Sprite3D.new()
	sprite.texture = _custom_picture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	var longest: int = max(_custom_picture.get_width(), _custom_picture.get_height())
	sprite.pixel_size = TARGET_SIZE / max(longest, 1)
	add_child(sprite)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.95, 0.85)
	light.light_energy = 0.6
	light.omni_range = 1.0
	add_child(light)


## Placeholder: a glowing orb inside a tilted ring, with small colored orbs around it.
func _build_placeholder() -> void:
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.11
	sphere.height = 0.22
	core.mesh = sphere
	core.material_override = _glow(Color(1.0, 0.85, 0.35), 2.0)
	add_child(core)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.19
	ring.mesh = torus
	ring.rotation_degrees = Vector3(70, 0, 15)
	ring.material_override = _glow(Color(0.9, 0.9, 1.0), 0.6)
	add_child(ring)

	var colors := [Color(1.0, 0.3, 0.3), Color(0.3, 0.9, 0.4), Color(0.3, 0.6, 1.0),
		Color(1.0, 0.6, 0.2), Color(0.8, 0.4, 1.0), Color(0.2, 0.9, 0.9)]
	for i in colors.size():
		var dot := MeshInstance3D.new()
		var small := SphereMesh.new()
		small.radius = 0.035
		small.height = 0.07
		dot.mesh = small
		var a := TAU * i / colors.size()
		dot.position = Vector3(cos(a) * 0.2, sin(a * 2.0) * 0.05, sin(a) * 0.2)
		dot.material_override = _glow(colors[i], 1.5)
		add_child(dot)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.9, 0.6)
	light.light_energy = 0.8
	light.omni_range = 1.2
	add_child(light)


func _glow(color: Color, strength: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = strength
	m.roughness = 0.3
	return m
