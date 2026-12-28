extends RefCounted
## Меняем материалы видимых поверхностей. Обычный тест глубины оставляет
## скрытые стенами и деревьями объекты за этими преградами.
var originals:={}
var heat:=StandardMaterial3D.new()
func _init():
 heat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 heat.albedo_color=Color("ff00f6")
 heat.disable_fog=true
 heat.cull_mode=BaseMaterial3D.CULL_DISABLED
func mark(mesh:MeshInstance3D):
 if originals.has(mesh):return
 originals[mesh]=mesh.material_override
 mesh.material_override=heat
func update(g):
 for car in g.convoy.cars:mark(car._body)
 if g.mission==g.SEARCH:
  for a in g.scouts.actors:
   for part in a.pivot.find_children("*","MeshInstance3D",true,false):mark(part)
func clear():
 for node in originals:
  if is_instance_valid(node):node.material_override=originals[node]
 originals.clear()
