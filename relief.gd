extends MeshInstance3D
## Единое поле высот для изображения, логики и GodotPhysics.
const SAMPLES:Image=preload("res://assets/pad/valley.res")
const SIDE:=2049
const STEP:=4.
const ORIGIN:=1024.
var texture:ImageTexture
var heights:PackedFloat32Array
var _center:=Vector2i(-2000,-2000)

func setup(material:ShaderMaterial):
 texture=ImageTexture.create_from_image(SAMPLES)
 var floats:Image=SAMPLES.duplicate()
 floats.convert(Image.FORMAT_RF)
 heights=floats.get_data().to_float32_array()
 var field:=HeightMapShape3D.new()
 field.map_width=SIDE
 field.map_depth=SIDE
 field.map_data=heights
 var body:=StaticBody3D.new()
 var shape:=CollisionShape3D.new()
 shape.shape=field
 shape.scale=Vector3.ONE*STEP
 body.add_child(shape)
 # Коллайдер неподвижен. По карте перемещается только сетка отображения.
 get_parent().add_child(body)
 material.set_shader_parameter("elevation",texture)
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 if DisplayServer.get_name()!="headless":
  mesh=_rings()
  material_override=material
  custom_aabb=AABB(Vector3(-10800.,-96.,-10800.),Vector3(21600.,210.,21600.))

func height(at:Vector3)->float:
 var x:=clampf(at.x/STEP+ORIGIN,0.,SIDE-1.)
 var z:=clampf(at.z/STEP+ORIGIN,0.,SIDE-1.)
 var ix:=mini(int(x),SIDE-2)
 var iz:=mini(int(z),SIDE-2)
 var i:=iz*SIDE+ix
 x-=ix
 z-=iz
 # Те же два треугольника, что у HeightMapShape3D. Билинейная фильтрация
 # на крутых участках дала бы заметный зазор между ногами и землёй.
 if x+z<=1.:
  return STEP*(heights[i]*(1.-x-z)+heights[i+1]*x+heights[i+SIDE]*z)
 return STEP*(heights[i+SIDE+1]*(x+z-1.)+heights[i+1]*(1.-z)+heights[i+SIDE]*(1.-x))

func follow(p:Vector3):
 var center:=Vector2i(roundi(p.x/32.),roundi(p.z/32.))
 if center==_center:return
 _center=center
 position=Vector3(center.x*32.,0.,center.y*32.)

# Четыре кольца с шагами 4, 8, 16, 32 м. Для стыка двух уровней
# сводим нечётные вершины внешнего края к соседней чётной вершине.
# Последняя полоса уходит в дальнюю дымку. Высоты выбирает GPU.
func _rings()->ArrayMesh:
 const R:=48
 const W:=R*2+1
 var points:=PackedVector3Array()
 var idx:=PackedInt32Array()
 for level in 5:
  var offset:=points.size()
  var width:=STEP*(1<<level)
  for z in range(-R,R+1):
   for x in range(-R,R+1):
    var px:=x+(x&1) if abs(z)==R else x
    var pz:=z-(z&1) if abs(x)==R else z
    var p:=Vector3(px*width,0.,pz*width)
    if level==4 and maxi(absi(x),absi(z))>R/2:
     p*=1.+5.75*float(maxi(absi(x),absi(z))-R/2)/R
    points.append(p)
    if x==R or z==R:continue
    if level>0 and x>=-R/2 and x<R/2 and z>=-R/2 and z<R/2:continue
    var i:=offset+(x+R)+W*(z+R)
    idx.append_array([i,i+1,i+W,i+W+1,i+W,i+1])
 var arrays:=[]
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX]=points
 arrays[Mesh.ARRAY_INDEX]=idx
 var m:=ArrayMesh.new()
 m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 return m
