extends Node3D
## Деревня. Геометрия и границы каждой стены построены из одних проёмов.
## Координаты маршрутов в мировых метрах, весь узел расположен в начале мира.
const WOOD=Color("805437")
const DARK=Color("503827")
const TRIM=Color("edd9a6")
const BRICK=Color("ad6746")
const BLACK=Color("312d29")
const SHADOW=Color("171b20")
const UP=Vector3.UP
const EX=Vector3.RIGHT
const EZ=Vector3.BACK
const EAST_STREETS:=[160.,220.,282.]
var entrance:=Vector3(32.,3.6,12.)
var houses:Array[Vector3]=[]
var routes:Array=[]
var _solid:Dictionary={}
var _rng:=RandomNumberGenerator.new()
var _p:=PackedVector3Array()
var _c:=PackedColorArray()
var _uv:=PackedVector2Array()
var _types:=PackedVector2Array()
var _idx:=PackedInt32Array()
var _lod:=PackedInt32Array()
var _shadows:=PackedVector3Array()
var _alpha:=PackedColorArray()
var _base:=Vector3.ZERO
var _made:=false
const ROOF_RISE:=[2.22,2.79,1.59,2.44,2.07]
const PORCH_DEPTH:=[1.72,.97,0.]
var damage:=preload("res://house_damage.gd").new()
var _owner:Dictionary[AABB,int]={}
var _shell:=false

func _chimney(id:int)->Vector3:
 return Vector3(3.12 if id%4!=3 else -2.96,3.37+ROOF_RISE[id%5]+.57,-1.58)

func _key(p:Vector3)->Vector2i:
 return Vector2i(floori(p.x*.25),floori(p.z*.25))

func _wall(at:Vector3,size:Vector3,margin:=.115):
 var a:=AABB(at+_base-size*.5,size).grow(margin)
 if _shell:_owner[a]=houses.size()-1
 var lo:=_key(a.position)
 var hi:=_key(a.end)
 for x in range(lo.x,hi.x+1):
  for z in range(lo.y,hi.y+1):
   var k:=Vector2i(x,z)
   if not _solid.has(k):_solid[k]=[]
   _solid[k].append(a)

func blocked(p:Vector3)->bool:
 if p.y>17. or p.x<6. or p.x>312. or p.z>19. or p.z< -88.:return false
 for a:AABB in _solid.get(_key(p),[]):
  if not a.has_point(p):continue
  if damage.cuts.is_empty() or not _owner.has(a):return true
  var id:=_owner[a]
  if not damage.opened(id,p-houses[id]):return true
 return false

func break_surface(p:Vector3)->bool:
 for a:AABB in _solid.get(_key(p),[]):
  if not a.has_point(p) or not _owner.has(a):continue
  var id:=_owner[a]
  if damage.opened(id,p-houses[id]):continue
  return damage.strike(id,houses[id],p,ROOF_RISE[id%5],id>=16 and id%5 in [0,2])
 return false

func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color,kind:=0):
 var n:=_p.size()
 _p.append_array([a+_base,b+_base,c+_base,d+_base])
 _c.append_array([color,color,color,color])
 var u:=(b-a).normalized()
 # Проекция по плоскости грани. На вальме и фронтоне укороченная
 # верхняя кромка остаётся в том же масштабе, что и нижняя.
 var v:=(d-a).slide(u).normalized()
 var w:=a.distance_to(b)
 var h:=(d-a).dot(v)
 _uv.append_array([Vector2(a.dot(u),a.dot(v)),Vector2(b.dot(u),b.dot(v)),
  Vector2(c.dot(u),c.dot(v)),Vector2(d.dot(u),d.dot(v))])
 var k:=Vector2(kind,0.)
 _types.append_array([k,k,k,k])
 _idx.append_array([n,n+1,n+2,n,n+2,n+3])
 # Дальний план использует те же вершины без мелких граней.
 if w*h>.23:_lod.append_array([n,n+1,n+2,n,n+2,n+3])

func _plank(at:Vector3,r:Vector3,h:Vector3,c:Color,k:=0):
 _face(at-r-h,at+r-h,at+r+h,at-r+h,c,k)

func _box(p:Vector3,d:Vector3,c:Color,k:=0,solid:=false):
 if solid:_wall(p,d)
 var x:=EX*d.x*.5
 var z:=EZ*d.z*.5
 var y:=UP*d.y*.5
 _plank(p+z,x,y,c,k)
 _plank(p-z,x,y,c.darkened(.34),k)
 _plank(p+x,z,y,c.darkened(.26),k)
 _plank(p-x,z,y,c.darkened(.10),k)
 _plank(p+y,x,z,c.lightened(.045),k)
 _plank(p-y,x,z,c.darkened(.54),k)

func _shadow(at:Vector3,x:Vector3,z:Vector3,alpha:=.41):
 var q:=at+_base+UP*.034
 _shadows.append_array([q-x-z,q-x+z,q+x+z,q-x-z,q+x+z,q+x-z])
 var col:=Color(SHADOW,alpha)
 _alpha.append_array([col,col,col,col,col,col])

# Рассеянная тень по краям основания. Четыре полосы рядом с контуром
# вместо дополнительной плоскости под всем домом.
func _contact(p:Vector3,x:Vector3,z:Vector3,alpha:=.42):
 var center:=_base+p+UP*.039
 var ink:=Color(SHADOW,alpha)
 var clear:=Color(SHADOW,0.)
 var corners:=[x+z,x-z,-x-z,z-x]
 var blur:=minf(.86,minf(x.x,z.z)*.74+.11)
 for i in 4:
  var n:Vector3=corners[i]
  var following:Vector3=corners[(i+1)%4]
  var a:=center+n
  var b:=center+following
  var c:=b+following.sign()*blur
  var e:=a+n.sign()*blur
  _shadows.append_array([a,b,c,a,c,e])
  _alpha.append_array([ink,ink,clear,ink,clear,clear])

func _flush(limit:=0.):
 if _p.is_empty():return
 var a:=[]
 a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=_p
 a[Mesh.ARRAY_COLOR]=_c
 a[Mesh.ARRAY_TEX_UV]=_uv
 a[Mesh.ARRAY_TEX_UV2]=_types
 a[Mesh.ARRAY_INDEX]=_idx
 var mesh:=ArrayMesh.new()
 var lods:={}
 if not _lod.is_empty() and _lod.size()<_idx.size():lods[.32]=_lod
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
 var mat:=ShaderMaterial.new()
 mat.shader=preload("res://village.gdshader")
 mat.set_shader_parameter("house_center",_base)
 if _base!=Vector3.ZERO:
  var id:=houses.size()-1
  mat.set_shader_parameter("house",true)
  mat.set_shader_parameter("porch_depth",PORCH_DEPTH[id%3])
  mat.set_shader_parameter("chimney",_chimney(id))
 mat.set_shader_parameter("grain",preload("res://assets/pad/asphalt.jpg"))
 mesh.surface_set_material(0,mat)
 if _base!=Vector3.ZERO:damage.surfaces.append(mat)
 if not _shadows.is_empty():
  var b:=[]
  b.resize(Mesh.ARRAY_MAX)
  b[Mesh.ARRAY_VERTEX]=_shadows
  b[Mesh.ARRAY_COLOR]=_alpha
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,b)
  var shade:=StandardMaterial3D.new()
  shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  shade.vertex_color_use_as_albedo=true
  shade.vertex_color_is_srgb=true
  shade.cull_mode=BaseMaterial3D.CULL_DISABLED
  shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
  mesh.surface_set_material(1,shade)
 var node:=MeshInstance3D.new()
 node.mesh=mesh
 node.visibility_range_end=limit
 node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(node)
 _p.clear()
 _c.clear()
 _uv.clear()
 _types.clear()
 _idx.clear()
 _lod.clear()
 _shadows.clear()
 _alpha.clear()

# Стены собраны из простенков. Фасады по +Z и -Z имеют вход в центре.
func _facade(normal:Vector3,r:Vector3,extent:float,open:bool,color:Color,trim:Color,k:int):
 var u:=r.abs()
 var w:=normal.abs()
 var p:=normal*(4. if open else 5.4)
 var depth:=w*.25
 var sill:=.88
 var top:=2.62
 var tint:=color
 var width:=1.12
 var dx:=3.27 if open else 1.94
 var door:=1.13 if open else 0.
 var beam:=2.8 if open else top
 _box(p+UP*(3.46+beam)*.5,depth+u*extent*2.+UP*(3.46-beam),color,k,true)
 if open:
  _box(p+UP*(beam+top)*.5+r*(extent+door)*.5,depth+u*(extent-door)+UP*(beam-top),tint,k,true)
  _box(p+UP*(beam+top)*.5-r*(extent+door)*.5,depth+u*(extent-door)+UP*(beam-top),tint,k,true)
  _box(p+UP*beam+normal*.04,depth+u*2.61+UP*.17,trim)
  _box(p+UP*2.96+normal*.27,u*3.14+w*.93+UP*.11,DARK,1)
  _box(p+UP*3.05+normal*.27,u*3.24+w*1.+UP*.08,trim)
  for sx in [-1.4,1.4]:
   var lamp:=p+normal*.255+r*float(sx)+UP*2.35
   _box(lamp,Vector3(.21,.32,.21),BLACK)
   _box(lamp,Vector3(.233,.22,.233),Color("ffd57e"))
   _box(lamp+UP*.175,Vector3(.29,.048,.29),BLACK)
 for dir in [-1.,1.]:
  var t:=r*float(dir)
  for span in [Vector2(door,dx-width),Vector2(dx+width,extent)]:
   _box(p+t*(span.x+span.y)*.5+UP*top*.5,depth+u*(span.y-span.x)+UP*top,tint,k,true)
  var seat:=p+t*dx
  _box(seat+UP*sill*.5,depth+u*width*2.+UP*sill,color,k,true)
  _box(seat+UP*top,u*2.63+w*.37+UP*.16,trim)
  _box(seat+UP*sill,u*2.59+w*.53+UP*.13,TRIM)
  _box(seat+UP*(sill-.13)+normal*.15,u*2.34+w*.11+UP*.14,trim)
  for s in [-1.,1.]:
   var jamb:=seat+r*width*float(s)+UP*(sill+top)*.5
   _box(jamb,w*.34+UP*(top-sill)+u*.14,TRIM)
   _box(jamb+normal*.093+t*.02,w*.225+UP*1.72+u*.068,trim)
  if open:
   var panel:=seat+t*1.62+normal*.18+UP*1.73
   var shutter:=trim.lerp(DARK,.2 if houses.size()%3!=0 else .47)
   _box(panel,u*.76+w*.08+UP*1.76,shutter)
   # Рейки и кованые петли лежат на плоскости ставни.
   for slat in 4:
    _plank(panel+normal*.048+t*(-.30+.20*slat),r*.013,UP*.86,shutter.darkened(.31))
   for y in [-.63,.65]:
    _plank(panel+normal*.059+UP*float(y),r*.37,UP*.048,shutter.darkened(.38))
    _plank(panel+normal*.067+UP*float(y)-t*.24,r*.146,UP*.024,BLACK)
   _box(p+t*door+UP*1.39,depth+w*.17+UP*2.78+u*.16,TRIM)
   _box(p+t*(door+.14)+normal*.16+UP*1.38,w*.09+UP*2.77+u*.11,trim)
   _box(p+t*(extent+door)*.5+UP*.22,u*(extent-door)+UP*.44+w*.33,Color("867362"),3)
  else:
   _box(p+t*extent*.5+UP*.22,u*extent+UP*.44+w*.33,Color("867362"),3)
  _box(p+t*(extent-.05)+UP*1.74,w*.35+u*.24+UP*3.48,trim.darkened(.29))
 _box(p+UP*3.34+normal*.09,u*(extent*2.+.24)+UP*.17+w*.25,TRIM,1)

# Эмалированный номер у двери. Цифры остаются в меше фасада
# и исчезают вместе со стеной в месте повреждения.
func _address(index:int):
 var center:=Vector3(-1.64,1.88,4.157)
 _plank(center,EX*.235,UP*.149,Color("19383f"))
 var masks:=[63,6,91,79,102,109,125,7,127,111]
 var digits:=str(index+1)
 for n in digits.length():
  var mask:int=masks[int(digits[n])]
  var origin:=center+EX*(n-.5*(digits.length()-1))*.17+EZ*.006
  for i in 7:
   if not (mask & (1<<i)):continue
   if i in [0,3,6]:
    var y:=.098 if i==0 else (-.098 if i==3 else 0.)
    _plank(origin+UP*y,EX*.064,UP*.014,TRIM)
   else:
    var at:=origin+EX*(.052 if i<3 else -.052)+UP*(.05 if i in [1,5] else -.05)
    _plank(at,EX*.012,UP*.05,TRIM)

func _roof(color:Color,paint:Color,index:int):
 var rise:float=ROOF_RISE[index%5]
 var ridge:=3.37+rise
 var crest:=ridge-.06
 var hip:=index>=16 and index%5 in [0,2]
 var half:=2.935 if hip else 6.
 var sheet:=4 if index%3==1 else 2
 for direction in [-1.,1.]:
  var side:=float(direction)
  var slope:=EZ*2.26*side-UP*(rise*.5)
  var mid:=UP*(3.37+rise*.5)+EZ*2.26*side
  if hip:
   # Вальмовые крыши с укороченным коньком на новых улицах.
   var a:=mid+slope
   var b:=mid-slope
   _face(a-EX*6.,a+EX*6.,b+EX*half,b-EX*half,color.darkened(.25 if side<0. else .03),sheet)
   var edge:=EX*6.*side+UP*3.37
   var peak:=EX*half*side+UP*ridge
   _face(edge-EZ*4.52,edge+EZ*4.52,peak+EZ*.01,peak-EZ*.01,color.darkened(.34 if side>0. else .09),sheet)
   _box(edge-UP*.076,Vector3(.1,.17,9.04),color.darkened(.36))
   for end in [-1,1]:
    var foot:=edge+EZ*float(end)*4.52
    _plank((peak+foot)*.5,(peak-foot)*.5,UP*.068,color.darkened(.19))
  else:
   _plank(mid,EX*6.,slope,color.darkened(.25 if side<0. else .03),sheet)
   _plank(mid-UP*.15,EX*6.,slope,DARK,1)
  _box(EZ*4.52*side+UP*3.30,Vector3(12.,.17,.115),color.darkened(.36))
  if hip:continue
  for edge in [-1.,1.]:
   _plank(mid+EX*6.*float(edge)-UP*.08,slope,UP*.094,TRIM)
  # Щипец.
  var x:=EX*5.4*side
  var a:=UP*3.45+x
  _face(a-EZ*4.16,a+EZ*4.16,x+UP*crest+EZ*.04,x+UP*crest-EZ*.04,paint.darkened(.21),1)
  _box(x+UP*4.33,Vector3(.1,.77,1.21),TRIM)
  _box(x+UP*4.33,Vector3(.16,.62,1.07),BLACK)
  for j in 4:
   _box(x+UP*(4.07+j*.151),Vector3(.19,.046,1.07),WOOD)
 _box(UP*ridge,Vector3(half*2.+.1,.14,.21),color.darkened(.29))
 # Ливневые желоба вдоль обоих скатов, трубы на противоположных углах.
 for sign_z:int in [-1,1]:
  var gutter:=EZ*float(sign_z)*4.57+UP*3.227
  var iron:=Color("625e52").lerp(color,.25)
  _box(gutter,Vector3(11.91,.094,.126),iron)
  var drain:=EX*(5.17*sign_z)+EZ*float(sign_z)*4.25
  _box(drain+UP*1.58,Vector3(.127,2.88,.127),iron)
  _plank(drain+UP*3.10+EZ*(.16*sign_z),EX*.064,EZ*(.16*sign_z)+UP*.13,iron)
  for y in [.49,1.38,2.77]:
   _plank(drain+UP*float(y)+EZ*(.067*sign_z),EX*.083,UP*.033,BLACK)
 _box(Vector3(0,3.425,0),Vector3(10.82,.108,8.15),DARK,1,true)
 for seg in 8:
  var h:=(rise-.05)*(8-seg)*.125
  _wall(UP*(3.46+h*.5),Vector3(6.+.75*(seg+1) if hip else 10.89,h,(seg+1)*1.12))
 var cap:=_chimney(index)
 var shaft:=cap.y-3.7
 _box(cap-UP*shaft*.5,Vector3(.74,shaft,.69),BRICK,3,true)
 _box(cap,Vector3(.91,.17,.89),Color("918269"))
 _box(cap+UP*.09,Vector3(.46,.036,.46),BLACK)
 var flashing:=cap+UP*(rise*cap.z/4.52+.028-.57)
 _plank(flashing,EX*.56,EZ*.53+UP*(rise*.53/4.52),Color("4b4842"))
 if index%3==0:
  for sx in [-1.,1.]:
   _box(cap+EX*.334*float(sx)+UP*.242,Vector3(.056,.36,.63),BLACK)
  _box(cap+UP*.421,Vector3(.94,.065,.98),Color("514943"))
 if index%3!=2:
  var deep:float=PORCH_DEPTH[index%3]
  for s in [-1.,1.]:
   var edge:=EX*float(s)
   var slope:=edge*1.07-UP*.42
   var center:=Vector3(0,3.53,4.14+deep*.5)+edge*1.07
   _plank(center,EZ*deep*.66,slope,color.darkened(.29 if s>0 else .05),sheet)
   _plank(center+EZ*deep*.661,slope,UP*.073,TRIM)
   _plank(center+EZ*deep*.562-UP*.212,slope,UP*.205,paint,1)
   var post:=edge*1.76+EZ*(4.+deep)
   _box(post+UP*1.52,Vector3(.16,3.04,.16),TRIM,0,true)
   _box(post+UP*.33,Vector3(.24,.66,.24),DARK)
   _contact(post,EX*.14,EZ*.14,.55)
  _box(Vector3(0.,3.015,4.+deep),Vector3(3.74,.19,.16),TRIM,1)
  _shadow(Vector3(0.,0.,4.+deep*.5),EX*2.,EZ*(.5*deep),.23)

func _furniture(index:int):
 # Проход от двери до двери остаётся свободным.
 _box(UP*.04,Vector3(10.63,.06,7.89),Color("906744"),1)
 for sign_x in [-1,1]:
  var x:=float(sign_x)
  _box(Vector3(x*3.75,3.22,0),Vector3(.24,.33,7.94),DARK,1)
  _box(Vector3(x*2.,3.22,0),Vector3(.2,.3,7.92),DARK,1)
 var carpet:=Color("954530") if index%2==0 else Color("476565")
 _plank(UP*.079,EX*1.43,EZ*2.35,carpet,5)
 for d in [-1.,1.]:
  _plank(UP*.083+EZ*2.21*float(d),EX*1.37,EZ*.048,TRIM)
  _plank(UP*.083+EX*1.29*float(d),EX*.042,EZ*2.24,TRIM)
 # Занавески собраны вдоль косяков вне пролётного сечения.
 if index%3!=2:
  var linen:=Color("d8caa5") if index%3==0 else Color("8ba3a0")
  for direction:int in [-1,1]:
   for sx:int in [-1,1]:
    var center:=Vector3(3.27*sx,2.77,direction*3.746)
    _plank(center,EX*1.54,UP*.026,DARK)
    for edge:int in [-1,1]:
     var seam:=center+EX*edge*1.139
     var pull:=seam+EX*edge*.111-UP*1.166
     for pleat in 4:
      var offset:=EX*edge*(.083*pleat)-EZ*direction*(.041*(pleat%2))
      var shade:=linen.darkened(.16*(pleat%2))
      var hem:=seam+offset-UP*(1.964+.023*(pleat%2))
      _plank((seam+pull+offset*1.49)*.5,EX*.044,(pull-seam-offset*.51)*.5,shade)
      _plank((hem+pull+offset*.49)*.5,EX*.043,(hem-pull-offset*.49)*.5,shade.darkened(.13))
 var table:=Vector3(3.45,0.,-.48)
 _box(table+UP*.94,Vector3(2.42,.14,1.27),WOOD.lightened(.12),1)
 _wall(table+UP*.52,Vector3(2.41,1.,1.26))
 for d in [-1.,1.]:
  _box(table+EX*float(d)+UP*.5,Vector3(.14,.86,.92),WOOD,1)
  _box(table+EZ*1.03*float(d)+UP*.39,Vector3(2.,.57,.4),DARK,1,true)
  _box(table+EZ*1.03*float(d)+UP*.69,Vector3(2.16,.11,.44),WOOD,1)
 var cloth:=Color("bdab88") if index%2==0 else Color("8a6453")
 _plank(table+UP*1.018,EX*.43,EZ*.654,cloth)
 for z in [-1.,1.]:
  var drop:=table+UP*.863+EZ*float(z)*.657
  _plank(drop,EX*.43,UP*.158,cloth.darkened(.1))
  _plank(drop-UP*.10+EZ*float(z)*.004,EX*.43,UP*.018,carpet)
 var pot:=table+EX*.68+UP*1.013
 for i in 8:
  var a:=EX.rotated(UP,TAU*i/8.)
  var b:=EX.rotated(UP,TAU*(i+1)/8.)
  _face(pot+a*.083,pot+b*.083,pot+b*.112+UP*.184,pot+a*.112+UP*.184,Color("98a687").darkened(.23*(1.-a.z)))
  _face(pot+a*.112+UP*.17,pot+b*.112+UP*.17,pot+b*.001+UP*.17,pot+a*.001+UP*.17,BLACK)
 # Печь, полки и утварь.
 _box(Vector3(4.52,1.45,-3.),Vector3(1.34,2.88,1.57),Color("b8a78d"),3,true)
 _box(Vector3(4.52,.79,-2.16),Vector3(.87,.75,.14),BLACK)
 _box(Vector3(4.52,1.36,-2.14),Vector3(1.42,.12,.43),DARK)
 _box(Vector3(-4.89,1.10,-.3),Vector3(.43,2.07,1.82),DARK,1,true)
 for i in 4:
  _box(Vector3(-4.56,.54+i*.545,-.3),Vector3(.5,.076,1.9),WOOD)
  for j in 4:
   var height:=.172+float((i+j+index)%4)*.06
   var book:=Vector3(-4.51,.58+height*.5+i*.545,-.98+j*.46)
   var shade:Color=[Color("af794c"),Color("899889"),TRIM][(i+j+index)%3]
   _plank(book+EX*.10,EZ*.13,UP*height*.5,shade)
   _plank(book+UP*height*.5,EZ*.13,EX*.10,shade.lightened(.08))
   for dz in [-.13,.13]:
    _plank(book+EZ*float(dz),EX*.10,UP*height*.5,shade.darkened(.28))
 _box(Vector3(-3.74,.34,2.91),Vector3(2.71,.56,1.31),DARK,1,true)
 _box(Vector3(-3.74,.65,2.91),Vector3(2.60,.14,1.26),Color("587470"))
 _box(Vector3(-4.66,.78,2.91),Vector3(.51,.17,.94),TRIM)
 _box(Vector3(-3.1,.37,-3.49),Vector3(2.8,.59,.65),WOOD,1,true)
 _box(UP*3.14,Vector3(.04,.49,.04),BLACK)
 _box(UP*2.92,Vector3(.55,.17,.55),Color("676e57"))
 _box(UP*2.8,Vector3(.25,.125,.25),Color("ffeeae"))

func _house(id:int,p:Vector3):
 _base=p
 houses.append(p)
 _shell=true
 var palettes:=[["e9dcbf","418181","ba6242"],["88a5a4","eedaa6","696b60"],
  ["ce9a5f","71483c","5a6e6e"],["9fa77d","e8d6a5","9d5940"],
  ["c49f8a","45706c","5f5148"],["e0d9c6","766445","bf714b"],
  ["95b3ac","f5e4bd","974632"],["fee3ac","406778","517372"],
  ["cf936b","fff2c6","67524b"],["86a18b","ead9b8","954636"],
  ["e6d5aa","904637","885b43"],["8babab","f7e6bf","436579"],
  ["dfac7d","45646f","a74938"],["e7d6bc","624c46","677572"],
  ["96ad80","fde5ac","536967"],["9daab3","5e3d31","a96749"]]
 var palette:Array=palettes[id%palettes.size()]
 var color:=Color(palette[0]).lerp(Color("877e68"),.21)
 var accent:=Color(palette[1])
 var top:=Color(palette[2]).lerp(Color("6a6255"),.21).darkened(.035*float(id%4))
 var kind:=0 if id%5==0 else (3 if id%4==0 else 1)
 for direction in [-1.,1.]:
  _facade(EZ*float(direction),EX,5.4,true,color,accent,kind)
  _facade(EX*float(direction),EZ,4.,false,color,accent,kind)
 _address(id)
 _roof(top,color,id)
 _shell=false
 _furniture(id)
 for i in 4:
  var paving:=Color("ab9880").darkened(.045*float((id+i)%4))
  _box(Vector3(0,.034,4.52+i*.62),Vector3(2.27,.085,.537),paving,1)
  _shadow(Vector3(0.,0.,4.52+i*.62),EX*1.17,EZ*.31,.63)
 # Тень под свесом, тени на траве и опорные камни.
 _shadow(Vector3.ZERO,EX*5.49,EZ*4.1,.63)
 _contact(Vector3.ZERO,EX*5.49,EZ*4.1,.58)
 _shadow(Vector3(1.33,0,-6.14),EX*5.94,Vector3(-1.32,0,1.66),.41)
 _shadow(Vector3(7.25,0,-1.69),EZ*4.41,Vector3(-1.3,0,1.69),.41)
 _flush()
 _base=Vector3.ZERO

func _barrel(p:Vector3,tint:Color):
 _wall(p+UP*.51,Vector3(.68,1.03,.68))
 for i in 10:
  var a:=EX.rotated(UP,TAU*i/10.)
  var b:=EX.rotated(UP,TAU*(i+1)/10.)
  var c:=tint.darkened(.29+.29*(a.x*.64-a.z*.76))
  var z:=p+UP*1.04
  _face(p+a*.355,p+b*.355,z+b*.355,z+a*.355,c)
  _face(z+a*.355,z+b*.355,z+b*.001,z+a*.001,tint)
  for y in [.18,.77,.992]:
   var q:=p+UP*float(y)
   _face(q+a*.37,q+b*.37,q+b*.37+UP*.049,q+a*.37+UP*.049,c.darkened(.35))
 _shadow(p+Vector3(.26,0,-.37),Vector3(.38,0,.24),Vector3(.4,0,-.59),.62)

func _fence(a:Vector3,b:Vector3,color:Color):
 var d:=b-a
 var side:=d.normalized()
 var n:=int(ceil(d.length()/2.25))
 var middle:=(a+b)*.5
 var ext:=d.abs()
 for i in n+1:
  var p:=a+d*float(i)/n
  _box(p+UP*.637,Vector3(.155,1.27,.155),color)
  _shadow(p+Vector3(.31,0.,-.48),Vector3(.08,0.,.04),Vector3(.32,0.,-.48),.43)
  _box(p+UP*1.295,Vector3(.183,.066,.183),TRIM)
 for j in 2:
  var c:=middle+UP*(.4+j*.584)
  _box(c,ext+Vector3(.11,.165,.11),color.darkened(.14),1)
  _shadow(c*Vector3(1,0,1)+Vector3(.56,0,-.83)*c.y,side*d.length()*.5,Vector3(.056,0,-.083),.46)
 _wall(middle+UP*.612,ext+Vector3(.162,1.24,.162))

func _flowers(p:Vector3,wide:=1.52):
 _box(p+UP*.15,Vector3(wide*2.,.34,1.04),WOOD,1,true)
 _box(p+UP*.326,Vector3(wide*2.-.1,.07,.94),DARK)
 for i in int(13*wide):
  var loc:=p+Vector3(_rng.randf_range(-wide,wide),.35,_rng.randf_range(-.41,.41))
  var flower:Color=[Color("f7c343"),Color("ea503a"),Color("f6e5c4"),Color("fca34d")][_rng.randi()%4]
  var size:=_rng.randf_range(.28,.65)
  for k in 3:
   var a:=EX.rotated(UP,k*2.08+size*10.)
   var left:=.097*a.cross(UP)
   var e:=loc+a*.26+UP*(size*.7)
   var leaf:=Color("598323").lerp(Color("aec041"),_rng.randf())
   _face(loc-left,loc+left,e+left*.16,e-left*.16,leaf)
  var bud:=loc+UP*size
  _plank(loc+UP*size*.5,EX*.009,UP*size*.5,Color("597043"))
  for axis in [EX,EZ]:
   var out:Vector3=axis*.093
   _face(bud-out*.3-UP*.078,bud+out*.3-UP*.078,bud+out+UP*.037,bud-out+UP*.037,flower)
   _c[-4]=flower.darkened(.46)
   _c[-3]=flower.darkened(.46)
  _plank(bud+UP*.038,EX*.041,EZ*.041,Color("f1b643"))

func _seat(i:int):
 var center:=houses[i]
 routes.append(PackedVector3Array([center+Vector3(-2.44,0,-2.81),center+Vector3(-2.17,0,-.31)]))

func _orchard(forest):
 var trees:Array[Vector3]=[]
 for j in 8:
  if j==4:
   for i in [0,3]:_seat(i)
  var x:float=[26.65,38.,26.7,37.9,92.45,166.,214.6,287.7][j]
  var z:float=[-18.,-34.,-55.,-67.,-5.,-21.,-43.,-68.][j]
  var side:=1. if j%2==0 else -1.
  var tree:=Vector3(x,0,z)
  trees.append(tree)
  var hide_at:=tree+Vector3(side*.71,0,-.85)
  var start:=tree+Vector3(side*2.48,0,3.8)
  var stop:=tree+Vector3(side*3.85,0,1.36)
  var end:=tree+Vector3(side*3.42,0,-5.7)
  routes.append(PackedVector3Array([hide_at,start,stop,end]))
 for i in [10,28]:_seat(i)
 for t in [Vector2(104.1,-20.),Vector2(92.42,-39.),Vector2(104.2,-61.)]:
  trees.append(Vector3(t.x,0,t.y))
 for axis in EAST_STREETS:
  for row in 4:
   var z:=-2.-row*23.
   var side:=1. if row%2==0 else -1.
   trees.append(Vector3(axis+22.*side,0,z+3.))
   trees.append(Vector3(axis-23.*side,0,z-2.))
   if (axis==160. and row==1) or (axis==220. and row==2) or (axis==282. and row==3):continue
   trees.append(Vector3(axis+5.7*side,0,z-3.))
 for row in 5:
  for col in 2:
   trees.append(Vector3(185.+col*9.,0.,-41.-row*8.))
 for t in [Vector2(9.7,-3.),Vector2(56.,-7.),Vector2(56.,-65.),Vector2(75.,-9.),Vector2(76.,-22.),Vector2(75.,-45.),Vector2(75.,-60.),Vector2(120.,-5.),Vector2(119.,-23.),Vector2(119.,-42.),Vector2(120.,-63.),Vector2(92.,-27.),Vector2(104.,-45.)]:
  trees.append(Vector3(t.x,0,t.y))
 for i in 4:
  trees.append(Vector3(11,0,-14.-i*20.))
  trees.append(Vector3(54,0,-20.-i*19.))
 for i in 3:
  trees.append(Vector3(15,0,-10.-i*25.))
  trees.append(Vector3(50,0,-11.-i*25.))
 var group:=MultiMeshInstance3D.new()
 var mm:=MultiMesh.new()
 mm.mesh=forest.orchard_mesh(1)
 mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.instance_count=trees.size()
 for i in trees.size():
  var p:=trees[i]
  var size:=_rng.randf_range(.9,1.17)
  mm.set_instance_transform(i,Transform3D(Basis(UP,_rng.randf()*TAU).scaled(Vector3.ONE*size),p))
  _wall(p+UP*1.79,Vector3(.44,3.6,.44))
  _wall(p+UP*5.83*size,Vector3(2.71,5.,2.71)*size)
 group.multimesh=mm
 group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(group)

func _border(p:Vector3):
 var q:=p+UP*.04
 for j in 10:
  var a:=TAU*j*.1
  var b:=a+TAU*.1
  _shadows.append_array([q,q+Vector3(cos(a)*1.44,0,sin(a)*.67),q+Vector3(cos(b)*1.44,0,sin(b)*.67)])
  _alpha.append_array([Color(SHADOW,.59),Color(SHADOW,0.),Color(SHADOW,0.)])
 for i in 17:
  var root:=p+Vector3(_rng.randf_range(-.96,.96),.01,_rng.randf_range(-.47,.47))
  var h:=_rng.randf_range(.15,.55)
  var c:=Color("566626").lerp(Color("acaa43"),_rng.randf())
  for j in 4:
   var a:=EX.rotated(UP,j*1.57+h*15.)
   var left:=.041*a.cross(UP)
   var e:=root+a*.26+UP*h
   _face(root-left,root+left,e+left*.012,e-left*.012,c)
   _c[-4]=c.darkened(.5)
   _c[-3]=c.darkened(.5)
 for j in 4:
  var stone:=p+Vector3(_rng.randf_range(-.92,.92),.06,_rng.randf_range(-.37,.37))
  var r:=_rng.randf_range(.046,.133)
  for step in 5:
   var a:=EX.rotated(UP,TAU*step*.2)*r*1.14
   var b:=EX.rotated(UP,TAU*(step+1)*.2)*r*1.14
   var u:=stone+UP*r*.61
   _face(stone+a-UP*.08,stone+b-UP*.08,u+b*.47,u+a*.47,Color("9b9278").darkened((1.-a.z/r)*.23))
   _face(u+a*.47,u+b*.47,u+UP*r*.33+b*.01,u+UP*r*.33+a*.01,Color("b1aa8d"))

func _yards():
 for id in houses.size():
  var p:=houses[id]
  var side:float=1. if id%2==0 else -1.
  var c:Color=[Color("a59876"),Color("825a3c"),Color("876f54"),Color("6c7061"),Color("68483a")][id%5]
  for s in [-1.,1.]:
   var x:=float(s)
   var rail:=p+Vector3(x*4.065,0,6.6)
   _fence(p+Vector3(x*1.76,0,6.6),p+Vector3(x*6.37,0,6.6),c)
   if id%4==0:
    for k in 18:
     var board:=rail+Vector3((k-8.5)*.24,.596,.116)
     var level:=float((k+4)%9-4)
     var h:=.503+.007*level*level
     _plank(board,EX*.096,UP*h,c.darkened(.05*float(k%3)))
     _face(board-EX*.096+UP*h,board+EX*.096+UP*h,board+EX*.01+UP*(h+.092),board-EX*.01+UP*(h+.092),c)
  _fence(p+Vector3(-6.37*side,0,6.6),p+Vector3(-6.37*side,0,-6.7),c)
  _barrel(p+Vector3(-4.83,0,5.66),Color("68796d"))
  _barrel(p+Vector3(-4.04,0,5.13),Color("904e33"))
  _flowers(p+Vector3(3.43,0,5.38))
  _border(p+Vector3(-4.4,0.,6.85))
  _border(p+Vector3(4.7,0.,6.94))
  _border(p+Vector3(6.7*side,0.,-2.85))
  _border(p+Vector3(6.1*side,0.,1.02))
  if id%3==2:
   _log_stack(p+Vector3(-3.85*side,0.,-5.64))
  elif id%3==0:
   _kitchen_garden(p+Vector3(3.82*side,0.,-6.64))
  if id%4==3:_flush(168.)
 for m in 21:
  var z:=-7.-float(m)*3.42
  if absf(fposmod(z+28.5,25.)-12.5)<2.:continue
  for x in [28.38,35.62]:
   if _rng.randf()<.18:continue
   _border(Vector3(x+_rng.randf_range(-.46,.46),0,z+_rng.randf_range(-1.29,1.29)))
 for m in 17:
  var z:=-2.-float(m)*3.42
  for x in [94.45,101.45]:
   if _rng.randf()<.33:continue
   _border(Vector3(x+_rng.randf_range(-.41,.41),0,z+_rng.randf_range(-.8,.8)))
 _entry()
 _tower(Vector3(56.75,0.,-45.5))
 _flush()

func setup(forest):
 if _made:return
 _made=true
 add_child(damage)
 _rng.seed=74503
 for id in 6:
  _house(id,Vector3(19. if id%2==0 else 46.,0.,-24.-floori(id*.5)*25.))
 # Старый квартал. Вторая улица за грунтовкой.
 _house(6,Vector3(19,0,-2))
 _house(7,Vector3(46,0,-2))
 for k in 8:
  _house(8+k,Vector3(84. if k%2==0 else 111.,0.,[-2.,-24.,-45.,-61.5][k/2]))
 # Три жилые улицы с небольшим сдвигом дворов в каждом ряду.
 for block_id in EAST_STREETS.size():
  var street:float=EAST_STREETS[block_id]
  for row in 4:
   for side in [-1,1]:
    var x:=street+float(side)*(13.5+_rng.randf_range(-.37,1.3))
    var z:=-1.-23.*row+_rng.randf_range(-1.4,1.2)
    _house(houses.size(),Vector3(x,0,z))
 _yards()
 _orchard(forest)
 _square()

func _log_stack(p:Vector3):
 _wall(p+UP*.57,Vector3(3.14,1.14,1.25))
 _shadow(p,EX*1.77,EZ*.87)
 for n in 4:
  for i in 8-n:
   var a:=p+Vector3((i+.5*n-3.5)*.352,.166+n*.293,0.)
   var h:=.52+_rng.randf()*.131
   var bark:=WOOD.darkened(.21+_rng.randf()*.24)
   for j in 6:
    var r:=EX.rotated(EZ,TAU*j/6.)*.177
    var e:=EX.rotated(EZ,TAU*(j+1)/6.)*.177
    _face(a+r-EZ*h,a+r+EZ*h,a+e+EZ*h,a+e-EZ*h,bark)
    for k in [-1,1]:
     var end:=a+EZ*h*float(k)
     _face(end+r,end+e,end+e*.02,end+r*.02,Color("d4a671").darkened(_rng.randf()*.20))

func _kitchen_garden(p:Vector3):
 _box(p+UP*.07,Vector3(2.84,.15,3.54),DARK,3,true)
 for q in 4:
  for t in 6:
   var at:=p+Vector3(-1.04+q*.69,.13,-1.45+t*.57)
   var shade:=Color("769548").lerp(Color("aec760"),_rng.randf())
   for j in 7:
    var d:=EX.rotated(UP,TAU*j/7.+.4*float(q))
    var c:=at+d*.18+UP*(.26+_rng.randf()*.15)
    var perp:=d.cross(UP)*.145
    _face(at-perp*.41,at+perp*.41,c+perp,c-perp,shade.darkened(.31*_rng.randf()))

func _tower(p:Vector3):
 # Водонапорная башня у дороги видна из обоих кварталов.
 _wall(p+UP*7.,Vector3(2.82,14.,2.82))
 _wall(p+UP*12.,Vector3(5.1,4.52,5.1))
 _shadow(p+Vector3(3.6,0,-5.2),Vector3(1.81,0,1.12),Vector3(-3.8,0,5.64),.33)
 for i in 14:
  var r:=EX.rotated(UP,TAU*i/14.)
  var t:=EX.rotated(UP,TAU*(i+1)/14.)
  var l:=.31+.24*(r.x-r.z)*.65
  for s in [[0.,1.43,9.23,1.43,Color("b7805d"),3],[9.23,1.43,10.5,2.52,Color("686660"),0],[10.5,2.52,13.8,2.52,Color("95baba"),0],[10.7,2.56,10.93,2.56,TRIM,0],[12.85,2.56,13.25,2.56,TRIM,0],[13.8,2.64,15.2,.11,Color("694c3b"),4]]:
   var a:=p+UP*float(s[0])
   var b:=p+UP*float(s[2])
   _face(a+r*float(s[1]),a+t*float(s[1]),b+t*float(s[3]),b+r*float(s[3]),s[4].darkened(l),s[5])

func _lamp(p:Vector3):
 _contact(p,EX*.149,EZ*.149,.75)
 _box(p+UP*2.85,Vector3(.171,5.7,.171),WOOD,0,true)
 _box(p+UP*.72,Vector3(.275,1.45,.275),Color("918c7e"))
 for h in [1.25,4.99,5.51]:
  _box(p+UP*float(h),Vector3(.292,.092,.292) if h<2. else Vector3(.199,.091,.199),BLACK)
 _plank(p+Vector3(.404,5.088,0.),Vector3(.395,.36,.0),Vector3(-.033,.033,.0),BLACK)
 _box(p+Vector3(.51,5.46,0.),Vector3(1.43,.107,.099),BLACK)
 _box(p+Vector3(1.10,5.34,0),Vector3(.68,.21,.42),Color("777468"))
 _box(p+Vector3(1.10,5.22,0),Vector3(.59,.075,.36),TRIM)
 _shadow(p+Vector3(1.66,0,-2.61),Vector3(.11,0.,.04),Vector3(-1.66,0.,2.61),.38)
 _wall(p+Vector3(.51,5.39,0.),Vector3(1.56,.32,.44))

func _entry():
 for lane in [32.,98.]+EAST_STREETS:
  for n in 4:
   _lamp(Vector3(lane-(6.65 if lane>40. else 4.45),0.,3.55-n*(23. if lane>124. else 21.)))
 var p:=Vector3(36.28,0.,1.62)
 var sign_p:=p+UP*1.84
 _wall(sign_p,Vector3(3.55,1.01,.22))
 _box(sign_p,Vector3(3.55,1.01,.13),BLACK)
 _plank(sign_p+EZ*.071,EX*1.72,UP*.45,Color("fcf6e8"))
 for side in [-1.,1.]:
  var pos:=p+EX*float(side)*1.13
  _box(pos+UP*.74,Vector3(.105,1.52,.105),Color("847e74"),0,true)
  _contact(pos,EX*.09,EZ*.09,.77)
  _shadow(pos+Vector3(.33,0.,-.50),EX*.082,Vector3(.34,0.,-.52),.47)
  _box(pos+UP*.59,Vector3(.153,1.19,.153),TRIM)
  _box(pos+UP*.26,Vector3(.16,.54,.16),BLACK)
 _shadow(p+Vector3(1.03,0.,-1.6),EX*1.78,Vector3(-.27,0.,.45),.60)
 # Посёлок Лесное. Буквы собраны в тот же меш, без дополнительных текстур.
 var glyphs:=["011101101101101","111100110100111","111100100100111","101101111101101","111101101101111","111100110100111"]
 var letter:=sign_p+Vector3(-1.30,0.,.079)
 _plank(letter-EX*.087,EX*.061,Vector3(.069,.329,0.),BLACK)
 _plank(letter+EX*.132,EX*.066,UP*.329,BLACK)
 _plank(letter+UP*.267,EX*.103,UP*.062,BLACK)
 for k in range(1,glyphs.size()):
  for j in 15:
   if glyphs[k][j]=="1":
    var at:=sign_p+Vector3((k*4+j%3-11)*.13,(2-j/3)*.131,.079)
    _plank(at,EX*.066,UP*.066,BLACK)

# Торговые ряды у сада и мельница на краю площади.
func _square():
 for side in [-1,1]:
  for i in 2:
   var p:=Vector3(186.+8.*i,0,-22.+float(side)*3.35)
   var shade:=Color("ad4733") if i==0 else Color("367576")
   _box(p+UP*.45,Vector3(4.,.9,1.58),WOOD,1,true)
   _box(p+UP*.92,Vector3(4.28,.16,1.77),TRIM,1)
   _shadow(p+Vector3(.34,0,-.8),EX*2.7,EZ*1.72,.44)
   for sx in [-2.,2.]:
    _box(p+EX*float(sx)+UP*1.28,Vector3(.12,2.56,.12),DARK,1,true)
   for j in 9:
    var cloth:=TRIM if j%2==1 else shade
    var c:=p+EX*(j-4)*.52+UP*2.78
    for s in [-1.,1.]:
     var end:=EZ*float(s)*1.32-UP*.54
     _plank(c+end*.5,EX*.26,end*.5,cloth)
     _plank(c+end-UP*.095,EX*.26,UP*.1,cloth.darkened(.24))
    _box(p+UP*1.1+EX*(j-4)*.436,Vector3(.39,.21,1.18),DARK,1)
    _box(p+UP*1.23+EX*(j-4)*.436,Vector3(.31,.12,1.04),[Color("ae532e"),Color("d4a449"),Color("819044")][j%3])
   _wall(p+UP*2.53,Vector3(4.68,.54,2.64))
 _flush()
 var mill:=Vector3(251.,0,-47.)
 _shadow(mill+Vector3(3.1,0,-4.43),Vector3(2.6,0,1.81),Vector3(3.8,0,-5.61),.38)
 for tier in [[0.,3.34,2.,3.,BRICK,3],[2.,3.,9.,2.,Color("b8895f"),1],[9.,2.5,11.8,.07,Color("713a2a"),2]]:
  var floor_pos:=mill+UP*float(tier[0])
  var ceiling:=mill+UP*float(tier[2])
  _wall((floor_pos+ceiling)*.5,Vector3(tier[1]*1.86,tier[2]-tier[0],tier[1]*1.86))
  for j in 10:
   var a:=EZ.rotated(UP,(j-.5)*TAU*.1)
   var b:=EZ.rotated(UP,(j+.5)*TAU*.1)
   _face(floor_pos+a*tier[1],floor_pos+b*tier[1],ceiling+b*tier[3],ceiling+a*tier[3],tier[4].darkened(.29+.21*(a.x-a.z)),tier[5])
 _box(mill+Vector3(0,1.27,3.04),Vector3(1.75,2.58,.37),DARK,1)
 _box(mill+Vector3(0,2.59,3.04),Vector3(2.01,.22,.52),TRIM)
 var hub:=mill+Vector3(0,8.35,3.54)
 _box(hub-EZ*.71,Vector3(.71,.71,2.1),DARK,1,true)
 _box(hub+EZ*.35,Vector3(.54,.54,.27),TRIM)
 for j in 4:
  var arm:=UP.rotated(EZ,PI*.21+PI*.5*j)
  var span:=arm.cross(EZ)
  _plank(hub+arm*3.86,arm*3.86,span*.16,DARK,1)
  _plank(hub+arm*4.63+span*.85,arm*3.,span*.69,Color("f6dc98"))
  for k in 9:
   var point:=hub+arm*(1.73+.73*k)+span*.86
   _plank(point+EZ*.02,arm*.06,span*.8,WOOD)
   _wall(point,arm.abs()*.76+span.abs()*1.64+EZ*.16)
 _flush()
