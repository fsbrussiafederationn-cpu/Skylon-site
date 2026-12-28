extends Node3D
## Лесная карта. При пересечении границы участка обновляем пулы видимых
## объектов и таблицу столкновений. Содержимое участка зависит от координат.
const TILE := 72
const SEARCH_START := Vector3(67.,3.6,650.)
const GROVE := Rect2(SEARCH_START.x-23.,SEARCH_START.z-118.,46.,134.)
const BUNKER := Vector3(18.,0.,-120.)
const SHADOW := Color(.045,.054,.041,.72)
var _rng:=RandomNumberGenerator.new()
var _quality:=2
var _center:=Vector2i(-200,-200)
var _pool: Array[MultiMesh] = []
var _tiles: Dictionary = {}
var _close: Dictionary = {}
const Terrain=preload("res://relief.gd")
var terrain:Terrain
var _soft_mat:=ShaderMaterial.new()
var surface:=ShaderMaterial.new()
var _grass:MultiMeshInstance3D
var _grass_mat:=ShaderMaterial.new()

var camp_active:=false:
 set(value):
  if camp_active==value:return
  camp_active=value
  if surface.shader:surface.set_shader_parameter("camp",value)
  if _grass_mat.shader:_grass_mat.set_shader_parameter("camp",value)
  # Деревья не меняются при смене режима, только фильтр видимых экземпляров.
  _center=Vector2i(-200,-200)

# В режиме деревни вместо случайных деревьев в этом прямоугольнике
# используются садовые деревья на определённых местах.
var village_active:=false:
 set(value):
  if village_active==value:return
  village_active=value
  if surface.shader:surface.set_shader_parameter("village",value)
  if _grass_mat.shader:_grass_mat.set_shader_parameter("village",value)
  # Только у стартовой просеки содержимое участка зависит от режима.
  for tile:Vector2i in _tiles.keys():
   if GROVE.intersects(Rect2(Vector2(tile)*TILE,Vector2.ONE*TILE)):_tiles.erase(tile)
  _center=Vector2i(-200,-200)

func orchard_mesh(kind:int)->Mesh:
 return _pool[kind].mesh

func _run(z:float)->float:
 return maxf(0.,absf(z+30.)-130.)

func road_x(z:float)->float:
 var t:=_run(z)
 return signf(z+30.)*(25.*(1.-cos(t*.008))+6.*(cos(t*.02)-1.))

func dirt_x(z:float)->float:
 return road_x(z)+65.+9.*(1.-cos(_run(z)*.019))

func bunker_position()->Vector3:
 return BUNKER

func _cell(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x/8.),floori(p.z/8.))

func ground_y(p:Vector3)->float:
 return terrain.height(p)

var scenery
func blocked(p:Vector3)->bool:
 if p.y>101.:return false
 var clearance:=p.y-ground_y(p)
 if clearance<0.:return true
 if clearance>23.:return false
 if scenery!=null and scenery.blocked(p):return true
 var b:=p-BUNKER
 if absf(b.x)<5.2 and absf(b.z)<4. and b.y<3.1:return true
 if b.x>5. and b.x<21. and absf(absf(b.z-2.5)-1.72)<.95 and b.y<1.5:return true
 for t:Vector4 in _close.get(_cell(p),[]):
  var local_y:=p.y-ground_y(Vector3(t.x,0.,t.y))
  if local_y>t.z:continue
  var dist:=Vector2(p.x-t.x,p.z-t.y).length_squared()
  if dist<.16:return true
  if local_y>t.z*.26:
   var radius:=t.w*clampf((1.-local_y/t.z)*1.75,.12,1.)
   if dist<radius*radius:return true
 return false

class Faces:
 var p:=PackedVector3Array()
 var c:=PackedColorArray()
 func tri(a:Vector3,b:Vector3,d:Vector3,t:Color):
  p.append_array([a,b,d])
  c.append_array([t,t,t])
 func quad(a:Vector3,b:Vector3,d:Vector3,e:Vector3,t:Color):
  tri(a,b,d,t)
  tri(a,d,e,t)
 func apply(mesh:ArrayMesh,shade:bool):
  if p.is_empty():return
  var arr:=[]
  arr.resize(Mesh.ARRAY_MAX)
  arr[Mesh.ARRAY_VERTEX]=p
  arr[Mesh.ARRAY_COLOR]=c
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
  var mat:=StandardMaterial3D.new()
  mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  mat.vertex_color_use_as_albedo=true
  mat.vertex_color_is_srgb=true
  mat.cull_mode=BaseMaterial3D.CULL_DISABLED
  if shade:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  mesh.surface_set_material(mesh.get_surface_count()-1,mat)

var _body:=Faces.new()
var _shade:=Faces.new()

func _bake()->ArrayMesh:
 var mesh:=ArrayMesh.new()
 if not _body.p.is_empty():_body.apply(mesh,false)
 _leaves.apply(mesh,_leaf_mat)
 _cast.apply(mesh,_shadow_mat)
 _leaves=Cards.new()
 _cast=Cards.new()
 if not _shade.p.is_empty():
  _shade.apply(mesh,true)
  mesh.surface_set_material(mesh.get_surface_count()-1,_soft_mat)
 _body=Faces.new()
 _shade=Faces.new()
 return mesh

func _layer(capacity:int,bark:=false):
 var mm:=MultiMesh.new()
 mm.mesh=_bake()
 if bark:mm.mesh.surface_set_material(0,_bark_mat)
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.use_colors=true
 mm.instance_count=capacity
 mm.visible_instance_count=0
 var group:=MultiMeshInstance3D.new()
 group.multimesh=mm
 group.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(group)
 _pool.append(mm)

func _ready():
 surface.shader=preload("res://landscape.gdshader")
 surface.set_shader_parameter("village",village_active)
 surface.set_shader_parameter("camp",camp_active)
 surface.set_shader_parameter("pavement",preload("res://assets/pad/asphalt.jpg"))
 surface.set_shader_parameter("meadow",preload("res://assets/pad/grass.jpg"))
 surface.set_shader_parameter("loam",preload("res://assets/pad/forest_ground_04.jpg"))
 surface.set_shader_parameter("moss",preload("res://assets/pad/rocky_terrain_02.jpg"))
 surface.set_shader_parameter("shale",preload("res://assets/pad/rocky_terrain_03.jpg"))
 surface.set_shader_parameter("hillsky",preload("res://assets/pad/alps.jpg"))
 terrain=Terrain.new()
 add_child(terrain)
 terrain.setup(surface)
 _soft_mat.shader=preload("res://assets/pad/ground_shadow.gdshader")
 _soft_mat.set_shader_parameter("elevation",terrain.texture)
 _bark_mat.shader=preload("res://assets/pad/bark.gdshader")
 _bark_mat.set_shader_parameter("grain",preload("res://assets/pad/bark_brown_02.jpg"))
 _leaf_mat.shader=preload("res://assets/pad/foliage.gdshader")
 _shadow_mat.shader=preload("res://assets/pad/canopy_shadow.gdshader")
 _shadow_mat.set_shader_parameter("elevation",terrain.texture)
 var atlas:=preload("res://assets/pad/foliage.png")
 _leaf_mat.set_shader_parameter("atlas",atlas)
 _shadow_mat.set_shader_parameter("atlas",atlas)
 _rng.seed=76157
 for far in [false,true]:
  _tree(false,far)
  _layer(3500 if far else 1000,not far)
  _tree(true,far)
  _layer(3500 if far else 1000,not far)
 _verge()
 _layer(1000)
 _wheat()
 _layer(3600)
 _woodland_layers()
 _bunker()
 var hut:=MeshInstance3D.new()
 hut.mesh=_bake()
 hut.position=BUNKER
 add_child(hut)
 tick(Vector3.ZERO)

# Один вызов отрисовки только для низкого полёта и пешего режима
# на высокой детализации. Пул не пересобирается при переходе границ.
func _make_grass():
 var rc:=RandomNumberGenerator.new()
 rc.seed=504195
 var blades:=Faces.new()
 for i in 13:
  var dir:=Vector3.RIGHT.rotated(Vector3.UP,2.4*i)
  var root:=dir*rc.randf_range(.01,.195)
  var side:=dir.cross(Vector3.UP)*rc.randf_range(.009,.019)
  var tip:=root+dir*rc.randf_range(.048,.236)+Vector3.UP*rc.randf_range(.155,.355)
  var green:=Color("687a36").lerp(Color("bdc278"),rc.randf())
  blades.tri(root-side,root+side,tip,green)
  blades.c[-2]=green.darkened(.47)
  blades.c[-3]=green.darkened(.59)
 var mesh:=ArrayMesh.new()
 blades.apply(mesh,false)
 _grass_mat.shader=preload("res://assets/pad/undergrowth.gdshader")
 _grass_mat.set_shader_parameter("elevation",terrain.texture)
 _grass_mat.set_shader_parameter("village",village_active)
 _grass_mat.set_shader_parameter("camp",camp_active)
 mesh.surface_set_material(0,_grass_mat)
 var mm:=MultiMesh.new()
 mm.mesh=mesh
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.instance_count=2350
 for i in mm.instance_count:
  var p:=Vector3(rc.randf_range(-14.,14.),0.,rc.randf_range(-14.,14.))
  var xf:=Basis(Vector3.UP,rc.randf_range(0.,TAU)).scaled(Vector3(1.,rc.randf_range(.49,1.36),1.))
  mm.set_instance_transform(i,Transform3D(xf,p))
 _grass=MultiMeshInstance3D.new()
 _grass.multimesh=mm
 _grass.custom_aabb=AABB(Vector3(-4300.,-100.,-4300.),Vector3(8600.,210.,8600.))
 _grass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _grass.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 add_child(_grass)

func set_quality(level:int):
 _quality=clampi(level,0,3)
 surface.set_shader_parameter("enhanced",_quality>=2)
 _center=Vector2i(-200,-200)

# Стволы у просеки идут группами. По краям оставляем низкий подлесок,
# а в центре — свободный пролёт, в том числе у земли.
func _grove(tile:Vector2i,items:Array):
 var bounds:=Rect2(Vector2(tile)*TILE,Vector2.ONE*TILE)
 for side in [-1,1]:
  for row in 4:
   var bush:=row==0
   var z:=bounds.position.y+_rng.randf_range(1.,4.)
   while z<bounds.end.y:
    var gap:=_rng.randf_range(1.3,3.8) if bush else _rng.randf_range(4.3,7.8)
    var offset:=_rng.randf_range(3.2,8.5) if bush else 6.4+(row-1)*5.5+_rng.randf_range(0.,3.8)
    var x:float=SEARCH_START.x+side*offset
    var p:=Vector2(x,z)
    z+=gap
    if not GROVE.has_point(p) or not bounds.has_point(p):continue
    # Не загораживаем поперечную грунтовку и шоссе.
    var dx:=x-road_x(p.y)
    var junction:=absf(fposmod(p.y+102.-.28*dx+172.5,345.)-172.5)
    if dx<8.5 or junction<(3.7 if bush else 6.7):continue
    var kind:=4 if bush else int(_rng.randf()<.38)
    var width:=_rng.randf_range(.86,1.35)
    var h:=width*_rng.randf_range(.84,1.32)
    var basis:=Basis.from_scale(Vector3(width,h,width))
    if bush:basis=basis.rotated(Vector3.UP,p.y*1.8)
    var xf:=Transform3D(basis,Vector3(x,0.,p.y))
    var light:=_rng.randf_range(.78,1.)
    items.append([kind,xf,Color(light*.91,light,light*.93)])

# Строения и поваленные деревья резервируют небольшие участки при старте.
# Фильтр работает по координатам уже сгенерированных деревьев, сохраняя
# прежний порядок генератора для всех остальных мест.
var _reserved:Dictionary={}
func reserve_ground(area:Rect2):
 var a:=Vector2i((area.position/TILE).floor())
 var b:=Vector2i((area.end/TILE).floor())
 for x in range(a.x,b.x+1):
  for z in range(a.y,b.y+1):
   var key:=Vector2i(x,z)
   if not _reserved.has(key):_reserved[key]=[]
   _reserved[key].append(area)
   _tiles.erase(key)
 _center=Vector2i(-200,-200)

func _outside_reserve(entry:Array,areas:Array)->bool:
 var p:Vector3=entry[1].origin
 for area:Rect2 in areas:
  if area.has_point(Vector2(p.x,p.z)):return false
 return true

func _tile(tile:Vector2i)->Array:
 var items:=[]
 _rng.seed=(tile.x*73471)^(234121*tile.y)^1447417
 for i in 84:
  var x:=tile.x*TILE+_rng.randf_range(.01,TILE-.01)
  var z:=tile.y*TILE+_rng.randf_range(.01,TILE-.01)
  var dx:=x-road_x(z)
  var trail:=minf(absf(x-dirt_x(z)),absf(dx)-1.95)
  if dx>0. and dx<133.:
   trail=minf(trail,absf(fposmod(z+102.-.28*dx+172.5,345.)-172.5))
  var river:=absf(dx+67.+18.*sin(.026*z)+6.*sin(.054*z))-11.5-2.*sin(.049*z)
  var p:=Vector3(x,0,z)
  var b:=p-BUNKER
  if b.x> -11. and b.x<24. and b.z> -9. and b.z<24.:continue
  if trail<3.7 or river<1.8:continue
  var biome:=sin(x*.066+sin(z*.075))+sin(z*.048+x*.018)+sin(x*.026-z*.02)
  var kind:=_rng.randi_range(0,1)
  if i>55:
   kind=4
  else:
   if trail<6.65 or river<4.:continue
   if biome< -.50 and _rng.randf()<.90:continue
   if biome>1.3:kind=0
  var scale_h:=_rng.randf_range(.68,1.29)
  var scale_v:=scale_h*_rng.randf_range(.83,1.24)
  var transform3d:=Transform3D(Basis.from_scale(Vector3(scale_h,scale_v,scale_h)),p)
  var light:=_rng.randf_range(.83,1.)
  var tint:=Color(light*_rng.randf_range(.75,1.),light,light*_rng.randf_range(.8,1.08))
  # Просека от места старта к поляне землянки.
  if kind<2 and x>=10. and x<=23. and z>=-99. and z<=-40.:continue
  if village_active and GROVE.has_point(Vector2(x,z)):continue
  items.append([kind,transform3d,tint])
 if tile.x>=-3 and tile.x<=3:
  for i in 72:
   var z:=tile.y*TILE+float(i)+_rng.randf()
   var road:=road_x(z)
   var junction:=absf(fposmod(z+102.-.28*6.+172.5,345.)-172.5)
   for bank in 3:
    var sign_x:=1 if _rng.randf()>.5 else -1
    var x:=road+sign_x*_rng.randf_range(5.83,6.63)
    if bank==1:x=dirt_x(z)+sign_x*_rng.randf_range(3.43,4.)
    if bank==2:x=road-67.-18.*sin(.026*z)-6.*sin(.054*z)+sign_x*(12.67+2.*sin(.049*z)+_rng.randf())
    if x>=tile.x*TILE and x<(tile.x+1)*TILE and (bank==2 or junction>4.5):
     var h:=_rng.randf_range(.37,1.)*(2.5 if bank==2 else 1.)
     var xf:=Transform3D(Basis.from_scale(Vector3(1.,h,1.)),Vector3(x,0,z))
     var light:=_rng.randf_range(.82,1.)
     items.append([5,xf,Color(light*.91,light,light)])
 if village_active and GROVE.intersects(Rect2(Vector2(tile)*TILE,Vector2.ONE*TILE)):
  _grove(tile,items)
 if _reserved.has(tile):items=items.filter(_outside_reserve.bind(_reserved[tile]))
 for entry:Array in items:
  var xf:Transform3D=entry[1]
  xf.origin.y=ground_y(xf.origin)
  entry[1]=xf
 return items

func tick(pos:Vector3):
 terrain.follow(pos)
 var nearby:=_quality>=2 and pos.y-ground_y(pos)<14.
 if nearby and not _grass:_make_grass()
 if _grass and _grass.visible!=nearby:_grass.visible=nearby
 var center:=Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
 if center==_center:return
 _center=center
 var radius:int=[3,4,5,6][_quality]
 var detail:int=[1,1,1,2][_quality]
 var cells:={}
 var written:=PackedInt32Array()
 written.resize(_pool.size())
 _close.clear()
 for ix in range(-radius,radius+1):
  for iz in range(-radius,radius+1):
   if ix*ix+iz*iz>(radius+.45)*(radius+.45):continue
   var key:=center+Vector2i(ix,iz)
   var far:=maxi(absi(ix),absi(iz))>detail
   var batch:Array=_tiles[key] if _tiles.has(key) else _tile(key)
   cells[key]=batch
   for entry:Array in batch:
    var k:int=entry[0]
    if k==5:
     if far or _quality<2:continue
    elif k==4:
     if far or _quality==0:continue
    elif far:k+=2
    var xf:Transform3D=entry[1]
    if camp_active and absf(xf.origin.x-64.)<25.5 and xf.origin.z>608. and xf.origin.z<648.:continue
    if village_active:
     if xf.origin.x>7. and xf.origin.x<312. and xf.origin.z>=-87. and xf.origin.z<21.:continue
     if xf.origin.x>24. and xf.origin.x<40. and xf.origin.z>=21. and xf.origin.z<33.:continue
    var slot:=_species(k,xf.origin.x,xf.origin.z)
    var mm:=_pool[slot]
    var count:int=written[slot]
    if count>=mm.instance_count:continue
    var base_width:=xf.basis.x.x
    mm.set_instance_transform(count,xf)
    mm.set_instance_color(count,entry[2])
    written[slot]+=1
    if k<2:
     var p:=xf.origin
     var center_key:=_cell(p)
     var mark:=Vector4(p.x,p.z,(12. if k==0 else 8.8)*xf.basis.y.y,(1.8 if k==0 else 2.35)*base_width)
     var dx:=1 if fposmod(p.x,8.)>4. else -1
     var dz:=1 if fposmod(p.z,8.)>4. else -1
     for index in [center_key,center_key+Vector2i(dx,0),center_key+Vector2i(0,dz),center_key+Vector2i(dx,dz)]:
      if not _close.has(index):_close[index]=[]
      _close[index].append(mark)
 for i in _pool.size():_pool[i].visible_instance_count=written[i]
 _tiles=cells

func _ellipse(p:Vector3,w:float,h:float,alpha:float,n:=8):
 var u:=Vector3(.56,0,-.83)*h
 var v:=Vector3(.83,0,.56)*w
 var c:=p+Vector3.UP*.024
 for i in n:
  var a:=TAU*i/n
  var b:=TAU*(i+1)/n
  _shade.tri(c,c+u*cos(a)+v*sin(a),c+u*cos(b)+v*sin(b),Color(SHADOW,alpha))
  _shade.c[-2]=Color(SHADOW,0.)
  _shade.c[-1]=Color(SHADOW,0.)

func _post(p:Vector3,r:float,h:float,top:float,tint:Color,n:=6):
 for i in n:
  var a:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/n)
  var b:=Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+1)/n)
  var color:=tint.darkened(.17+.16*(a.x*.6-a.z*.8))
  _body.quad(p+a*r,p+b*r,p+b*top+Vector3.UP*h,p+a*top+Vector3.UP*h,color)

# Один атлас. Издалека две перекрёстные плоскости и крона для вида сверху.
# Вблизи добавляем объёмные ярусы ветвей вокруг ствола.
class Cards:
 var p:=PackedVector3Array()
 var c:=PackedColorArray()
 var uv:=PackedVector2Array()
 var normals:=PackedVector3Array()
 var idx:=PackedInt32Array()
 func add(region:int,centre:Vector3,right:Vector3,up:Vector3,shade:float,cut:=1.):
  var i:=p.size()
  p.append_array([centre-right+up,centre+right+up,centre+right-up,centre-right-up])
  var n:=right.cross(up).normalized()
  normals.append_array([n,n,n,n])
  idx.append_array([i,i+1,i+2,i,i+2,i+3])
  var a:=Vector2(region%2,region>>1)*.5
  uv.append_array([a,a+Vector2(.5,0),a+Vector2(.5,.5*cut),a+Vector2(0,.5*cut)])
  var tint:=Color(shade,shade,shade,shade)
  c.append_array([tint,tint,tint,tint])
 # Разбиваем проекцию кроны на короткие участки, чтобы на склоне
 # она не висела над землёй и не уходила в склон целиком.
 func shade_patch(region:int,centre:Vector3,right:Vector3,up:Vector3,shade:float):
  var top:=Vector2(region%2,region>>1)*.5
  var tint:=Color(shade,shade,shade,shade)
  for j in 5:
   for k in 4:
    var i:=p.size()
    var q:=Vector2(k/3.,j*.25)
    p.append(centre+right*(q.x*2.-1.)+up*(1.-q.y*2.))
    uv.append(top+q*.5)
    c.append(tint)
    normals.append(Vector3.UP)
    if j<4 and k<3:idx.append_array([i,i+1,i+5,i,i+5,i+4])
 func apply(mesh:ArrayMesh,mat:ShaderMaterial):
  if p.is_empty():return
  var arr:=[]
  arr.resize(Mesh.ARRAY_MAX)
  arr[Mesh.ARRAY_VERTEX]=p
  arr[Mesh.ARRAY_COLOR]=c
  arr[Mesh.ARRAY_NORMAL]=normals
  arr[Mesh.ARRAY_TEX_UV]=uv
  arr[Mesh.ARRAY_INDEX]=idx
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
  mesh.surface_set_material(mesh.get_surface_count()-1,mat)

var _leaves:=Cards.new()
var _cast:=Cards.new()
var _bark_mat:=ShaderMaterial.new()
var _leaf_mat:=ShaderMaterial.new()
var _shadow_mat:=ShaderMaterial.new()
func _tree(oak:bool,far:bool):
 var height:=9.4 if oak else 12.35
 var width:=4.28 if oak else 3.78
 var kind:=int(oak)
 var v:=Vector3.UP*height*.5
 for j in 2:
  var r:=Vector3.RIGHT.rotated(Vector3.UP,PI*.5*j+.36)
  var stem:=Vector3.UP*(.20 if oak else 1.24)
  var shrink:=1. if far else (.75 if oak else .56)
  _leaves.add(kind,v+stem*.5,r*width*shrink,v-stem*.5,.92 if far else .77)
 # Текстурированная тень смещена по направлению света.
 var shadow:=Vector3(.56,0,-.83)*height*.52
 var side:=Vector3(.83,0,.56)*width
 if far:
  _ellipse(shadow,width*.86,height*.62,.57,5)
  _leaves.add(3 if oak else 2,v*1.2,Vector3.RIGHT*width*.83,Vector3.BACK*width*.83,.93)
  return
 _ellipse(Vector3.ZERO,width*.78,width*.75,.47)
 _cast.shade_patch(kind,shadow+Vector3.UP*.036,side,shadow,.43)
 # Корневой наплыв связывает ствол с землёй. Затемнение у основания
 # и кора накладываются только на ближние деревья.
 var r:=.21 if oak else .17
 var wood:=Color("796559") if oak else Color("705c4c")
 _post(Vector3.DOWN*.18,r*1.62,.63,r,wood.darkened(.06),6)
 _post(Vector3.UP*.45,r,4.5,.105,wood,6)
 if oak:
  for i in 9:
   var dir:=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/9.)
   var pos:=dir*_rng.randf_range(1.48,2.1)+Vector3.UP*_rng.randf_range(4.5,6.35)
   if i%2==0:_limb(Vector3.UP*(2.15+.18*i),pos,.088,wood)
   var extent:=dir.cross(Vector3.UP)*1.8
   var sunlight:=.76+(dir.z-dir.x)*.109
   _leaves.add(3,pos,extent,(Vector3.UP-dir*.7)*1.86,sunlight)
   _leaves.add(3,pos+Vector3.UP*.63,extent,dir*1.31+Vector3.UP*1.25,sunlight+.08)
  for k in 4:
   var dir:=Vector3.RIGHT.rotated(Vector3.UP,k*PI*.5+.28)
   _leaves.add(3,v*1.5+dir*.87,dir.cross(Vector3.UP)*2.12,dir*1.3-Vector3.UP*1.49,.89)
 else:
  for i in 7:
   var t:=i/6.
   var y:=2.36+t*8.15
   var radius:=lerpf(2.61,.82,t)
   for j in 5:
    var dir:=Vector3.RIGHT.rotated(Vector3.UP,j*TAU/5.+i*2.03)
    var pos:=dir*radius*.5+Vector3.UP*(y+_rng.randf_range(-.25,.25))
    var u:=dir.cross(Vector3.UP)*radius*.84
    var slope:=Vector3.UP*(radius*.36+.45)-dir*radius*.57
    var sun:=clampf(.70+(dir.z-dir.x)*.115+t*.19,.55,1.)
    _leaves.add(2,pos,u,slope,sun)


# Породы и подлесок выбираются по стабильной маске пятен. Участки
# сохраняют координаты и столкновения при переходе ближний ↔ дальний.
func _species(kind:int,x:float,z:float)->int:
 if kind==5:return 5
 var patch:=sin(x*.104+z*.043)+cos(z*.161-x*.046)
 var mix_value:=sin(x*14.23+z*13.72)+.83*patch
 if kind==4:return 10 if mix_value<.11 else 4
 if kind%2==0:return kind+6 if mix_value>.23 else kind
 return kind+6 if mix_value<.17 else kind

func _woodland_layers():
 var first:=_leaf_mat
 _leaf_mat=ShaderMaterial.new()
 _leaf_mat.shader=first.shader
 _leaf_mat.set_shader_parameter("atlas",preload("res://assets/pad/woodland.png"))
 _leaf_mat.set_shader_parameter("woodland",true)
 var original_shadow:=_shadow_mat
 _shadow_mat=original_shadow.duplicate()
 _shadow_mat.set_shader_parameter("elevation",terrain.texture)
 _shadow_mat.set_shader_parameter("atlas",preload("res://assets/pad/woodland.png"))
 for far in [false,true]:
  for birch in [false,true]:
   _woodland_tree(birch,far)
   _layer(2800 if far else 880,not far)
   if birch and not far:
    var white:=_bark_mat.duplicate()
    white.set_shader_parameter("birch",true)
    _pool[-1].mesh.surface_set_material(0,white)
 # Две наклонные розетки папоротника с разной высотой вай.
 for i in 2:
  var p:=Vector3(.35*i,0.,.135*i)
  var h:=.47-.105*i
  for j in 3:
   var d:=Vector3.RIGHT.rotated(Vector3.UP,PI*j/3.+i)
   _leaves.add(3,p+Vector3.UP*(h-.045),d*h*1.47,(Vector3.UP+d*.14)*h,.87+.06*j)
  _ellipse(p,h*1.68,h*1.22,.47,5)
 _layer(840)
 _leaf_mat=first
 _shadow_mat=original_shadow

func _limb(start:Vector3,end:Vector3,r:float,wood:Color):
 var z:=(end-start).normalized()
 var x:=z.cross(Vector3.UP).normalized()*r
 var y:=z.cross(x)
 for j in 3:
  var a:=TAU*j/3.
  var b:=TAU*(j+1)/3.
  var v:=x*cos(a)+y*sin(a)
  var w:=x*cos(b)+y*sin(b)
  _body.quad(start+v,start+w,end+w*.33,end+v*.33,wood if j==0 else wood.darkened(.24))

func _woodland_tree(birch:bool,far:bool):
 var height:=9.85 if birch else 12.35
 var width:=3.41 if birch else 3.93
 var kind:=int(birch)
 var shadow:=Vector3(.56,0,-.83)*height*.52
 var side:=Vector3(.83,0,.56)*width
 # Для ближнего дерева оставляем на карточке только крону. Ствол
 # и основания ветвей объёмные и не повторяются на пересечениях.
 var cut:=1. if far else (.779 if birch else .461)
 var v:=height*cut*.5
 for j in 2:
  var dir:=Vector3.RIGHT.rotated(Vector3.UP,PI*.5*j+.22)
  var size:=width*(1. if far else .87)
  _leaves.add(kind,Vector3.UP*(height-v),dir*size,Vector3.UP*v,.93 if far else .84,cut)
 var top:=Vector3.UP*height*(.68 if birch else .80)
 var extent:=width*(.72 if far else .49)
 _leaves.add(2 if birch else 0,top,Vector3.RIGHT*extent,(Vector3.BACK+Vector3.UP*.43)*extent,.87,1. if birch else .43)
 if far:
  _ellipse(shadow,width*.86,height*.62,.47,5)
  return
 _ellipse(Vector3.ZERO,width*.69,width*.72,.52)
 _cast.shade_patch(kind,shadow+Vector3.UP*.036,side,shadow,.38)
 var wood:=Color("e5decb") if birch else Color("89614d")
 var r:=.135 if birch else .18
 _post(Vector3.DOWN*.18,r*1.56,.7,r,wood.darkened(.08),7)
 _post(Vector3.UP*.52,r,5.1 if birch else 8.6,.083,wood,7)
 for i in 6:
  var d:=Vector3.RIGHT.rotated(Vector3.UP,2.4*i)
  var p:=Vector3.UP*((2.12+i*.32) if birch else (4.39+i*.65))
  var reach:=1.13+.34*sin(i*1.84)
  if not birch and i<3:reach*=.44
  var tip:=p+d*reach+Vector3.UP*(1.22 if birch else .26)
  _limb(p,tip,.059 if birch else .064,wood.darkened(.27))
  if birch:
   _leaves.add(2,tip+Vector3.UP*.51,d.cross(Vector3.UP)*1.12,(Vector3.UP-d*.51)*1.12,.73)
 for i in 14:
  var d:=Vector3.RIGHT.rotated(Vector3.UP,2.4*i+.7)
  var t:=i/14.
  var h:=4.12+4.49*t if birch else 7.31+3.89*t
  var radius:=(1.61 if birch else 1.53)*(.91+.17*sin(i*2.17)-.37*t)
  var p:=Vector3.UP*h+d*radius
  var u:=d.cross(Vector3.UP)
  var sun:=clampf(.78+(d.z-d.x)*.08+t*.19,.61,1.)
  if birch:
   _leaves.add(2,p,u*1.34,(Vector3.UP-d*.51)*1.56,sun)
  else:
   _leaves.add(0,p,u*1.41,Vector3.UP*1.17-d*.48,sun*.9,.438)
   if i<8:_leaves.add(0,p+Vector3.UP*.44,u*1.21,d*.58+Vector3.UP*.74,sun*.94,.438)

func _crown(p:Vector3,size:Vector3,tint:Color,n:int):
 var rim:=PackedVector3Array()
 var bottom:=p-Vector3.UP*size.y*.86
 var apex:=p+size*Vector3(.14,1.,-.16)
 for i in n:
  var a:=i*TAU/n
  rim.append(p+Vector3(cos(a),_rng.randf_range(-.36,.34),sin(a))*size*_rng.randf_range(.83,1.16))
 for i in n:
  var a:=rim[i]
  var b:=rim[(i+1)%n]
  var sun:=clampf(.61+(a.z-p.z)*.43/size.z-(a.x-p.x)*.35/size.x,0.,1.)
  var tint1:=tint.darkened(.39-.31*sun+_rng.randf_range(.0,.13))
  _body.tri(a,b,apex,tint1)
  _body.tri(a,b,bottom,tint1.darkened(.29+_rng.randf_range(.0,.12)))

func _wheat():
 for i in 28:
  var tip:=Vector3(_rng.randf_range(-.42,.42),0,_rng.randf_range(-.93,.93))
  var blade:=Vector3(.021,0,_rng.randf_range(-.04,.04))
  var aim:=Vector3(_rng.randf_range(-.14,.14),_rng.randf_range(.13,.5),_rng.randf_range(-.13,.14))
  var shade:=Color("788943").lerp(Color("e4c57c"),_rng.randf())
  _body.tri(tip-blade,tip+blade,tip+aim,shade)
  _body.c[-2]=shade.darkened(.44)
  _body.c[-3]=shade.darkened(.46)
 _ellipse(Vector3.ZERO,.6,1.01,.44,5)

func _verge():
 for i in 4:
  var p:=Vector3(_rng.randf_range(-.7,.7),0,_rng.randf_range(-.6,.9))
  for j in 7:
   var d:=Vector3.RIGHT.rotated(Vector3.UP,j*TAU/7.)
   var w:=d.cross(Vector3.UP)*.023
   var c:=Color("48592b").lerp(Color("afa761"),_rng.randf())
   _body.tri(p+d*.12-w,p+d*.12+w,p+d*.33+Vector3.UP*_rng.randf_range(.17,.48),c)
  _ellipse(p,.44,.47,.45,5)
 _crown(Vector3(0,.1,0),Vector3(.38,.19,.41),Color("7e705b"),5)
 for j in 4:
  var dir:=Vector3.RIGHT.rotated(Vector3.UP,PI*.5*j)
  _leaves.add(3,Vector3(.82,.32,.49)+dir*.28,dir.cross(Vector3.UP)*.68,Vector3.UP*.57-dir*.38,.86)
 _ellipse(Vector3(.6,0,.34),.94,1.7,.66)

func _box(p:Vector3,size:Vector3,c:Color):
 var points:=[Vector3(-1,0,1),Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]
 var u:=Vector3.UP*size.y*.5
 for i in 4:
  points[i]=p+points[i]*size*.5
 for i in 4:
  var a:Vector3=points[i]
  var b:Vector3=points[(i+1)%4]
  _body.quad(a-u,a+u,b+u,b-u,c.darkened([.1,.29,.36,.2][i]))
 _body.quad(points[0]+u,points[1]+u,points[2]+u,points[3]+u,c)

func _log(x:float,y:float,z:float,length:float,r:float,c:Color):
 for i in 8:
  var a:=TAU*i/8.
  var b:=TAU*(i+1)/8.
  var offset1:=Vector3(0,r*cos(a),r*sin(a))
  var offset2:=Vector3(0,r*cos(b),r*sin(b))
  var lo:=Vector3(x-length*.5,y,z)
  var hi:=Vector3(x+length*.5,y,z)
  _body.quad(lo+offset1,hi+offset1,hi+offset2,lo+offset2,c.darkened(.32-.27*cos(a)))
  _body.tri(lo,lo+offset1,lo+offset2,Color("998466"))
  _body.tri(hi,hi+offset1,hi+offset2,Color("b19a79"))

func _bunker():
 # Землянка и ход сообщения.
 var wood:=Color("94704c")
 var turf:=Color("66762f")
 _box(Vector3(0,1.36,-.45),Vector3(9.2,2.72,5.25),Color("302e20"))
 _box(Vector3(0,1.12,2.21),Vector3(1.87,2.23,.16),Color("100f0a"))
 for side in [-1,1]:
  for j in 8:
   _log(2.87*side,.152+j*.316,2.9,_rng.randf_range(3.92,4.19),.17,wood.darkened(_rng.randf_range(.0,.23)))
  for x in [1.01,4.64]:
   _post(Vector3(x*side,0,3.1),.19,2.76,.18,wood,8)
  for j in 7:
   _crown(Vector3(5.08*side,1.,j-3.46),Vector3(1.57,1.72,1.71),turf,6)
 for z in 16:
  _log(0,2.61,3.34-.421*z,10.8,.222,wood)
 _box(Vector3(0,2.87,0),Vector3(10.21,.34,6.72),Color("706040"))
 for i in 46:
  var p:=Vector3(_rng.randf_range(-4.8,4.8),3.,_rng.randf_range(-3.2,3.2))
  _crown(p,Vector3(1.44,.36,1.23),turf.lerp(Color("99a33d"),_rng.randf()),5)
 _ellipse(Vector3(1.12,0,-.74),9.2,8.48,.9)
 _box(Vector3(12.6,.027,2.5),Vector3(15.65,.05,3.51),Color("46372a"))
 for s in [-1,1]:
  var z:float=2.5+s*1.72
  for i in 4:
   for j in 4:
    _log(6.6+i*3.92,.166+j*.32,z,3.95,.175,wood.darkened(_rng.randf_range(.18,.37)))
   _post(Vector3(5.+i*3.92,0,z-.2*s),.125,1.29,.115,wood,7)
   _crown(Vector3(6.6+i*3.92,.6,z+.68*s),Vector3(3.6,.94,1.57),Color("a08e54"),7)
 for i in 6:
  _box(Vector3(11.9+i*.35,.105,2.5),Vector3(.308,.152,2.8),wood.darkened(_rng.randf_range(0.,.26)))
