extends MeshInstance3D
## Лёгкая лента по фактической траектории. Для камеры от первого лица
## рисуем только ближайшую часть следа, а расход ведётся независимо.
var terrain:Node3D
var points := PackedVector3Array()
var ribbon := ImmediateMesh.new()
var paint := StandardMaterial3D.new()

func _ready() -> void:
 mesh = ribbon
 paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 paint.cull_mode = BaseMaterial3D.CULL_DISABLED
 paint.albedo_color = Color("e7f6ce")
 cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func clear() -> void:
 points.clear()
 ribbon.clear_surfaces()

func tick(where: Vector3, eye: Vector3) -> void:
 if points.is_empty() or points[-1].distance_squared_to(where) >= .64:
  points.append(where)
  if points.size() > 150:
   points.remove_at(0)
 ribbon.clear_surfaces()
 if points.size() < 2: return
 ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,paint)
 var prev := where
 for n in range(-1, points.size()):
  var p := where if n==-1 else points[points.size()-n-1]
  var dir := p-prev if n>0 else points[-2]-where
  var sight := p-eye
  var width := clampf(.0015*sight.length(),.0012,.022)
  var offset := dir.cross(sight).normalized()*width
  p.y = maxf((terrain.ground_y(p) if terrain else 0.)+.012,p.y-clampf((n+1)*.08,0.,2.))
  ribbon.surface_add_vertex(p-offset)
  ribbon.surface_add_vertex(p+offset)
  prev=p
 ribbon.surface_end()
