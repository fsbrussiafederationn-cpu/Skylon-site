extends Node3D
## Общая геометрия лесных локаций. Один непрозрачный меш на группу,
## отдельный слой мягких теней. Хеш препятствий лежит в локальных координатах.
const R:=Vector3.RIGHT
const U:=Vector3.UP
const Z:=Vector3.BACK
const MOSS:=Color("51583c")
const LIGHT:=Color("f6f1db")
const CANVAS:=Color("b19c71")
const WOOD:=Color("896446")
const POLE:=Color("473e32")
const TEAL:=Color("007352")
const MINT:=Color("3fa37e")
const STEEL:=Color("697877")
const DARK:=Color("242e2b")
const LAMP:=Color("fff1b7")
const Figure=preload("res://scout_model.gd")
var _rng:=RandomNumberGenerator.new()
var _solids:Dictionary={}
var _points:=PackedVector3Array()
var _color:=PackedColorArray()
var _uv:=PackedVector2Array()
var _index:=PackedInt32Array()
var _shadows:=PackedVector3Array()
var _opacity:=PackedColorArray()

func _cell(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x*.5),floori(p.z*.5))

func _solid(p:Vector3,size:Vector3):
 var bounds:=AABB(p-size*.5,size).grow(.06)
 var a:=_cell(bounds.position)
 var b:=_cell(bounds.end)
 for i in range(a.x,b.x+1):
  for j in range(a.y,b.y+1):
   var key:=Vector2i(i,j)
   if not _solids.has(key):_solids[key]=[]
   _solids[key].append(bounds)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color):
 var i:=_points.size()
 _points.append_array([a,b,c,d])
 _color.append_array([color,color,color,color])
 var u:=(b-a).normalized()
 var v:=(d-a).normalized()
 for x in [a,b,c,d]:_uv.append(Vector2(u.dot(x),v.dot(x)))
 _index.append_array([i,i+1,i+2,i,i+2,i+3])

func _panel(p:Vector3,r:Vector3,u:Vector3,t:Color):
 _quad(p-r-u,p+r-u,p+r+u,p-r+u,t)

func _box(p:Vector3,size:Vector3,t:Color,solid:=false):
 var x:=size.x*.5*R
 var y:=size.y*.5*U
 var z:=size.z*.5*Z
 _panel(p+z,x,y,t)
 _panel(p-z,x,y,t.darkened(.31))
 _panel(p+x,z,y,t.darkened(.21))
 _panel(p-x,z,y,t.darkened(.08))
 _panel(p+y,x,z,t.lightened(.11))
 _panel(p-y,x,z,t.darkened(.48))
 if solid:_solid(p,size)

func _line(a:Vector3,b:Vector3,r:float,t:Color,sides:=5):
 var aim:=(b-a).normalized()
 var normal:=aim.cross(R if absf(aim.x)<.8 else Z).normalized()*r
 for i in sides:
  var n:=normal.rotated(aim,TAU*i/sides)
  var m:=normal.rotated(aim,TAU*(i+1)/sides)
  _quad(a+n,b+n,b+m,a+m,t.darkened(.16+.16*(n.x-n.y*.7-n.z*.4)/r))
  _quad(a,a+n,a+m,a,t.darkened(.2))
  _quad(b,b+n,b+m,b,t.lightened(.05))

func _shade(p:Vector3,w:float,d:float,a:=.68):
 var base:=p+U*.033
 var ink:=Color(.033,.039,.037,a)
 var fade:=Color(.033,.039,.037,0.)
 for i in 12:
  var lo:=TAU*i/12.
  var hi:=TAU*(i+1)/12.
  _shadows.append_array([base,base+Vector3(w*sin(lo),0,d*cos(lo)),base+Vector3(w*sin(hi),0,d*cos(hi))])
  _opacity.append_array([ink,fade,fade])


func _blocked(p:Vector3)->bool:
 for box:AABB in _solids.get(_cell(p),[]):
  if box.has_point(p):return true
 return false

func _flush(mat:Material,distance_m:float,title:String):
 var mesh:=ArrayMesh.new()
 var arr:=[]
 arr.resize(Mesh.ARRAY_MAX)
 arr[Mesh.ARRAY_VERTEX]=_points
 arr[Mesh.ARRAY_COLOR]=_color
 arr[Mesh.ARRAY_TEX_UV]=_uv
 arr[Mesh.ARRAY_INDEX]=_index
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 mesh.surface_set_material(0,mat)
 if not _shadows.is_empty():
  var shadows:=[]
  shadows.resize(Mesh.ARRAY_MAX)
  shadows[Mesh.ARRAY_VERTEX]=_shadows
  shadows[Mesh.ARRAY_COLOR]=_opacity
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shadows)
  mesh.surface_set_material(1,Figure._mat(true))
 var node:=MeshInstance3D.new()
 node.mesh=mesh
 node.visibility_range_end=distance_m
 node.name=title
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(node)
 _points.clear()
 _color.clear()
 _uv.clear()
 _index.clear()
 _shadows.clear()
 _opacity.clear()

# Сканированные меши из Poly Haven. В пределах группы одинаковые предметы
# попадают в один вызов рендера, коллизии добавляются в общую сетку.
const CRATE:="old_military_crate"
const CAN:="metal_jerrycan"
const BLOCK:="concrete_road_barrier"
var _instances:Dictionary={}

func _prop(id:String,p:Vector3,angle:=0.,scale3:=Vector3.ONE,collision:=true,tilt:=0.):
 var trans:=Transform3D((Basis(U,angle)*Basis(Z,tilt)).scaled_local(scale3),p)
 if not _instances.has(id):_instances[id]=[]
 _instances[id].append(trans)
 if collision:
  var mesh:Mesh=load("res://assets/front/"+id+".res")
  var bounds:=trans*mesh.get_aabb()
  _solid(bounds.get_center(),bounds.size)
  if p.y<.14:_shade(p,bounds.size.x*.94,bounds.size.z*.98,.62)

func _place_props(title:String,distance_m:=105.):
 for id:String in _instances:
  var mesh:Mesh=load("res://assets/front/"+id+".res")
  var mm:=MultiMesh.new()
  mm.mesh=mesh
  mm.transform_format=MultiMesh.TRANSFORM_3D
  mm.instance_count=_instances[id].size()
  for i in mm.instance_count:mm.set_instance_transform(i,_instances[id][i])
  var material:=ShaderMaterial.new()
  material.shader=preload("res://assets/front/props.gdshader")
  material.set_shader_parameter("tint",load("res://assets/front/"+id+".jpg"))
  var node:=MultiMeshInstance3D.new()
  node.multimesh=mm
  node.material_override=material
  node.name=title+"_"+id
  node.visibility_range_end=distance_m
  node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  add_child(node)
 _instances.clear()
