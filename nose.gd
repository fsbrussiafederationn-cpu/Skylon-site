extends Node3D
## Видимый нижний край корпуса в широкоугольной камере.
var yellow:=Node3D.new()
var black:=Node3D.new()
var fairing:=preload("res://pod.gd").new()

func _ready():
 add_child(black)
 add_child(yellow)
 add_child(fairing)
 # Камера видит только переднюю часть декоративного корпуса.
 fairing.position.z=.09
 for part in [black,yellow]:
  var kv:bool=part==yellow
  if kv:
   _tube(part,Vector3(-.081,.026,.008),Vector3(.081,.026,.008),.007,Color("d9c139"))
  for side in [-1,1]:
   var start:=Vector3(.018*side,.036,-.018)
   var end:=Vector3(-.014*side,.035,-.083)
   var a:=Vector3(.18*side,.098,-.042)
   var b:=Vector3(.055*side,.113,-.11)
   if kv:
    start=Vector3(-.043,.017,-.114)
    end=Vector3(.32,.021,-.078)
    a=Vector3(.073,.035,-.37+.024*side)
    b=Vector3(.318,.035,-.46-.016*side)
   var p:=start
   for j in range(1,17):
    var q:=start.bezier_interpolate(a,b,end,j/16.)
    _tube(part,p,q,.0026 if kv else .00115,Color("874c2f") if kv else Color("332e2b"))
    p=q
 # Merge segments into one draw call for each drone.
 for part in [black,yellow]:
  var batch:=SurfaceTool.new()
  batch.begin(Mesh.PRIMITIVE_TRIANGLES)
  for piece:MeshInstance3D in part.get_children():
   var arrays:=piece.mesh.surface_get_arrays(0)
   var idx:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
   batch.set_color(piece.material_override.albedo_color)
   for i in idx:
    batch.set_normal(piece.basis*arrays[Mesh.ARRAY_NORMAL][i])
    batch.add_vertex(piece.transform*arrays[Mesh.ARRAY_VERTEX][i])
   piece.queue_free()
  var body:=MeshInstance3D.new()
  var paint:=StandardMaterial3D.new()
  paint.vertex_color_use_as_albedo=true
  paint.vertex_color_is_srgb=true
  paint.roughness=.7
  body.material_override=paint
  body.mesh=batch.commit()
  body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  part.add_child(body)

func _tube(parent:Node3D,a:Vector3,b:Vector3,r:float,c:Color):
 var m:=CylinderMesh.new()
 m.top_radius=r
 m.bottom_radius=r
 m.height=(b-a).length()
 m.radial_segments=6 if r<.01 else 18
 m.rings=0
 var piece:=MeshInstance3D.new()
 piece.mesh=m
 var tint:=StandardMaterial3D.new()
 tint.albedo_color=c
 piece.material_override=tint
 piece.transform=Transform3D(Basis(Quaternion(Vector3.UP,(b-a).normalized())),(a+b)*.5)
 parent.add_child(piece)

func update_view(cam:Camera3D,kvn:bool,variant:int=0):
 fairing.paint(variant)
 black.visible=not kvn
 yellow.visible=kvn
 var height:=tan(deg_to_rad(cam.fov*.5))/get_viewport().get_visible_rect().size.aspect()
 # Привязка кончика к нижней части кадра при изменениях угла обзора.
 rotation.x=atan(height)*1.13
 scale=Vector3.ONE*minf(height*(.61 if kvn else .69),.93)
 var reach:float=[.2345,.1955,.2695][variant]*scale.x
 var depth:=.255+reach*cos(rotation.x)
 var line:=.775 if kvn else .425
 position=Vector3(0,-depth*height*line-reach*sin(rotation.x),-.255)
