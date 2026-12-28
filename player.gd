extends Node3D
## Пешая вылазка. Игрок и камера остаются на месте во время полёта.
const DURATIONS:={"kit":2.65,"strap":2.42,"tourniquet":2.13,"reload":1.65,"throw":.94,"launch":.97}
const CAPACITY:=30
const EYE:=1.64
const AID_SECONDS:=1.9
const BODY:=[Vector3.ZERO,Vector3(.22,0,0),Vector3(-.22,0,0),Vector3(0,0,.22),Vector3(0,0,-.22)]
var game
var camp
var cam:=Camera3D.new()
var hands
var effects
var mortar:=preload("res://mortar.gd").new()
var stride:=0.
var lateral:=0.
var _gaze:=Vector2.ZERO
var hp:=100.
var ammo:=CAPACITY
var mags:=4
var grenades:=4
var kit:=1
var strap:=1
var tourniquet:=1
var inventory:=false
var leg:=false
var hurt_arm:=false
var hurt_leg:=false
var limp:=false
var bleed:float:
 get:return (.45 if hurt_leg else 0.)+(.32 if hurt_arm else 0.)
var flash:=0.
var kick:=0.
var hitmark:=0.
var action:=""
var progress:=0.
var sprint:=false
var aiming:=false
var firing:=false
var lean:=0
var yaw:=0.
var pitch:=0.
var stick:=Vector2.ZERO
var message:=""
var in_camp:=false
var walked:=0.
var _used:=false
var _notice:=0.
var _cooldown:=0.
var _hurt_timer:=0.
var _wounds:=0
var _treatment:=0.
var _supplied:=false
var treatment_progress:float:
 get:return _treatment/AID_SECONDS if in_camp and not _supplied else 0.
var _velocity:=Vector3.ZERO
var _tilt:=0.
var _zoom:=0.
var _phase:=0.
var _pace:=0.
var _step:=0.
var _mouse:=false

func setup(world,base):
 game=world
 camp=base
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 add_child(cam)
 cam.keep_aspect=Camera3D.KEEP_HEIGHT
 cam.fov=68.
 cam.near=.025
 cam.far=3700.
 hands=load("res://hands.gd").new()
 cam.add_child(hands)
 effects=load("res://field_effects.gd").new()
 game.add_child(effects)
 effects.setup(self)
 game.add_child(mortar)
 mortar.setup(self)

func reset_round():
 mortar.reset()
 walked=0.
 respawn(false)

func respawn(at_camp:=true):
 mortar.stow()
 stride=0.
 lateral=0.
 _gaze=Vector2.ZERO
 effects.clear()
 position=camp.medic if at_camp else game.course.SEARCH_START*Vector3(1.,0.,1.)
 yaw=0.
 pitch=0.
 _wounds=0
 _hurt_timer=0.
 _cooldown=0.
 _phase=0.
 _pace=0.
 _zoom=0.
 _tilt=0.
 _step=0.
 _treatment=0.
 _supplied=false
 in_camp=false
 action=""
 progress=0.
 _used=false
 leg=false
 flash=0.
 kick=0.
 hitmark=0.
 refill()
 activate()
 notify("Медпункт впереди  •  Рюкзак открывает инвентарь" if not at_camp else "Медпункт  •  Здоровье и запасы восстановлены",3.)

func refill():
 hp=100.
 hurt_leg=false
 hurt_arm=false
 limp=false
 ammo=CAPACITY
 mags=4
 grenades=4
 kit=1
 strap=1
 tourniquet=1

func notify(text:String,seconds:=1.65):
 message=text
 _notice=seconds

func activate():
 visible=true
 effects.visible=true
 release()
 inventory=false
 _zoom=0.
 _tilt=0.
 _update_view(0.)
 cam.make_current()
 game.course.tick(position)

func deactivate():
 mortar.stow()
 release()
 inventory=false
 visible=false
 effects.clear()
 effects.visible=false

# После смены режима не доигрываем шаг от уже отпущенного стика.
# При обычном отпускании стика торможение остаётся плавным в _move().
func stop_motion():
 stick=Vector2.ZERO
 _velocity=Vector3.ZERO
 _pace=0.

func release():
 stop_motion()
 firing=false
 aiming=false
 sprint=false
 lean=0
 _mouse=false
 if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func look(delta:Vector2):
 if inventory:return
 if mortar.active:
  mortar.drag(delta)
  return
 _gaze=(_gaze+delta*.007).limit_length()
 var factor:=lerpf(.0046,.0023,_zoom)
 yaw=wrapf(yaw-delta.x*factor,-PI,PI)
 pitch=clampf(pitch-delta.y*factor,-1.34,1.32)

func key_event(event:InputEventKey):
 if not event.pressed or event.echo:return
 var key:=event.physical_keycode if event.physical_keycode else event.keycode
 if key==KEY_ESCAPE:
  if mortar.active:mortar.stow()
  elif _mouse:release()
  elif inventory:command("bag")
  else:game.pause()
  return
 if mortar.active:
  if key in [KEY_SPACE,KEY_CTRL]:mortar.fire()
  if key==KEY_TAB:mortar.stow()
  if key==KEY_P:game.pause()
  return
 if key==KEY_M and not inventory:
  _mouse=not _mouse
  Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if _mouse else Input.MOUSE_MODE_VISIBLE
 var keys:={KEY_R:"reload",KEY_Q:"left",KEY_E:"right",KEY_G:"throw",KEY_F:"launch",KEY_TAB:"bag",KEY_I:"bag",KEY_1:"kit",KEY_2:"strap",KEY_3:"tourniquet",KEY_4:"arm",KEY_5:"leg",KEY_X:"aim",KEY_P:"pause",KEY_CTRL:"fire"}
 if keys.has(key):command(keys[key])

func mouse_event(event:InputEvent)->bool:
 if not _mouse:return false
 if event is InputEventMouseMotion:look(event.relative)
 if event is InputEventMouseButton:
  if event.button_index==MOUSE_BUTTON_LEFT:
   firing=event.pressed
   if firing:command("fire")
  elif event.button_index==MOUSE_BUTTON_RIGHT:aiming=event.pressed
 return true

func command(key:String):
 if game.mode!="foot":return
 if key=="pause":
  game.pause()
  return
 if mortar.active:
  match key:
   "mortar":mortar.stow()
   "mortar_fire":mortar.fire()
   "mortar_view":
    mortar.local_view=not mortar.local_view
    mortar.focus()
   "zoom_map":
    mortar.zoomed=not mortar.zoomed
    mortar.focus()
   "nearer","further":
    mortar.reach=clampf(mortar.reach+(-25. if key=="nearer" else 25.),12.,mortar.LIMIT)
    mortar.focus()
  return
 if key=="mortar" and inventory and action=="":
  mortar.toggle()
  return
 if key=="bag":
  if not action.is_empty():return
  inventory=not inventory
  release()
  message=""
  if inventory and (hurt_arm or hurt_leg):leg=hurt_leg
  return
 if key in ["leg","arm"]:
  if action.is_empty():leg=key=="leg"
  return
 if not action.is_empty():return
 if inventory and key not in ["kit","strap","tourniquet"]:return
 match key:
  "sprint":
   sprint=not sprint
   if sprint:aiming=false;lean=0
  "aim":
   aiming=not aiming
   sprint=false
  "left","right":
   var side:=-1 if key=="left" else 1
   lean=0 if lean==side else side
   sprint=false
  "fire":_fire()
  "reload":
   if ammo==CAPACITY:notify("Магазин полон")
   elif mags<1:notify("Нет магазинов  •  Вернись в лагерь")
   else:_start(key)
  "throw":
   if grenades<=0:notify("Гранаты закончились")
   elif effects.live:notify("Подожди взрыва")
   else:_start(key)
  "launch":
   if effects.live or mortar.delay>0.:notify("Подожди взрыва")
   elif not can_launch():notify("Недостаточно места для старта")
   else:_start(key)
  "kit","strap","tourniquet":
   if get(key)<=0:notify("Запас закончился  •  Пополнение в лагере")
   elif key=="kit" and hp>=100.:notify("Здоровье уже полное")
   else:_start(key)

func _start(key:String):
 if key=="launch":stop_motion()
 inventory=false
 action=key
 progress=0.
 _used=false
 sprint=false
 aiming=false
 lean=0
 message=""
 effects.sound("reload" if key=="reload" else ("cloth" if key in ["kit","strap","tourniquet"] else "click"),.5)

func _animate_action(dt:float):
 progress=minf(progress+dt/float(DURATIONS[action]),1.)
 var when:=.58 if action=="throw" else (.76 if action=="reload" else .82)
 if progress>=when and not _used:
  _used=true
  match action:
   "reload":
    mags-=1
    ammo=CAPACITY
    effects.sound("click",1.)
   "throw":
    grenades-=1
    effects.toss(cam.global_position,-cam.global_basis.z)
   "kit":
    kit-=1
    var prev:=hp
    hp=minf(100.,hp+70.)
    effects.sound("click",.5)
    notify("Аптечка   +%d ОЗ"%roundi(hp-prev))
   "strap","tourniquet":
    if action=="strap":strap-=1
    else:tourniquet-=1
    if leg:
     hurt_leg=false
     limp=true
    else:hurt_arm=false
    effects.sound("cloth",.8)
    notify("Нога перевязана  •  Хромота до медпункта" if leg else "Рука перевязана")
 if progress>=1.:
  var done:=action
  action=""
  progress=0.
  if done=="launch":
   if can_launch():game.launch_from_player()
   else:notify("Недостаточно места для старта")

func can_launch()->bool:
 var start:=position+Vector3.UP*EYE
 var facing:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
 for i in 6:
  if blocked(start+facing*float(i)*.27):return false
 return true

func blocked(p:Vector3)->bool:
 return game.course.blocked(p) or game.village.blocked(p) or camp.blocked(p)

func fits(p:Vector3)->bool:
 if absf(p.x)>3999. or absf(p.z)>3999.:return false
 for offset:Vector3 in BODY:
  var at:=p+offset
  if blocked(at+Vector3.UP*.32) or blocked(at+Vector3.UP*.97) or blocked(at+Vector3.UP*1.72):return false
 return true

func _move(dt:float):
 var dir:=stick+Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
 dir=dir.limit_length()
 var turn:=Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_LEFT)),float(Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_UP)))
 look(turn*dt*425.)
 var run:bool=(sprint or Input.is_physical_key_pressed(KEY_SHIFT)) and not aiming and lean==0
 var rate:=8.4 if run else 4.6
 if aiming or lean!=0:rate=2.65
 if limp:rate*=.48
 elif hurt_leg:rate*=.78
 if action=="launch":rate=0.
 elif action!="":rate*=.54
 var target:=Vector3(dir.x,0.,dir.y).rotated(Vector3.UP,yaw)*rate
 _velocity=_velocity.move_toward(target,dt*34.)
 var before:=position
 for axis in [0,2]:
  if absf(_velocity[axis])<.0001:continue
  var to:=position
  to[axis]+=_velocity[axis]*dt
  to.y=game.course.ground_y(to)
  if fits(to):position=to
  else:_velocity[axis]=0.
 var travel:=position.distance_to(before)
 walked+=travel
 _pace=lerpf(_pace,clampf(travel/dt/5.5,0.,1.),1.-exp(-dt*13.))
 var stepping:=smoothstep(.2,.8,_pace)
 stride=lerpf(stride,stepping if run and action=="" and not firing else 0.,1.-exp(-dt*9.))
 lateral=lerpf(lateral,dir.x*_pace,1.-exp(-dt*8.))
 _phase+=travel*(2.5 if run else 3.17)
 _step+=travel
 if _step>(1.95 if run else 1.53):
  _step=0.
  effects.sound("step",.39+.29*_pace)

func _update_view(dt:float):
 _zoom=move_toward(_zoom,1. if aiming else 0.,dt*5.6)
 _tilt=move_toward(_tilt,lean,dt*6.6)
 _gaze=_gaze.lerp(Vector2.ZERO,1.-exp(-dt*10.))
 var sway:=_pace*(.021+.009*stride)*sin(_phase)
 var bob:=_pace*(.026+.011*stride)*sin(_phase*2.-.32)
 var roll:=-_tilt*.245+sway*.38-lateral*.025
 if limp:
  var dip:=pow(maxf(0.,sin(_phase)),3.)*_pace
  bob-=dip*.125
  roll-=dip*.067
 var head:=Vector3.UP*(EYE+bob)
 var side:=Vector3.RIGHT.rotated(Vector3.UP,yaw)*(_tilt*.33+sway)
 for i in 4:
  if blocked(position+head+side):side*=.5
  else:break
 cam.position=head+side
 cam.rotation=Vector3(pitch+kick*.017,yaw,roll)
 cam.fov=68.-18.*_zoom
 hands.motion(stride,lateral,_gaze,_tilt)
 hands.pose(action,progress,leg,_pace,_phase,kick,_zoom,limp)

func _fire():
 if _cooldown>0. or action!="":return
 if ammo<=0:
  if mags>0:command("reload")
  else:
   _cooldown=.45
   notify("Патронов нет  •  Пополнение в лагере")
  return
 _cooldown=.118
 sprint=false
 ammo-=1
 kick=1.
 effects.shot(cam.global_position,-cam.global_basis.z)
 if ammo==0 and mags>0:notify("Магазин пуст",.7)

func injure(amount:float,on_leg:bool):
 if hp<=0.:return
 hp=maxf(0.,hp-amount)
 flash=1.
 _wounds+=1
 if _wounds%2==1 or amount>=30.:
  if action not in ["strap","tourniquet"]:leg=on_leg
  if on_leg:hurt_leg=true
  else:hurt_arm=true
  notify("Кровотечение  •  "+("Нога" if on_leg else "Рука"))
 else:notify("Ранение   −%d ОЗ"%roundi(amount))
 if hp<=0.:game.player_down()

func _aid(dt:float):
 var near:bool=position.distance_squared_to(camp.medic)<6.25
 if not near:
  in_camp=false
  _supplied=false
  _treatment=0.
  return
 # Подсказка и полоса зависят от присутствия в зоне, без таймера после выхода.
 if not in_camp:message=""
 in_camp=true
 if _supplied and (hp<100. or limp or hurt_leg or hurt_arm):
  _supplied=false
  _treatment=0.
 if _supplied or action!="" or effects.live:return
 _treatment+=dt
 if _treatment>=AID_SECONDS:
  refill()
  _supplied=true
  _wounds=0
  flash=0.
  effects.sound("click",.45)
  notify("Лечение завершено  •  Запасы пополнены",2.5)

func tick(dt:float):
 if inventory:
  _notice-=dt
  if _notice<=0.:message=""
  return
 _cooldown=maxf(0.,_cooldown-dt)
 _hurt_timer=maxf(0.,_hurt_timer-dt)
 flash=maxf(0.,flash-dt*1.75)
 kick=maxf(0.,kick-dt*7.9)
 hitmark=maxf(0.,hitmark-dt*4.3)
 _notice-=dt
 if _notice<=0.:message=""
 mortar.tick(dt)
 if not mortar.active:
  _move(dt)
  game.course.tick(position)
 _aid(dt)
 if not in_camp:hp=maxf(0.,hp-bleed*dt)
 if hp<=0.:
  game.player_down()
  return
 if action!="":_animate_action(dt)
 elif not mortar.active and (firing or Input.is_physical_key_pressed(KEY_CTRL)):_fire()
 if game.mode!="foot":return
 if not mortar.active:_update_view(dt)
 effects.tick(dt)
 if game.mode!="foot":return
 var npc=game.scouts
 var last:int=npc._shot_index
 npc.tick(dt,cam.global_position,true)
 for i in npc.total:
  if npc.down[i]:npc.actors[i].fall_tick(dt)
 if npc._shot_index!=last and _hurt_timer<=0. and not in_camp:
  _hurt_timer=1.28
  injure(13.,_wounds%4==0)
 if game.mode=="foot" and npc.eliminated>=npc.total:game.finish_search()
