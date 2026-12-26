extends Node3D
## Два места для техники. В свободном полёте обе дороги активны.
const Vehicle=preload("res://vehicle.gd")
const NAMES=["Грузовик","Броневик","БТР"]
const CRUISE:=60./3.6
const MAX_SPEED:=120./3.6
const ACCELERATION:=(MAX_SPEED-CRUISE)/6.
const REACTION_RADIUS:=15.
var forest
var cars:Array[Node3D]=[]
var type_id:Array[int]=[]
var speed:Array[float]=[]
var route:Array[int]=[]
var travel:Array[float]=[]
var burnt:Array[bool]=[]
var generation:Array[int]=[]
var motors:Array[AudioStreamPlayer]=[]
var objective:=0
var alerted:Array[bool]=[]
var _serial:=0
var _leg:=0
var _preferred:=0

func _ready():
 var stream:=preload("res://assets/audio/engine.ogg").duplicate() as AudioStreamOggVorbis
 stream.loop=true
 for n in 2:
  var sound:=AudioStreamPlayer.new()
  add_child(sound)
  sound.stream=stream
  sound.volume_linear=0.
  motors.append(sound)

func clear():
 for node in cars:
  node.visible=false
  node.queue_free()
 for sound in motors:
  sound.stop()
  sound.volume_linear=0.
 cars.clear()
 type_id.clear()
 speed.clear()
 travel.clear()
 route.clear()
 burnt.clear()
 generation.clear()
 alerted.clear()
 _leg=0
 _preferred=0

func scenario(index:int):
 clear()
 objective=index
 match index:
  -1:
   _spawn(0,0,-55.)
   _spawn(1,1,-95.)
  0:_spawn(0,0,-49.)
  1:_spawn(1,1,2.)
  2:_spawn(2,2,-110.)
  3:
   _spawn(2,0,26.)
   _spawn(0,0,-4.)

func _spawn(kind:int,road:int,z:float):
 var car:=Vehicle.new()
 add_child(car)
 car.setup(kind)
 cars.append(car)
 speed.append(0.)
 travel.append(0.)
 route.append(road)
 type_id.append(kind)
 burnt.append(false)
 generation.append(0)
 alerted.append(false)
 _reset_leg(cars.size()-1,z)

func _reset_leg(i:int,z:float,keep_speed:=false):
 # Каждой непрерывной траектории присваиваем уникальный номер для повтора.
 _serial+=1
 generation[i]=_serial
 if not keep_speed:
  alerted[i]=false
  speed[i]=0. if route[i]==2 else CRUISE
 travel[i]=0.
 motors[i].stop()
 motors[i].volume_linear=0.
 cars[i].visible=true
 _place(i,z)
 cars[i].animate(0.)
 cars[i].reset_physics_interpolation()

func replace_wreck(i:int):
 if objective!=-1 or i<0 or i>=cars.size() or not burnt[i]:return
 # Между вылетами меняем участок и оставляем по машине на каждой дороге.
 _leg+=1
 _preferred=i
 var other:=1-i
 type_id[i]=(type_id[i]+1)%NAMES.size()
 cars[i].setup(type_id[i])
 burnt[i]=false
 route[i]=1-route[i]
 route[other]=1-route[i]
 var next_z:=cars[i].position.z-135.-float((_leg*61)%140)
 if next_z< -3440.:next_z=3250.
 _reset_leg(i,next_z)
 _reset_leg(other,next_z-42.-float((_leg*23)%65),true)

func _place(i:int,z:float):
 var car=cars[i]
 var x:float
 var dx:float
 if route[i]==0:
  x=forest.road_x(z)+1.85
  dx=forest.road_x(z+1.)-forest.road_x(z-1.)
  if objective==3 and cars.size()==2:
   # В колонне задняя машина переходит в левый ряд при обгоне.
   var other=cars[1-i]
   var pass_left:bool=i==0
   if burnt[1-i]:pass_left=other.position.x>=forest.road_x(other.position.z)
   if pass_left:x-=3.7*(1.-smoothstep(10.,27.,absf(other.position.z-z)))
 elif route[i]==1:
  x=forest.dirt_x(z)
  dx=forest.dirt_x(z+1.)-forest.dirt_x(z-1.)
 else:
  car.position=forest.bunker_position()+Vector3(-1,0,9.)
  car.rotation.y=-.58
  return
 car.position=Vector3(x,0,z)
 car.rotation.y=atan2(dx,2.)

func drive(delta:float,player:Vector3):
 if delta<=0. or absf(player.x)>4000. or absf(player.z)>4000.:return
 for i in cars.size():
  if burnt[i] or route[i]==2:continue
  var car:=cars[i]
  var gap:=player-car.position
  # Задняя полусфера привязана к повороту машины на дороге.
  if gap.dot(car.basis.z)>0. and gap.length_squared()<=REACTION_RADIUS*REACTION_RADIUS+.008:
   alerted[i]=true
  var before:=speed[i]
  speed[i]=move_toward(before,MAX_SPEED,ACCELERATION*delta) if alerted[i] else CRUISE
  var step:=delta*(before+speed[i])*.5
  var z:=car.position.z-step*cos(car.rotation.y)
  if objective==-1 and (z< -3980. or gap.z>430. or gap.z< -260.):
   # За пределами видимости возвращаем машину на свой маршрут около игрока.
   var offset:=125.+i*52.
   var start:=player.z+(offset if gap.z>0. else -offset)
   _reset_leg(i,clampf(start,-3820.,3920.),true)
   continue
  travel[i]+=step
  _place(i,z)
  car.animate(travel[i])

func sound(dt:float,running:bool,p:Vector3,volume:float):
 for i in motors.size():
  var gain:=0.
  var motor=motors[i]
  if running and i<cars.size() and cars[i].visible and not burnt[i] and speed[i]>0.:
   var d:=cars[i].position.distance_to(p)
   var power:=clampf((speed[i]-CRUISE)/(MAX_SPEED-CRUISE),0.,1.)
   motor.pitch_scale=[.88,1.07,.79][type_id[i]]+.37*power
   gain=volume*(.43+.09*power)*(1.-smoothstep(8.,85.,d))
  motor.volume_linear=lerpf(motor.volume_linear,gain,1.-exp(-dt*12.))
  if gain>0. and not motor.playing:motor.play()
  if gain<=0. and motor.playing and motor.volume_linear<.001:motor.stop()

func contact(a:Vector3,b:Vector3) -> int:
 # Отрезок между кадрами не даёт проскочить через машину при низком FPS.
 for i in cars.size():
  var car=cars[i]
  var box:Vector3=car.bounds
  var local:=AABB(Vector3(-box.x*.5,0,-box.z*.5),box).grow(.24)
  var start:=car.to_local(a)
  var finish:=car.to_local(b)
  if local.has_point(finish) or local.intersects_segment(start,finish)!=null:return i
 return -1

func wreck(i:int):
 burnt[i]=true
 speed[i]=0.
 cars[i].destroy()
 motors[i].stop()

func next_live()->int:
 if objective==-1 and _preferred<burnt.size() and not burnt[_preferred]:return _preferred
 return burnt.find(false)

func remaining()->int:
 return burnt.count(false)
