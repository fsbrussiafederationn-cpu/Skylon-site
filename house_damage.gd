extends Node3D
## Данные хранятся на уровне дома до конца раунда. В общий материал
## неповреждённых домов никаких текстур или масок не добавляем.
const MAX_HOLES:=16
const Shards=preload("res://masonry.gd")
var surfaces:Array[ShaderMaterial]=[]
var cuts:Dictionary={}
var falling:Node3D
var normal:=Vector3.ZERO

func clear():
 for id in cuts:surfaces[id].set_shader_parameter("cut_count",0)
 cuts.clear()
 for child in get_children():
  child.queue_free()
 falling=null
 normal=Vector3.ZERO

func opened(id:int,p:Vector3)->bool:
 if not cuts.has(id):return false
 for c:Vector4 in cuts[id]:
  # Небольшой запас под неровные края и габариты дрона.
  var d:=Vector3(c.x,c.y,c.z)-p
  if d.length_squared()<pow(c.w-.17,2):return true
 return false

func strike(id:int,house:Vector3,p:Vector3,rise:float,hip:bool)->bool:
 var offset:=p-house
 var a:=offset.abs()
 var roof:=a.y>3.7
 normal=Vector3.UP
 var center:=offset
 if roof and a.y<3.37+rise+.45:
  # Подогнать центр к наклонному листу, а не к ступеням коллайдера.
  var edge:=a.z/4.52
  normal=Vector3(0,1,signf(offset.z)*rise/4.52).normalized()
  if hip and (a.x-2.935)/3.065>edge:
   edge=(a.x-2.935)/3.065
   normal=Vector3(signf(offset.x)*rise/3.065,1,0).normalized()
  var height:=3.37+rise*(1.-edge)
  if absf(offset.y-height)<.72:center.y=height-.07
 elif absf(a.z-4.)<.37:
  center.z=signf(offset.z)*4.
  normal=Vector3.BACK*signf(offset.z)*signf(a.z-4.)
 elif absf(a.x-5.4)<.37:
  center.x=signf(offset.x)*5.4
  normal=Vector3.RIGHT*signf(offset.x)*signf(a.x-5.4)
 elif offset.y>3.1:
  normal=Vector3.DOWN
 var marks:PackedVector4Array=cuts.get(id,PackedVector4Array())
 if marks.size()>=MAX_HOLES:return false
 var r:=1.15 if roof else 1.02
 marks.append(Vector4(center.x,center.y,center.z,r))
 cuts[id]=marks.duplicate()
 var count:=marks.size()
 marks.resize(MAX_HOLES)
 surfaces[id].set_shader_parameter("cuts",marks)
 surfaces[id].set_shader_parameter("cut_count",count)
 settle()
 falling=Shards.new()
 add_child(falling)
 falling.play(house+center,normal,roof)
 return true

func tick(dt:float):
 if is_instance_valid(falling):falling.tick(dt)

func settle():
 if is_instance_valid(falling):
  falling.settle()
  falling=null
