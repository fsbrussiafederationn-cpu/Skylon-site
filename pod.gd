extends Node3D
## Вымышленные обвесы для выбора в ангаре. Один и тот же рисунок и силуэт
## используются в ангаре, в нижней части FPV-кадра и на модели в повторе.
const STEEL:=Color("616976")
const RUBBER:=Color("1b2029")
const MILK:=Color("eae4cf")
const TEAL:=Color("1f8999")
const AMBER:=Color("ffc044")
const FLARE:=Color("d83a20")
var _mesh:MeshInstance3D
var _tool:SurfaceTool
var _kind:=-1
var _cleaned:=false

func fit(kvn:bool,variant:int):
 if kvn and not _cleaned and get_parent()!=null:
  var hull=get_parent().find_child("Hull",true,false) as MeshInstance3D
  if hull:
   _strip_old_shell(hull)
   _cleaned=true
 position=Vector3(0,-.057,0) if kvn else Vector3(0,-.043,0)
 scale=Vector3.ONE*(1. if kvn else .53)
 paint(variant)

func _strip_old_shell(hull:MeshInstance3D):
 # В исходной авторской модели КВН синий обтекатель запечён в Hull.
 # Убираем его треугольники только на локальной копии, без правки glb.
 var old:=hull.mesh
 if not old or old.get_surface_count()!=1:return
 var arr:=old.surface_get_arrays(0)
 var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
 var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
 var keep:=PackedInt32Array()
 for i in range(0,idx.size(),3):
  for j in 3:
   var p:=hull.transform*verts[idx[i+j]]
   if p.y>-.01055 or p.z>.189 or absf(p.x)>.047:
    keep.append(idx[i])
    keep.append(idx[i+1])
    keep.append(idx[i+2])
    break
 arr[Mesh.ARRAY_INDEX]=keep
 var local:=ArrayMesh.new()
 local.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 local.surface_set_material(0,old.surface_get_material(0))
 hull.mesh=local

func paint(variant:int):
 if _kind==variant:return
 _kind=variant
 if not _mesh:
  _mesh=MeshInstance3D.new()
  _mesh.name="Fairing"
  _mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  add_child(_mesh)
 _tool=SurfaceTool.new()
 _tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 var c:Color=[TEAL,AMBER,FLARE][variant]
 _profile([[-.185,.016],[-.177,.036],[-.154,.043],[-.14,.043]], [STEEL,RUBBER,STEEL])
 _profile([[-.14,.043],[.121,.043]], [Color("31555f") if variant==0 else RUBBER])
 for z in [-.102,.064]:
  _stripe(z,.012,.046,RUBBER)
  _stripe(z,.002,.0468,STEEL)
  _panel(.0,.043,z,Vector3(.048,.011,.021),RUBBER)
 _stripe(-.13,.01,.044,c)
 _stripe(-.115,.003,.044,MILK)
 match variant:
  0:
   _profile([[.119,.043],[.129,.048],[.222,.048],[.24,.043],[.268,.038],[.297,.03],[.32,.014],[.323,.010]], [STEEL,TEAL,MILK,Color("263942"),Color("29323b"),STEEL,RUBBER])
   _stripe(.166,.013,.049,MILK)
   _stripe(.18,.005,.049,MILK)
   _stripe(.25,.004,.043,TEAL)
   _panel(0,.01,.322,Vector3(.011,.005,.005),MILK)
   for i in 8:_panel(i*TAU/8.,.041,.014,Vector3(.005,.006,.056),TEAL)
  1:
   _profile([[.115,.043],[.135,.059],[.205,.059],[.21,.053],[.229,.053],[.234,.059],[.257,.059],[.276,.039],[.277,.026]], [STEEL,Color("70512a"),STEEL,RUBBER,STEEL,AMBER,Color("29303c"),STEEL],10)
   for i in 10:
    var angle:float=i*TAU/10.+PI/10.
    _panel(angle,.057,.168,Vector3(.025,.008,.063),AMBER)
    _panel(angle,.061,.17,Vector3(.012,.002,.028),Color("967131"))
   for z in [-.05,-.027,-.004,.019]:_stripe(z,.01,.046,Color("42474c"),10)
   _stripe(.218,.006,.054,MILK,10)
   _stripe(.279,.008,.025,AMBER,10)
   _stripe(.284,.003,.018,RUBBER,10)
  2:
   _profile([[.112,.043],[.129,.051],[.212,.051],[.232,.057],[.266,.057],[.286,.051],[.33,.038],[.354,.027],[.357,.018]], [STEEL,FLARE,RUBBER,FLARE,Color("37363d"),Color("7e2818"),FLARE,AMBER],12)
   for i in 6:
    var angle:float=i*TAU/6.
    _panel(angle,.05,.192,Vector3(.021,.012,.109),RUBBER)
    _panel(angle,.056,.186,Vector3(.011,.003,.075),Color("ff832b"))
    _panel(angle,.043,.005,Vector3(.017,.005,.108),FLARE)
   _stripe(.26,.006,.058,AMBER,12)
   for z in [.298,.307,.316]:_stripe(z,.004,.05-(z-.292)*.35,FLARE,12)
   _stripe(.356,.007,.017,RUBBER,12)
 var mat:=StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo=true
 mat.vertex_color_is_srgb=true
 mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 mat.metallic=.23
 mat.roughness=.52
 _tool.index()
 _mesh.mesh=_tool.commit()
 _mesh.material_override=mat
 _tool=null

func _stripe(z:float,width:float,r:float,c:Color,sides:=18):
 _profile([[z-width*.5,r],[z+width*.5,r]],[c],sides)

func _profile(rows:Array,colors:Array,sides:=18):
 for i in rows.size()-1:
  var z:float=rows[i][0]
  var r:float=rows[i][1]
  var end:float=rows[i+1][0]
  var radius:float=rows[i+1][1]
  var mesh:=CylinderMesh.new()
  mesh.bottom_radius=r
  mesh.top_radius=radius
  mesh.radial_segments=sides
  mesh.rings=0
  mesh.height=end-z
  mesh.cap_bottom=i==0
  mesh.cap_top=i==rows.size()-2
  _bake(mesh,Basis(Vector3.RIGHT,-PI*.5),Vector3.FORWARD*(z+end)*.5,colors[i])

func _panel(angle:float,offset:float,z:float,size:Vector3,c:Color):
 var block:=BoxMesh.new()
 block.size=size
 var b:=Basis(Vector3.BACK,angle)
 _bake(block,b,b*Vector3(0,offset,-z),c)

func _bake(m:Mesh,b:Basis,p:Vector3,c:Color):
 var arrays:=m.surface_get_arrays(0)
 _tool.set_color(c)
 for i in arrays[Mesh.ARRAY_INDEX]:
  _tool.set_normal(b*arrays[Mesh.ARRAY_NORMAL][i])
  _tool.add_vertex(p+b*arrays[Mesh.ARRAY_VERTEX][i])
