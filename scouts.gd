extends Node3D
## «Поиск пехоты». Вылет с поиском персонажей камерой, визуальной
## проверкой стен, укрытиями, погоней и условным счётчиком повреждения.
const Actor=preload("res://scout_model.gd")
const HEARING:=500.
const ALERT:=30.
const SIGHT:=24.
const FOCUS_TIME:=.425
const UP:=Vector3.UP
const FORWARD:=Vector3.BACK
enum {PATROL,SIT,SEEK,HIDE,RUN,DOWN}
# Единая аркадная область попадания для трёх декоративных подвесок.
const HIT_RANGE:=5.
var down:Array[bool]=[]
var eliminated:=0
var just_hit:Array[int]=[]
var found:=0
var total:=0
var actors:Array[Node3D]=[]
var seen:Array[bool]=[]
var progress:=0.
var danger:=0.
var flash:=0.
var alerts:=0
var volume:=.75
var states:Array[int]=[]
var _village
var _forest
var _time:=0.
# Один граф на все одинаковые планы домов. Снаружи к нему присоединены
# дорожка во дворе, улица и задний двор. Все рёбра проверены на всей карте.
enum {HALL,FRONT,BACK,GATE,YARD,LANE,LEFT,RIGHT,WINDOW_L,WINDOW_R,SHELF,BENCH,PIER_L,PIER_R,STOVE,TABLE,REAR_L,REAR_R,START_L,START_R,CORNER_L,CORNER_R}
const SPOTS:=[
 Vector3.ZERO,Vector3(0,0,2.7),Vector3(0,0,-2.62),Vector3(0,0,5.6),
 Vector3(0,0,-5.24),Vector3(0,0,7.65),Vector3(-4.45,0,7.65),Vector3(4.45,0,7.65),
 Vector3(-1.72,0,2.95),Vector3(1.7,0,3.04),Vector3(-3.95,0,1.42),Vector3(-3.91,0,-2.51),
 Vector3(-1.73,0,-2.68),Vector3(1.69,0,-2.96),Vector3(3.24,0,-2.82),Vector3(4.54,0,2.53),
 Vector3(-1.57,0,-4.88),Vector3(1.57,0,-4.88),Vector3(-16.87,0,9.8),Vector3(10.13,0,9.8),
 Vector3(-16.87,0,7.65),Vector3(10.13,0,7.65)]
const LINKS:=[[HALL,FRONT],[HALL,BACK],[FRONT,GATE],[BACK,YARD],[GATE,LANE],[LANE,LEFT],[LANE,RIGHT],
 [FRONT,WINDOW_L],[FRONT,WINDOW_R],[HALL,SHELF],[HALL,BENCH],[BACK,PIER_L],[BACK,PIER_R],
 [PIER_R,STOVE],[WINDOW_R,TABLE],[YARD,REAR_L],[YARD,REAR_R],[LEFT,CORNER_L],[RIGHT,CORNER_R],[CORNER_L,START_L],[CORNER_R,START_R],
 [HALL,PIER_L],[HALL,PIER_R],[HALL,WINDOW_L],[HALL,WINDOW_R],[BENCH,PIER_L],[SHELF,BENCH]]
var _graph:=AStar3D.new()
var _rng:=RandomNumberGenerator.new()
var _homes:Array[Vector3]=[]
var _seated:Array[bool]=[]
var _node:Array[int]=[]
var _routes:Array[Array]=[]
var _recheck:Array[float]=[]
var _focus:Array[float]=[]
var _lines:Array[bool]=[]
var _next_scan:Array[float]=[]
var _next_shot:Array[float]=[]
var _first_heard:Array[float]=[]
var _noticed:Array[float]=[]
var _shot:AudioStreamPlayer
var _shot_index:=0
var _cooldown:=0.
var _effects:Array[Node3D]=[]
var _lives:Array[float]=[]
var _starts:Array[Vector3]=[]
var _ends:Array[Vector3]=[]
var _hot_time:=0.
var _last_pos:=Vector3.ZERO
var _move_speed:=0.

func setup(village,forest):
 _village=village
 _forest=forest
 if not actors.is_empty():
  reset()
  return
 var kit:=Actor.meshes()
 for path in village.routes:
  var actor:=Actor.new()
  actor.name="Scout_%d"%actors.size()
  add_child(actor)
  actor.assemble(kit)
  actors.append(actor)
  _seated.append(path.size()==2)
  _routes.append([])
 total=actors.size()
 for field:Array in [down,seen,states,_homes,_node,_recheck,_focus,_lines,_next_scan,_next_shot,_first_heard,_noticed]:field.resize(total)
 for id in SPOTS.size():_graph.add_point(id,SPOTS[id])
 for pair in LINKS:_graph.connect_points(pair[0],pair[1])
 _setup_effects()
 reset()

func _assign_homes():
 # В каждом из пяти кварталов есть жители. У каждого свой двор,
 # позиция выбирается один раз на раунд, а не при смене дрона.
 var blocks:=[range(2,8),range(8,16),range(16,24),range(24,32),range(32,40)]
 _homes[0]=_village.houses[_rng.randi_range(0,1)]
 for i in range(1,total):
  var pool:Array=blocks[(i-1)%blocks.size()]
  _homes[i]=_village.houses[pool.pop_at(_rng.randi_range(0,pool.size()-1))]

func reset(keep_progress:=false):
 _time=0.
 just_hit.clear()
 if not keep_progress:
  found=0
  eliminated=0
  down.fill(false)
  seen.fill(false)
  _assign_homes()
 danger=0.
 progress=0.
 flash=0.
 alerts=0
 _cooldown=0.
 _hot_time=0.
 _last_pos=Vector3.ZERO
 _move_speed=0.
 if _shot!=null:_shot.stop()
 for e in _effects:e.hide()
 _lives.fill(0.)
 for i in total:
  var a=actors[i]
  if down[i]:
   a.finish_fall()
   continue
  _focus[i]=0.
  _lines[i]=false
  _next_scan[i]=i*.017
  _next_shot[i]=0.
  _first_heard[i]=-1.
  _noticed[i]=0.
  _recheck[i]=0.
  if keep_progress:continue
  a.revive()
  var seat:=_seated[i]
  var spot:=_rng.randi_range(WINDOW_L,TABLE) if seat else _rng.randi_range(LEFT,RIGHT)
  if i==0:spot=START_R if _homes[i]==_village.houses[0] else START_L
  _node[i]=spot
  _routes[i].clear()
  a.position=_homes[i]+SPOTS[spot]
  a.floor_height=.073 if seat else 0.
  a.stride=i*2.7
  a.pose_time=1.2*i
  states[i]=SIT if seat else PATROL
  a.pose(0.,0.,1.29 if seat else 0.,_homes[i]-a.position,Vector3.ZERO)
  a.reset_physics_interpolation()
  a.visible=true

func _open_span(origin:Vector3,target:Vector3)->bool:
 # Двери и окна используют ту же геометрию, что и при полёте.
 var steps:=maxi(1,ceili(origin.distance_to(target)/.095))
 for n in range(1,steps):
  if _village.blocked(origin.lerp(target,float(n)/steps)):return false
 return true

func blast_at(point:Vector3,direct:=-1)->int:
 just_hit.clear()
 for i in total:
  if down[i]:continue
  var actor=actors[i]
  var feet:Vector3=actor.position
  var top:float=actor.pivot.position.y+.87
  var nearest:=feet+UP*clampf(point.y-feet.y,0.,top)
  if direct!=i:
   if point.distance_squared_to(nearest)>HIT_RANGE*HIT_RANGE:continue
   if not (_open_span(point,feet+UP*top*.62) or _open_span(point,feet+UP*top*.92)):continue
  just_hit.append(i)
  defeat(i,point)
 # Не оставляем застывшие в воздухе трассеры при переходе в камеру взрыва.
 for e in _effects:e.hide()
 _lives.fill(0.)
 _shot.stop()
 flash=0.
 alerts=0
 progress=0.
 return just_hit.size()

func defeat(i:int,point:Vector3):
 if down[i]:return
 down[i]=true
 eliminated+=1
 states[i]=DOWN
 _focus[i]=0.
 _lines[i]=false
 if not seen[i]:
  seen[i]=true
  found+=1
 actors[i].knock_down(actors[i].position-point)

func aftermath(dt:float):
 for i in just_hit:actors[i].fall_tick(dt)

func settle():
 for i in just_hit:actors[i].finish_fall()

func _setup_effects():
 _shot=AudioStreamPlayer.new()
 _shot.stream=_snap()
 _shot.max_polyphony=3
 add_child(_shot)
 var glow:=StandardMaterial3D.new()
 glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 glow.albedo_color=Color("ffb642")
 var core:=glow.duplicate() as StandardMaterial3D
 core.albedo_color=Color("fff1b1")
 var sphere:=SphereMesh.new()
 sphere.radius=.092
 sphere.height=.184
 sphere.radial_segments=7
 sphere.rings=3
 sphere.material=glow
 var beam:=CylinderMesh.new()
 beam.top_radius=.005
 beam.bottom_radius=.023
 beam.height=1.
 beam.material=core
 beam.radial_segments=5
 beam.rings=0
 for i in 4:
  var fx:=Node3D.new()
  fx.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
  add_child(fx)
  for mesh in [sphere,beam]:
   var part:=MeshInstance3D.new()
   part.mesh=mesh
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   fx.add_child(part)
  _effects.append(fx)
  _lives.append(0.)
  _starts.append(Vector3.ZERO)
  _ends.append(Vector3.ZERO)

func _snap()->AudioStreamWAV:
 # Короткий синтезированный игровой эффект с двумя затухающими отражениями.
 var rng:=RandomNumberGenerator.new()
 rng.seed=528876
 var rate:=22050
 var data:=PackedByteArray()
 var samples:=PackedFloat32Array()
 var low:=0.
 var length:=int(rate*.32)
 data.resize(length*2)
 samples.resize(length)
 for i in length:
  var noise:=rng.randf_range(-1.,1.)
  var t:=float(i)/rate
  low=lerpf(low,noise,.18)
  var value:=.76*noise*exp(-t*135.)+low*1.9*exp(-t*24.)+.54*sin(t*893.+2.5*sin(t*82.))*exp(-t*46.)
  samples[i]=value
  if i>1032:value+=samples[i-1032]*.24
  if i>2448:value+=samples[i-2448]*.13
  data.encode_s16(i*2,roundi(clampf(value,-1.,1.)*29500.))
 var wav:=AudioStreamWAV.new()
 wav.mix_rate=rate
 wav.format=AudioStreamWAV.FORMAT_16_BITS
 wav.data=data
 return wav

func _fire(i:int,player:Vector3):
 var p:Vector3=actors[i].emitter()
 var e:=_shot_index%_effects.size()
 _shot_index+=1
 var side:=.45 if _shot_index%2==0 else -.45
 var cam:=get_viewport().get_camera_3d()
 var offset:Vector3=(cam.global_basis.x if cam!=null else Vector3.RIGHT)*side
 _starts[e]=p
 _ends[e]=player+offset+UP*.11
 _lives[e]=.155
 _effects[e].show()
 if volume>.001:
  _shot.volume_linear=volume*.66
  _shot.pitch_scale=.88+(_shot_index%7)*.035
  _shot.play()
 flash=1.
 _cooldown=.265

func _animate_effects(dt:float):
 flash=maxf(0.,flash-4.1*dt)
 _cooldown=maxf(0.,_cooldown-dt)
 for e in _effects.size():
  if _lives[e]<=0.:continue
  var fx:=_effects[e]
  _lives[e]=maxf(0.,_lives[e]-dt)
  if _lives[e]<=0.:
   fx.hide()
   continue
  var u:=1.-_lives[e]/.155
  var flare:=fx.get_child(0) as Node3D
  flare.position=_starts[e]
  flare.scale=Vector3.ONE*maxf(.001,1.35-u*4.8)
  var beam:=fx.get_child(1) as Node3D
  var a:=_starts[e].lerp(_ends[e],maxf(0.,u*1.27-.18))
  var b:=_starts[e].lerp(_ends[e],minf(1.,u*1.27+.11))
  var d:=b-a
  beam.visible=d.length_squared()>.001
  if not beam.visible:continue
  var y:=d.normalized()
  var x:=y.cross(UP if absf(y.y)<.96 else Vector3.RIGHT).normalized()
  beam.transform=Transform3D(Basis(x,d,x.cross(y)),(a+b)*.5)

func _clear(from:Vector3,to:Vector3)->bool:
 var count:=maxi(1,ceili(from.distance_to(to)/.23))
 for j in range(1,count):
  var at:=from.lerp(to,float(j)/count)
  if _village.blocked(at) or _forest.blocked(at):return false
 return true

func _in_frame(eye:Camera3D,target:Vector3)->bool:
 if eye==null:return false
 # Камера берётся в текущем физическом такте без задержки рендера.
 var local:=eye.to_local(target)
 if local.z>=-.01:return false
 # Угловой сектор в центре кадра остаётся постоянным при смене FOV.
 var radius:=-local.z
 var x:=local.x/(radius*.14)
 var y:=local.y/(radius*.127)
 return x*x+y*y<1.

func _plan(i:int,dest:int):
 var route:=_routes[i]
 var path:=_graph.get_id_path(_node[i],dest)
 # При смене цели посреди ребра идём до одного из его концов,
 # не срезая углы сквозь стену или забор.
 var forward:bool=not route.is_empty() and path.size()>1 and route.back()==path[1]
 var at_node:=actors[i].position.is_equal_approx(_homes[i]+SPOTS[_node[i]])
 route.clear()
 for j in range(path.size()-1,0 if at_node or forward else -1,-1):route.append(path[j])

func _patrol(i:int):
 var options:=[LEFT,RIGHT,GATE,YARD]
 options.erase(_node[i])
 _plan(i,options[_rng.randi_range(0,options.size()-1)])

func _cover(i:int,player:Vector3):
 var pos:=actors[i].position
 var best:=-INF
 var dest:=SHELF
 for spot in range(WINDOW_L,REAR_R+1):
  var feet:Vector3=_homes[i]+SPOTS[spot]
  if feet.distance_squared_to(pos)<2.25:continue
  # Проверка именно проёмов в этом дворе, включая свежие пробоины.
  var head:=feet+UP*1.27
  var hidden:=not _open_span(head,head.move_toward(player,12.))
  var score:=_rng.randf_range(0.,2.8)-.085*pos.distance_to(feet)
  if hidden:score+=6.
  if spot>=REAR_L and _seated[i]:score-=1.8
  if score>best:
   dest=spot
   best=score
 _plan(i,dest)

func _walk(i:int,dt:float,player:Vector3,walking:bool):
 var a=actors[i]
 var route:=_routes[i]
 var state:=states[i]
 var distance:float=player.distance_to(a.position+UP)
 var heard:=distance<=(36. if walking else HEARING)
 if not heard:
  _first_heard[i]=-1.
  if state not in [PATROL,SIT]:
   state=SIT if _seated[i] else PATROL
   if state==SIT:_plan(i,_rng.randi_range(WINDOW_L,TABLE))
   else:_patrol(i)
 elif _first_heard[i]<0.:
  _first_heard[i]=_time
  _recheck[i]=_time+_rng.randf_range(.45,2.4)
 if distance<ALERT and _lines[i]:_noticed[i]+=dt
 else:_noticed[i]=0.
 var alarm:=_noticed[i]>.20+.033*i
 if alarm:
  if state!=RUN:
   _next_shot[i]=_time+.58+.09*(i%3)
   if state!=SEEK:_cover(i,player)
  state=RUN
  if route.is_empty():_cover(i,player)
 elif heard:
  if state==RUN:state=SEEK
  elif _time>=_recheck[i] and state!=SEEK:
   # В укрытии персонаж пригибается. Если место стало видно
   # с нового ракурса, он перемещается, а не ждёт на виду.
   _recheck[i]=_time+_rng.randf_range(.52,1.12)
   if state==PATROL or (distance<96. and _clear(a.position+UP*1.2,player)):
    state=SEEK
    _cover(i,player)
 if route.is_empty():
  if state==PATROL:_patrol(i)
  elif state==SEEK:state=HIDE
 var speed:=0.
 var low:=0.
 var facing:=Vector3.ZERO
 if route.is_empty():
  low=1.32
  if state==SIT:facing=_homes[i]-a.position
 else:
  var goal:Vector3=_homes[i]+SPOTS[route.back()]
  facing=goal-a.position
  var indoor:bool=absf(a.position.z-_homes[i].z)<4.
  match state:
   RUN:speed=2.3 if indoor else 4.12
   PATROL:speed=1.2+.08*i
   SEEK:speed=2.15 if indoor else 3.35
   SIT:speed=1.8
  a.position=a.position.move_toward(goal,speed*dt)
  if a.position==goal:_node[i]=route.pop_back()
  a.floor_height=.073 if indoor else 0.
  a.shade.position.y=a.floor_height+.029
 var look:=Vector3.ZERO
 if alarm:
  alerts+=1
  look=player-a.position
  if facing.dot(look)<0.:facing=-facing
  if _next_shot[i]<=_time and _cooldown==0.:
   _fire(i,player)
   _next_shot[i]=_time+.77+.08*(i%3)
 states[i]=state
 a.pose(dt,speed,low,facing,look)

func tick(dt:float,player:Vector3,walking:=false)->bool:
 if total==0 or dt<=0.:return false
 if _time>0.:
  _move_speed=lerpf(_move_speed,player.distance_to(_last_pos)/dt,1.-exp(-dt*5.))
 _last_pos=player
 _time+=dt
 _animate_effects(dt)
 var eye:=get_viewport().get_camera_3d()
 progress=0.
 alerts=0
 for i in total:
  if down[i]:continue
  var a=actors[i]
  var body:Vector3=a.position+UP*(a.pivot.position.y+.36)
  var d2:=player.distance_squared_to(body)
  var watching:=not seen[i] and d2<=SIGHT*SIGHT and _in_frame(eye,body)
  if _next_scan[i]<=_time:
   _next_scan[i]=_time+.108
   _lines[i]=false
   if d2<ALERT*ALERT or watching:
    var origin:Vector3=eye.global_position if eye!=null else player
    _lines[i]=_clear(body,origin) or _clear(body+UP*.295,origin)
  if watching and _lines[i]:
   _focus[i]=minf(FOCUS_TIME,_focus[i]+dt)
   if _focus[i]>=FOCUS_TIME:
    var at:Vector3=eye.global_position
    if _clear(body,at) or _clear(body+UP*.295,at):
     seen[i]=true
     found+=1
    else:
     _focus[i]=0.
     _lines[i]=false
  else:_focus[i]=maxf(0.,_focus[i]-dt*1.5)
  if not seen[i]:progress=maxf(progress,_focus[i]/FOCUS_TIME)
  _walk(i,dt,player,walking)
 if alerts>0:
  _hot_time+=dt
  # В аркадном режиме у движущегося игрока есть время исследовать улицу.
  var exposure:=lerpf(1.,.11,smoothstep(.5,8.,_move_speed))
  if _hot_time>.62:danger=minf(1.,danger+dt*exposure*(.127+.025*mini(3,alerts-1)))
 else:
  _hot_time=0.
  danger=maxf(0.,danger-dt*.24)
 return danger>=1.

func contact(a:Vector3,b:Vector3)->int:
 for i in total:
  if down[i]:continue
  var actor=actors[i]
  var top:float=actor.pivot.position.y+.87
  var area:=AABB(actor.position+Vector3(-.32,0,-.32),Vector3(.64,top,.64)).grow(.125)
  if area.has_point(a) or area.has_point(b) or area.intersects_segment(a,b)!=null:return i
 return -1
