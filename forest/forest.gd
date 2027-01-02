@tool
extends Node3D
## Shared conifer crowns, grouped by spatial sectors. No per-tree processing.
var region:int=-1
var outposts:=false
const EXTRA=preload("res://maps/registry.gd").EXTRA
const GROVE = preload("res://forest/grove.res")
const DETAIL_DISTANCE := 720.0
const MID_DISTANCE := 1640.0
const CULL_DISTANCE := 8300.0
var _tiles: Array[MultiMeshInstance3D] = []
var _shapes: Array[ArrayMesh] = []
var _last := Vector3.INF
var wood

func _ready() -> void:
	if not _tiles.is_empty(): return
	var needles := StandardMaterial3D.new()
	needles.vertex_color_use_as_albedo = true
	needles.cull_mode = BaseMaterial3D.CULL_DISABLED
	needles.roughness = 1.0
	needles.metallic_specular = 0.0
	_shapes = [_spruce(needles, 6, 12), _spruce(needles, 2, 7), _spruce(needles, 1, 4)]
	if region>=0 and not Engine.is_editor_hint() and has_node("../Terrain"):
		wood=preload("res://forest/woodland.gd").new()
		wood.setup(self,get_node("../Terrain"),region,_shapes,needles)
	if region>0:return
	for i in GROVE.centers.size():
		var data: PackedFloat32Array = GROVE.transforms[i]
		if region==0:
			var center:Vector3=GROVE.centers[i]
			var filtered:=false
			var affected:=absf(center.x-680.)<1900 and absf(center.z)<6700
			if absf(center.x-2980.)<1350. and absf(center.z+372.)<1350.:affected=true
			if absf(center.x+3600.)<3040. and absf(center.z+3350.)<1200.:affected=true
			for dest:Vector2 in EXTRA:
				if absf(center.x-dest.x)<1900 and absf(center.z-dest.y)<5150:affected=true
			var sites:=[]
			if outposts:
				for place:Vector3 in preload("res://systems/plateaus.gd").LOTS[region]:
					if absf(center.x-place.x)<1900 and absf(center.z-place.z)<1900:
						sites.append(place)
						affected=true
			if affected:
				var out:=PackedFloat32Array()
				for n in range(0,data.size(),12):
					var px:=center.x+data[n+3]
					var pz:=center.z+data[n+11]
					if px> -477. and px<605. and absf(pz)<1480.:continue
					if absf(px-680.)<91. and absf(pz)<5760.:continue
					if absf(px-2980.)<240. and absf(pz+372.)<255.:continue
					if px>-5550. and px< -1800. and absf(pz+3350.-51.*sin(px*.0062)-16.*sin(px*.019))<24.:continue
					filtered=false
					for place:Vector3 in sites:
						if absf(px-place.x)<705. and absf(pz-place.z)<705.:filtered=true
					for dest:Vector2 in EXTRA:
						if absf(dest.x-px)<900. and absf(dest.y-pz)<4000.:filtered=true
					if not filtered:out.append_array(data.slice(n,n+12))
				data=out
				if data.is_empty():continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _shapes[2]
		batch.instance_count = data.size() / 12
		batch.buffer = data
		var tile := MultiMeshInstance3D.new()
		tile.multimesh = batch
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.position = GROVE.centers[i]
		tile.visibility_range_end = CULL_DISTANCE
		tile.visibility_range_end_margin = 200
		add_child(tile, false, Node.INTERNAL_MODE_BACK)
		_tiles.append(tile)
	_process(0.0)

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye := to_local(camera.global_position)
	if wood!=null:wood.advance(eye)
	if eye.distance_squared_to(_last) < 70.0 * 70.0: return
	_last = eye
	for tile in _tiles:
		var distance := tile.position.distance_to(eye)
		var level := 0 if distance < DETAIL_DISTANCE else (1 if distance < MID_DISTANCE else 2)
		if tile.multimesh.mesh == _shapes[level]: continue
		tile.multimesh.mesh = _shapes[level]
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _spruce(material: Material, tiers: int, spokes: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 863
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(material)
	# Overlapping boughs and a trunk near the camera, down to four triangles afar.
	for level in range(-1 if tiers > 1 else 0, tiers):
		var trunk := level == -1
		var count := 4 if trunk else spokes
		var low := float(level) / tiers
		var rim := PackedVector3Array()
		for j in count:
			var a := TAU * j / count + level * 1.75
			var radius := 5.0 * (1.0 - low * .9)
			var y := 1.25 + 15.9 * low
			if trunk:
				radius = .42
				y = -3.2
			elif tiers == 1:
				radius = 6.35
				y = -1.5
			else:
				if j % 2 == 1: radius *= .58
				radius *= rng.randf_range(.8, 1.21)
				y += rng.randf_range(-.65,.85)
			rim.append(Vector3(cos(a)*radius, y, sin(a)*radius))
		var apex := Vector3(0, 9.0 if trunk else minf(20.0, 1.3 + (low + 1.0 / tiers) * 18.7 + 4.0), 0)
		for j in count:
			var p := rim[j]
			var q := rim[(j+1)%count]
			var normal := (apex-p).cross(q-p).normalized()
			var color := Color("473828") if trunk else Color("27351d").lerp(Color("162b20"),rng.randf())
			mesh.set_normal(normal)
			mesh.set_color(color.darkened(.25 if tiers > 1 else .13))
			mesh.add_vertex(p)
			mesh.set_color(color.darkened(.13))
			mesh.add_vertex(q)
			if region==1 and not trunk:color=Color("bdc9ce")
			mesh.set_color(color.lightened(.068 if tiers > 1 else .018))
			mesh.add_vertex(apex)
	return mesh.commit()
