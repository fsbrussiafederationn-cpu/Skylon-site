extends MultiMeshInstance3D
## Одна отрисовка на осыпь. Физических тел для отдельных щепок нет.
const COUNT:=42
var _speed:=PackedVector3Array()
var _spin:=PackedVector3Array()
var _size:=PackedVector3Array()
var _angles:=PackedVector3Array()
var _pos:=PackedVector3Array()
var _age:=0.
var _rng:=RandomNumberGenerator.new()

func _fragment()->ArrayMesh:
 var st:=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var top:=[Vector3(-.44,.32,-.49),Vector3(.32,.33,-.43),Vector3(.5,.36,.4),Vector3(-.24,.5,.5)]
 var base:=[Vector3(-.5,-.4,-.33),Vector3(.44,-.38,-.5),Vector3(.39,-.44,.3),Vector3(-.46,-.37,.38)]
 var faces:=[top,base]
 for n in 4:faces.append([top[n],base[n],base[(n+1)%4],top[(n+1)%4]])
 for i in faces.size():
  st.set_color(Color.WHITE.darkened([.0,.48,.41,.13,.32,.56][i]))
  for k in [0,1,2,0,2,3]:st.add_vertex(faces[i][k])
 var m:=StandardMaterial3D.new()
 m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 m.vertex_color_use_as_albedo=true
 m.vertex_color_is_srgb=true
 m.cull_mode=BaseMaterial3D.CULL_DISABLED
 st.set_material(m)
 return st.commit()

func play(point:Vector3,side:Vector3,roof:bool):
 _rng.seed=hash(point)
 cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 visibility_range_end=90.
 multimesh=MultiMesh.new()
 multimesh.transform_format=MultiMesh.TRANSFORM_3D
 multimesh.use_colors=true
 multimesh.mesh=_fragment()
 multimesh.instance_count=COUNT
 var tones:=["ae724b","735c49","4b3828","433c35","886040","c8a47a","e2cab0"]
 if roof:tones=["7c3d2c","97563e","592e24","6c4536","664e3e","433c35"]
 for i in COUNT:
  var dir:=Vector3(_rng.randf_range(-1,1),_rng.randf_range(.15,1.),_rng.randf_range(-1,1))
  _pos.append(point+dir*.47)
  _speed.append((dir+side*_rng.randf_range(.25,1.15))*_rng.randf_range(1.05,3.8))
  _spin.append(Vector3(_rng.randf_range(-7,7),_rng.randf_range(-8,8),_rng.randf_range(-9,9)))
  _angles.append(dir*PI)
  var w:=_rng.randf_range(.06,.32)
  _size.append(Vector3(w*2.35,w*.32,w*.48) if i%6==0 else Vector3(w,w*.6,w*.95))
  multimesh.set_instance_color(i,Color(tones[_rng.randi()%tones.size()]))
 tick(0.)

func tick(delta:float):
 if _age>2.65:return
 _age+=delta
 for i in COUNT:
  var v:=_speed[i]
  var p:=_pos[i]
  var floor_y:=.091+_size[i].y*.42
  if p.y<=floor_y and v==Vector3.ZERO:continue
  v.y-=12.5*delta
  p+=v*delta
  var rot:=_angles[i]+_spin[i]*delta
  if p.y<=floor_y:
   p.y=floor_y
   if v.y< -2.6:
    v*=Vector3(.52,-.19,.52)
   else:
    v=Vector3.ZERO
    rot=Vector3(.07*sin(i),rot.y,.12*cos(i))
  _pos[i]=p
  _speed[i]=v
  _angles[i]=rot
  multimesh.set_instance_transform(i,Transform3D(Basis.from_euler(rot).scaled_local(_size[i]),p))

func settle():
 while _age<=2.65:tick(.05)
