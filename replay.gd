extends Node3D
## Кольцевой буфер на 5 секунд. Запись по физическим тактам и плавное
## воспроизведение с частотой экрана. Видеофайлы на телефоне не создаются.
const SECONDS:=5.
var capacity:int
var hz:float
var head:=0
var count:=0
var pilot:Array[Transform3D]=[]
var controls:=PackedVector2Array()
var vehicles:Array[Transform3D]=[]
var odometer:=PackedFloat32Array()
var rates:=PackedFloat32Array()
var serials:=PackedInt64Array()
var elapsed:=0.
var duration:=0.
var throttle:=0.
var airspeed:=0.
var car_speed:=0.
var camera:Camera3D
var heading:=Vector3.FORWARD
var focus:=Vector3.ZERO
var offset:=Vector3.ZERO
var subject:Node3D
var rotors:Array[Node3D]=[]
var traffic
var target:int
var cam_end:=Transform3D.IDENTITY
var end_fov:=0.
var active:=false

func _ready():
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 hz=Engine.physics_ticks_per_second
 capacity=roundi(hz*SECONDS)+1
 pilot.resize(capacity)
 controls.resize(capacity)
 vehicles.resize(capacity*2)
 serials.resize(capacity*2)
 odometer.resize(capacity*2)
 rates.resize(capacity*2)
 hide()

func clear():
 if active:restore()
 if subject!=null:
  subject.queue_free()
  subject=null
 rotors.clear()
 hide()
 duration=0.
 elapsed=0.
 head=0
 count=0

func capture(quad,fleet,speed_override:float=-1.):
 pilot[head]=quad.global_transform
 controls[head]=Vector2(quad.throttle,speed_override if speed_override>=0. else quad.linear_velocity.length())
 for i in fleet.cars.size():
  var k:int=head*2+i
  vehicles[k]=fleet.cars[i].transform
  odometer[k]=fleet.travel[i]
  rates[k]=fleet.speed[i]
  serials[k]=fleet.generation[i]
 head=(head+1)%capacity
 count=mini(count+1,capacity)

func start(fleet,index:int,eye:Camera3D,kvn:bool,source:Node3D):
 traffic=fleet
 target=index
 camera=eye
 for car in traffic.cars:
  car.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 # Копия именно той модели, что была выбрана перед стартом, включая отделку.
 subject=source.duplicate(0) as Node3D
 add_child(subject)
 subject.transform=Transform3D.IDENTITY
 subject.scale=Vector3.ONE*(1.12 if kvn else 1.2 if source.has_method("loadout") else 1.90)
 subject.visible=true
 for n in ["Prop_FL","Prop_FR","Prop_RL","Prop_RR","Prop_ML","Prop_MR"]:
  var prop:=subject.find_child(n,true,false) as Node3D
  if prop!=null:rotors.append(prop)
 show()
 active=true
 duration=(count-1)/hz
 elapsed=0.
 camera.make_current()
 seek(0.,0.)

func _pair(at:float)->int:
 return posmod(head-count+floori(at),capacity)

func seek(seconds:float,delta:float):
 elapsed=clampf(seconds,0.,duration)
 var frame:=minf(count-1,elapsed*hz)
 var a:=_pair(frame)
 var b:=(a+1)%capacity if frame<count-1 else a
 var t:=frame-floorf(frame)
 global_transform=pilot[a].interpolate_with(pilot[b],t)
 var sound:=controls[a].lerp(controls[b],t)
 throttle=sound.x
 airspeed=sound.y
 for i in traffic.cars.size():
  var first:int=a*2+i
  var second:int=b*2+i
  var car=traffic.cars[i]
  car.visible=serials[first]==traffic.generation[i]
  if not car.visible:continue
  if serials[first]!=serials[second]:second=first
  car.transform=vehicles[first].interpolate_with(vehicles[second],t)
  car.animate(lerpf(odometer[first],odometer[second],t))
  var velocity:=lerpf(rates[first],rates[second],t)
  traffic.speed[i]=velocity
  if i==target:car_speed=velocity
  car.set_dust(clampf(velocity/33.33,0.,1.)*(1. if traffic.route[i]==1 else .34))
 for j in rotors.size():
  rotors[j].rotate_y((1. if j in [0,3] else -1.)*delta*(24.+throttle*48.))
 var vehicle=traffic.cars[target]
 var dest:Vector3=vehicle.position+Vector3.UP*vehicle.bounds.y*.48
 var separation:=dest-global_position
 var dir:=Vector3(separation.x,0,separation.z)
 if dir.length_squared()<.25 or not vehicle.visible:
  dir=-vehicle.basis.z
 dir=dir.normalized()
 if delta==0.:
  heading=dir
 elif separation.length()>3.5:
  heading=heading.lerp(dir,1.-exp(-delta*5.)).normalized()
 var side:=heading.cross(Vector3.UP).normalized()
 var reveal:=smoothstep(0.,1.,1.-(duration-elapsed)/1.08)
 var phase:=elapsed*.86
 var trailing:Vector3=-heading*(2.38+.16*cos(phase))+side*(1.09+.25*sin(phase))+Vector3.UP*1.05
 var overhead:Vector3=-heading*5.+side*4.4+Vector3.UP*5.8
 offset=trailing.lerp(overhead,reveal)
 var aim:=global_position+separation.normalized()*1.74+Vector3.UP*.21
 focus=aim.lerp(global_position+separation.limit_length(5.8)*.46,reveal)
 if not vehicle.visible:focus=global_position+heading*1.25
 camera.position=global_position+offset
 camera.look_at(focus)
 camera.fov=53.-reveal*6.
 cam_end=camera.global_transform
 end_fov=camera.fov

func restore():
 if not active:return
 seek(duration,0.00001)
 for car in traffic.cars:
  car.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_INHERIT
  car.reset_physics_interpolation()
 active=false
 hide()

func after(seconds:float,at:Vector3):
 var t:=clampf(seconds/3.5,0.,1.)
 var travel:=1.-pow(1.-t,2.)
 var side:=heading.cross(Vector3.UP).normalized()
 var end:=at+Vector3.UP*17.+side*9.5+heading*2.
 camera.position=cam_end.origin.lerp(end,travel)
 camera.look_at(focus.lerp(at+Vector3.UP*1.4,travel))
 camera.fov=lerpf(end_fov,41.,smoothstep(.0,1.,t))
