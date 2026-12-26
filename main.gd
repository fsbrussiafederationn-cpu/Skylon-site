extends Node3D
const Flight = preload("res://flight.gd")
const Controls = preload("res://controls.gd")
const Model = preload("res://assets/models/drones/fpv.glb")
const KVN = preload("res://assets/models/drones/kvn.glb")
const SPOOL_LENGTH := 1500.0
const SEARCH:=-2
const SKINS:=["ОФСП 1.7","Гранатомётный","Зажигательно-фугасный"]
const BATTERY_MAH:=3300.
var pods:Array[Node3D]=[]
var armed:=true
var scouts
var village
var player
var pilot_body
var camp
var foot_active:=false
var paused_from:="flight"
var mah:=0.
var current_amps:=0.
var voltage:=24.6
var pitch_angle:float:
 get:return rad_to_deg(asin(clampf(-quad.global_basis.z.y,-1.,1.)))
var link_on:bool:
 get:return distance_flown<SPOOL_LENGTH
var lq:int:
 get:return roundi(signal_level*100.)
var rssi:int:
 get:return roundi(lerpf(-110.,-40.,signal_level))
var skin:int:
 get:return int(settings.skin)
const DEFAULTS = {
 "roll":420.0, "pitch":420.0, "yaw":280.0, "expo":0.30,
 "sens":1.0, "tilt":34.0, "mission_tilt":34.0, "fps":60.0, "quality":2.0, "counter":true, "markers":false, "skin":0, "search_tilt":10., "nose":true, "volume":.75,
 "fov":115.0, "boost":13.0, "lens":.075,
 "radius":114., "opacity":.88, "offset_x":0., "offset_y":0., "dead":.055
}
var profiles := [DEFAULTS.duplicate(),DEFAULTS.duplicate()]
var settings:Dictionary
var kvn := false
var quad := Flight.new()
var pov := Camera3D.new()
var nose:=preload("res://nose.gd").new()
var preview := Camera3D.new()
const TITLES=["Перехват","Лесной обход","У блиндажа","Колонна"]
const TASKS=["Уничтожь грузовик на шоссе.","Уничтожь броневик на грунтовке.","Уничтожь БТР у блиндажа.","Уничтожь обе машины за два вылета."]
var selected:=0
var mission:=-1
var completed:=0
var home:=Vector3.ZERO
var convoy:=preload("res://convoy.gd").new()
var blast:=preload("res://blast.gd").new()
const OUTDOOR_HIT=preload("res://assets/audio/boom.ogg")
const INDOOR_HIT=preload("res://assets/audio/boom_room.ogg")
var boom:=AudioStreamPlayer.new()
var observer:=Camera3D.new()
var replay:=preload("res://replay.gd").new()
var ultra:=preload("res://ultra.gd").new()
var destroyed:=0
var last_hits:=0
var launches:=0
var shot_center:=Vector3.ZERO
var shot_origin:=Vector3.ZERO
var shot_pullback:=Vector3.ZERO
var record:=0
var relaunch:=0.
var backgrounded:=false
var hit_index:=-1
var impact_time:=0.
var total_time:=0.
var total_path:=0.
var hit_at:=Vector3.ZERO
var lost_time:=0.
var on_ground:=false
var occlusion:=0.
var los_count:=0
var models:Array[Node3D] = []
var model:Node3D
var audio := preload("res://motor_audio.gd").new()
var fiber := preload("res://fiber.gd").new()
var course := preload("res://forest.gd").new()
var glass := ColorRect.new()
var lens := ShaderMaterial.new()
var ui: Controls
var mode := "intro"
var in_settings := false
var flight_seconds := 0.0
var peak_height := 0.0
var best := 0.0
var clock := 0.0
var view_spin := 0.0
var view_pitch := 0.0
var flow := 0.0
var ground_speed := 0.0
var distance_flown := 0.0
var last_position := Flight.START.origin
var signal_level := 1.0
var battery := 1.0
var reason := ""
var peak_speed := 0.0
var quality := -1


# Выпуски используют один и тот же файл настроек. Ошибка в одном поле
# не должна блокировать меню или сбрасывать остальной профиль.
func _read(cfg:ConfigFile,section:String,key:String,fallback:Variant)->Variant:
 var value:Variant=cfg.get_value(section,key,fallback)
 if fallback is bool:
  return value if value is bool else fallback
 if (value is int or value is float) and is_finite(float(value)):
  return value
 return fallback

func _load_profile(cfg:ConfigFile,section:String)->Dictionary:
 var profile:=DEFAULTS.duplicate()
 for key in DEFAULTS:
  profile[key]=_read(cfg,section,key,DEFAULTS[key])
 for tab in Controls.SLIDERS:
  for item in tab:
   var key:String=item[0]
   profile[key]=clampf(profile[key],item[2],item[3])
 for key in ["skin","quality","fps"]:
  var options:Array={"skin":[0,1,2],"quality":[0,1,2,3,4],"fps":[30,60,90,120]}[key]
  if not profile[key] in options:profile[key]=DEFAULTS[key]
 return profile

func _ready() -> void:
 process_mode = Node.PROCESS_MODE_ALWAYS
 var cfg := ConfigFile.new()
 if cfg.load("user://acro.cfg") == OK:
  profiles[0]=_load_profile(cfg,"pilot")
  profiles[1]=_load_profile(cfg,"kvn")
  if not cfg.has_section_key("free","revision"):
   for profile in profiles:
    for key in ["mission_tilt","tilt"]:
     if is_equal_approx(profile[key],19.):profile[key]=DEFAULTS[key]
  if _read(cfg,"free","revision",0)<5:
   for profile in profiles:profile.counter=true
  record=maxi(0,int(_read(cfg,"free","record",0)))
  on_ground=_read(cfg,"campaign","ground",false)
  kvn=_read(cfg,"free","kvn",false)
  best=maxf(0.,_read(cfg,"free","best",0.))
  completed=int(_read(cfg,"campaign","completed",0)) & ((1<<TITLES.size())-1)
  selected=clampi(int(_read(cfg,"campaign","selected",0)),0,TITLES.size()-1)
 _stage()
 add_child(course)
 convoy.forest=course
 add_child(convoy)
 add_child(blast)
 add_child(replay)
 boom.stream=OUTDOOR_HIT
 add_child(boom)
 observer.near=.1
 observer.far=2400.
 observer.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 add_child(observer)
 add_child(fiber)
 add_child(audio)
 _setup_quad()
 var overlay := CanvasLayer.new()
 add_child(overlay)
 overlay.add_child(ultra)
 ultra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 overlay.add_child(glass)
 glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
 lens.shader = preload("res://lens.gdshader")
 glass.material = lens
 ui = Controls.new()
 ui.game = self
 overlay.add_child(ui)
 ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 select_drone(kvn,false)
 intro()

func select_drone(use_kvn:bool, persist:=true) -> void:
 if mode!="intro":return
 kvn=use_kvn
 settings=profiles[int(kvn)]
 for m in models:m.visible=false
 model=models[int(kvn)]
 model.visible=true
 pods[int(kvn)].fit(kvn,skin)
 quad.light_frame=kvn
 view_spin=0
 view_pitch=0
 apply_settings()
 if persist:save()

func choose_skin(index:int):
 if mode!="intro":return
 settings.skin=posmod(index,SKINS.size())
 pods[int(kvn)].fit(kvn,skin)
 save()

func toggle_arm():
 if mode!="flight":return
 armed=not armed
 ui.clear()
 quad.throttle=0.
 quad.axes=Vector3.ZERO

func apply_settings() -> void:
 if mode=="intro" and not pods.is_empty():pods[int(kvn)].fit(kvn,skin)
 if scouts!=null:scouts.volume=settings.volume
 quad.rates = Vector3(settings.roll, settings.pitch, settings.yaw)
 quad.expo = settings.expo
 quad.sensitivity = settings.sens
 _tilt()
 Engine.max_fps = int(settings.fps)
 if quality!=int(settings.quality):
  quality=int(settings.quality)
  get_viewport().scaling_3d_scale=[.60,.76,.9,1.,1.][quality]
  get_viewport().msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_DISABLED][quality]
  course.set_quality(mini(quality,3))
  ultra.enable(quality==4)
  course.tick(preview.position if mode=="intro" else (player.position if on_foot() else quad.position))
 _optics()

func save() -> void:
 var cfg := ConfigFile.new()
 for i in 2:
  for key in DEFAULTS:
   cfg.set_value("kvn" if i else "pilot",key,profiles[i][key])
 cfg.set_value("free","best",best)
 cfg.set_value("free","record",record)
 cfg.set_value("free","revision",5)
 cfg.set_value("free","kvn",kvn)
 cfg.set_value("campaign","ground",on_ground)
 cfg.set_value("campaign","selected",selected)
 cfg.set_value("campaign","completed",completed)
 cfg.save("user://acro.cfg")

func _stage() -> void:
 var env := Environment.new()
 env.background_mode = Environment.BG_SKY
 env.sky = Sky.new()
 var sky := ShaderMaterial.new()
 sky.shader = preload("res://horizon.gdshader")
 sky.set_shader_parameter("hills",preload("res://assets/pad/alps.jpg"))
 env.sky.sky_material = sky
 env.sky_rotation.y = PI
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color("e4edff")
 env.ambient_light_energy = .83
 # Дистанционная дымка отделяет дальние деревья от переднего плана.
 env.fog_enabled = true
 env.fog_mode = Environment.FOG_MODE_DEPTH
 env.fog_depth_begin = 20.
 env.fog_depth_end = 580.
 env.fog_depth_curve = .83
 env.fog_density = .64
 env.fog_light_color = Color("b0c6d3")
 env.fog_sky_affect = .18
 var world := WorldEnvironment.new()
 world.environment = env
 add_child(world)
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-48,-34,0)
 sun.light_color = Color("fff3dc")
 sun.light_energy = 1.36
 add_child(sun)
 var floor_body := StaticBody3D.new()
 add_child(floor_body)
 var shape := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = Vector3(8500,4,8500)
 shape.shape = box
 floor_body.add_child(shape)
 shape.position.y = -2.0

func _setup_quad() -> void:
 var box := BoxShape3D.new()
 box.size = Vector3(.38,.115,.38)
 var hull := CollisionShape3D.new()
 hull.shape = box
 quad.add_child(hull)
 quad.process_mode = Node.PROCESS_MODE_PAUSABLE
 add_child(quad)
 quad.crashed.connect(_crash)
 quad.add_child(pov)
 pov.add_child(nose)
 pov.position = Vector3(0,.01,-.109)
 pov.keep_aspect = Camera3D.KEEP_WIDTH
 pov.near = .017
 pov.far = 3700.0
 add_child(preview)
 preview.fov = 46
 preview.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 preview.near = .015
 # Ограничиваем превью отдельным объёмом над сценой. В меню больше не
 # рисуем весь лес, а при переходе в игру панель уходит за пределы кадра.
 preview.position=Vector3(0,7200,0)
 preview.far=2.
 var panel:=MeshInstance3D.new()
 var backdrop:=QuadMesh.new()
 backdrop.size=Vector2(2.,2.)
 var backdrop_mat:=ShaderMaterial.new()
 backdrop_mat.shader=preload("res://hangar.gdshader")
 backdrop_mat.set_shader_parameter("hills",preload("res://assets/pad/alps.jpg"))
 backdrop.material=backdrop_mat
 panel.mesh=backdrop
 panel.position.z=-1.85
 panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 preview.add_child(panel)
 model = Model.instantiate()
 preview.add_child(model)
 models.append(model)
 for z in [-.016,.036]:
  _trim(Vector3(-.0004,.033,z),Vector3(.0375,.045,.0095),Color("151a20"))
  _trim(Vector3(-.0004,.0557,z),Vector3(.035,.001,.0012),Color("b8e63d"))
 for i in range(3):
  _trim(Vector3(-.0004,.055,.003+i*.005),Vector3(.017-i*.003,.001,.003),Color("ebefef"))
 var yellow := KVN.instantiate() as Node3D
 preview.add_child(yellow)
 yellow.scale = Vector3.ONE*.455
 models.append(yellow)
 for m in models:
  var pod:=preload("res://pod.gd").new()
  m.add_child(pod)
  pods.append(pod)
 var fill := DirectionalLight3D.new()
 fill.rotation_degrees = Vector3(-32,145,5)
 fill.light_color = Color("c2dffe")
 fill.light_energy = .84
 add_child(fill)

func _trim(at:Vector3,extent:Vector3,tint:Color) -> void:
 var shape := BoxMesh.new()
 shape.size = extent
 var surface := StandardMaterial3D.new()
 surface.albedo_color = tint
 shape.material = surface
 var detail := MeshInstance3D.new()
 detail.mesh = shape
 detail.position = at
 model.add_child(detail)

func _tilt():
 var tilt:float=settings.mission_tilt if mission>=0 else settings.tilt
 pov.rotation_degrees.x=settings.search_tilt if mission==SEARCH else tilt

func _reset() -> void:
 replay.clear()
 relaunch=0.
 if peak_height>best:
  best=peak_height
  save()
 get_tree().paused = false
 in_settings = false
 ui.clear()
 quad.reset_flight()
 fiber.clear()
 blast.clear()
 boom.stop()
 flight_seconds = 0.0
 peak_height = 0.0
 peak_speed = 0.0
 ground_speed = 0.0
 distance_flown = 0.0
 signal_level = 1.0
 battery = 1.0
 armed=true
 mah=0.
 current_amps=0.
 voltage=24.6
 reason = ""
 flow = 0.0
 occlusion=0.
 los_count=0
 hit_index=-1
 impact_time=0.
 last_hits=0
 lost_time=0.
 last_position = Flight.START.origin

func _location(search:bool):
 course.village_active=search
 if search and village==null:
  village=load("res://village.gd").new()
  add_child(village)
  village.setup(course)
  scouts=load("res://scouts.gd").new()
  add_child(scouts)
  scouts.setup(village,course)
 if village!=null:
  if not search:village.damage.clear()
  village.visible=search
  scouts.visible=search
  scouts.volume=settings.volume if search else 0.

func on_foot()->bool:
 return foot_active and (mode in ["foot","dead"] or (mode=="pause" and paused_from=="foot"))

func _leave_foot():
 if not foot_active:return
 foot_active=false
 course.camp_active=false
 player.deactivate()
 camp.hide()
 if pilot_body!=null:pilot_body.hide()

func begin_foot():
 _reset()
 mission=SEARCH
 foot_active=true
 launches=0
 destroyed=0
 total_time=0.
 total_path=0.
 _location(true)
 village.damage.clear()
 scouts.reset()
 convoy.clear()
 course.camp_active=true
 if camp==null:
  camp=load("res://camp.gd").new()
  add_child(camp)
  player=load("res://player.gd").new()
  add_child(player)
  player.setup(self,camp)
 camp.show()
 if pilot_body!=null:pilot_body.hide()
 model.hide()
 nose.hide()
 glass.hide()
 mode="foot"
 player.reset_round()
 ui.queue_redraw()

func player_down():
 if mode!="foot":return
 mode="dead"
 player.hp=0.
 player.release()
 player.effects.clear()
 ui.clear()

func respawn_player():
 if mode!="dead":return
 ui.clear()
 mode="foot"
 player.respawn()

func launch_from_player():
 if mode!="foot":return
 var start:Vector3=player.position+Vector3.UP*player.EYE
 player.deactivate()
 _reset()
 mode="flight"
 launches+=1
 scouts.danger=0.
 if pilot_body==null:
  pilot_body=load("res://operator.gd").new()
  add_child(pilot_body)
 pilot_body.hide()
 pilot_body.position=player.position
 pilot_body.rotation.y=player.yaw
 pilot_body.reset_physics_interpolation()
 _launch(start,5.,player.yaw,true)

func return_to_player():
 if not foot_active:return
 if mode in ["flight","pause"]:
  total_time+=flight_seconds
  total_path+=distance_flown
 _reset()
 mode="foot"
 nose.hide()
 glass.hide()
 scouts.danger=0.
 if pilot_body!=null:pilot_body.hide()
 player.activate()
 player.notify("Управление бойцом")

func intro() -> void:
 _leave_foot()
 _reset()
 _location(false)
 mode = "intro"
 mission = -1
 nose.visible=false
 preview.make_current()
 model.visible = true
 glass.visible = false
 describe(selected)

func describe(index:int) -> void:
 selected=posmod(index,TITLES.size())
 if not convoy.cars.is_empty():convoy.clear()
 save()

func begin(index:int) -> void:
 _leave_foot()
 replay.clear()
 mission=index
 destroyed=0
 launches=0
 total_time=0.
 total_path=0.
 _location(mission==SEARCH)
 if mission==SEARCH:
  village.damage.clear()
  convoy.clear()
 else:convoy.scenario(index)
 sortie()

func sortie() -> void:
 _reset()
 mode="flight"
 if mission==SEARCH:
  village.damage.settle()
  scouts.reset(launches>0)
  launches+=1
  _launch(course.SEARCH_START,11.,0.)
  return
 var i:=convoy.next_live()
 if i<0:
  intro()
  return
 var pos:=convoy.cars[i].position
 var distance:=55.
 var height:=6.0
 var velocity:=26.
 match mission:
  0:distance=49.
  1:
   distance=71.
   height=9.
   velocity=27.
  2:
   distance=63.
   height=11.8
   velocity=18.
  3:
   distance=68.
   height=8.5
   velocity=27.5
 var spawn:=pos+Vector3(0.,height,distance)
 match convoy.route[i]:
  0:spawn.x=course.road_x(spawn.z)+1.85
  1:spawn.x=course.dirt_x(spawn.z)
  2:spawn.x-=1.5
 var yaw:=atan2(spawn.x-pos.x,spawn.z-pos.z)
 _launch(spawn,velocity,yaw)

func _launch(spawn:Vector3,velocity:float,yaw:float,hand:=false):
 if on_ground and not hand:
  quad.position=Vector3(spawn.x,Flight.START.origin.y,spawn.z)
  quad.rotation.y=yaw
  quad.reset_physics_interpolation()
 else:
  quad.airborne(spawn,velocity,yaw)
  ui.left.y=quad.throttle
  ground_speed=velocity
  flow=smoothstep(3.,35.,velocity)
 last_position=quad.position
 replay.capture(quad,convoy)
 home=Vector3(quad.position.x,0,quad.position.z)
 _tilt()
 model.visible=false
 course.tick(quad.position)
 pov.make_current()
 _optics()
 quad.enabled=true
 ui.queue_redraw()

func retry() -> void:
 if mode=="intro":begin(selected)
 elif mode in ["replay","observer","impact","down"]:skip_view()
 elif foot_active:return_to_player()
 elif mission<0:sortie()
 elif mission==3 and convoy.remaining()==1:sortie()
 else:begin(mission)

func proceed() -> void:
 if mode!="result":return
 if mission==SEARCH:intro()
 elif mission<0:continue_endless()
 elif convoy.remaining()>0:sortie()
 elif mission+1<TITLES.size():
  selected=mission+1
  begin(selected)
 else:
  selected=0
  intro()

func pause() -> void:
 if mode not in ["flight","foot"]:return
 paused_from=mode
 if mode=="foot":player.release()
 mode = "pause"
 ui.release_sticks()
 get_tree().paused = true
 ui.queue_redraw()

func resume() -> void:
 mode = paused_from
 get_tree().paused = false
 ui.queue_redraw()

func toggle_settings() -> void:
 if mode in ["impact","replay","observer","result","down"]:return
 if mode in ["flight","foot"]:pause()
 in_settings = not in_settings
 if not in_settings: save()
 ui.release_sticks()
 ui.queue_redraw()

func back() -> void:
 if not is_instance_valid(ui):return
 if ui.info:ui.info=false
 elif in_settings:toggle_settings()
 elif mode=="foot" and player.inventory:player.command("bag")
 elif mode in ["foot","flight"]:pause()
 elif mode=="pause":resume()
 elif mode in ["replay","observer","impact","down"]:skip_view()
 elif mode!="intro":intro()
 else:get_tree().quit()

func _notification(what: int) -> void:
 if what == NOTIFICATION_WM_GO_BACK_REQUEST: back()
 if what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:backgrounded=false
 if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
  backgrounded=true
  if mode in ["foot","flight"]:pause()
  if is_node_ready():
   ui.release_sticks()
   save()

func _crash(cause:="Столкновение",burst:=true,direct:=-1,at:=Vector3.INF,surface:=Vector3.INF) -> void:
 if mode != "flight":return
 reason=cause
 quad.enabled=false
 ui.clear()
 mode="crash"
 relaunch=2.5
 best=maxf(best,peak_height)
 save()
 if mission!=SEARCH:return
 total_time+=flight_seconds
 total_path+=distance_flown
 if not burst:
  if foot_active:
   return_to_player()
   player.notify(cause+"  •  У бойца")
  return
 mode="down"
 hit_at=quad.position if at==Vector3.INF else at
 # Одно событие на удар. Учёт попаданий не зависит от того, смотрят ли показ.
 last_hits=scouts.blast_at(hit_at,direct)
 # Укрытие учитывается до того, как стена осыплется.
 var opening:=Vector3.ZERO
 if surface!=Vector3.INF and village.break_surface(surface):
  opening=village.damage.normal
  if last_hits==0:reason="Повреждение дома"
 impact_time=0.
 glass.visible=false
 nose.visible=false
 fiber.clear()
 _crash_camera(opening)
 _fireball(opening!=Vector3.ZERO)

func _crash_camera(opening:Vector3):
 observer.make_current()
 observer.fov=65.
 var focus:=hit_at
 if last_hits>0:focus=scouts.actors[scouts.just_hit[0]].position
 shot_center=hit_at.lerp(focus,.46)+Vector3.UP*.56
 var side:=focus-hit_at
 side.y=0.
 side=side.normalized()
 var best:=-100.
 shot_origin=shot_center+Vector3(0.,2.,3.)
 shot_pullback=Vector3.ZERO
 for i in 12:
  var dir:=Vector3(0.,.61,1.).rotated(Vector3.UP,i*TAU/12.)
  var reach:=0.
  for step in range(1,38):
   var d:=step*.26
   var eye:=shot_center+dir*d
   if village.blocked(eye) or course.blocked(eye) or (foot_active and camp.blocked(eye)):break
   reach=d
  if reach<1.:continue
  var end:=shot_center+dir*reach
  var framing:=reach-absf(side.dot(dir))*2.2+opening.dot(dir)*5.
  if not scouts._open_span(end,focus+Vector3.UP*.49):framing-=4.
  if framing>best:
   best=framing
   shot_origin=shot_center+dir*(reach*.81)
   shot_pullback=dir*(reach*.19)
 observer.position=shot_origin
 observer.look_at(shot_center)

func finish_search():
 if mission!=SEARCH or scouts.found<scouts.total:return
 if foot_active:
  player.release()
  player.hide()
  total_path+=player.walked
 if mode=="pause" or mode=="flight":
  total_time+=flight_seconds
  total_path+=distance_flown
 get_tree().paused=false
 mode="result"
 quad.enabled=false
 ui.clear()
 save()

func _fireball(house:=false):
 blast.play(hit_at,skin,house)
 var inside:=false
 if mission==SEARCH and hit_at.y<3.35:
  for center:Vector3 in village.houses:
   var offset:Vector3=(center-hit_at).abs()
   if offset.x<5.4 and offset.z<4.:
    inside=true
    break
 boom.stream=INDOOR_HIT if inside else OUTDOOR_HIT
 if settings.volume>.001:
  boom.volume_linear=settings.volume*(.89 if inside else .86)
  boom.play()

func hit(i:int) -> void:
 if mode!="flight":return
 quad.enabled=false
 hit_index=i
 hit_at=convoy.cars[i].position
 total_time+=flight_seconds
 total_path+=distance_flown
 best=maxf(best,peak_height)
 ui.clear()
 mode="impact"
 if mission<0:
  destroyed+=1
  record=maxi(record,destroyed)
 if mission>=0 and convoy.remaining()==1:
  completed|=1<<mission
 save()
 if not kvn:show_replay()

func show_replay():
 mode="replay"
 fiber.clear()
 glass.visible=false
 nose.visible=false
 replay.start(convoy,hit_index,observer,kvn,model)
 course.tick(replay.position)
 ui.queue_redraw()

func observe():
 if mode!="replay":return
 replay.restore()
 mode="observer"
 impact_time=0.
 convoy.wreck(hit_index)
 fiber.clear()
 course.tick(hit_at)
 replay.after(0.,hit_at)
 _fireball()

func skip_view():
 if mode=="down":
  scouts.settle()
  village.damage.settle()
  blast.clear()
  if scouts.eliminated>=scouts.total:finish_search()
  elif foot_active:return_to_player()
  else:mode="crash"
  return
 if mode=="impact":show_replay()
 if mode=="replay":observe()
 elif mode=="observer":finish_view()

func continue_endless():
 if hit_index>=0:convoy.replace_wreck(hit_index)
 sortie()

func finish_view():
 if mode!="observer":return
 if mission<0:
  continue_endless()
  return
 mode="result"
 ui.clear()

func _physics_process(dt: float) -> void:
 if mode=="foot":
  if not player.inventory:total_time+=dt
  player.tick(dt)
  return
 if mode!="flight":return
 ui.sample_keys(dt)
 quad.axes=Vector3(ui.right.x,ui.right.y,ui.left.x) if armed else Vector3.ZERO
 quad.throttle=ui.left.y if armed else 0.
 flight_seconds+=dt
 var p:=quad.position
 convoy.drive(dt,p)
 replay.capture(quad,convoy)
 peak_height=maxf(peak_height,p.y-.061)
 var v:=quad.linear_velocity
 ground_speed=Vector2(v.x,v.z).length()
 peak_speed=maxf(peak_speed,ground_speed)
 distance_flown+=last_position.distance_to(p)
 var touched:=convoy.contact(last_position,p)
 if mission==SEARCH:
  # Подшаги нужны для узких стен, когда между двумя тактами дрон
  # пролетает дальше толщины доски.
  var steps:=maxi(1,ceili(p.distance_to(last_position)/.14))
  for step in range(1,steps+1):
   var surface:=last_position.lerp(p,float(step)/steps)
   if village.blocked(surface) or (foot_active and camp.blocked(surface)):
    _crash("Столкновение",true,-1,last_position.lerp(p,float(step-1)/steps),surface)
    return
  var direct:int=scouts.contact(last_position,p)
  if direct>=0:
   _crash("Столкновение",true,direct)
   return
  if scouts.tick(dt,p):
   _crash("Дрон сбит")
   return
 last_position=p
 if touched>=0:
  if convoy.burnt[touched]:_crash("Столкновение")
  else:hit(touched)
  return
 if p.y<24. and course.blocked(p):
  _crash("Столкновение")
  return
 # Та же кривая разряда, что и в 0.4. Интегрируем ток в мАч только в полёте.
 var use_rate:=.00045+.0036*quad.throttle*quad.throttle
 current_amps=use_rate*BATTERY_MAH*3.6
 mah=minf(BATTERY_MAH,mah+dt*current_amps/3.6)
 battery=maxf(0.,1.-mah/BATTERY_MAH)
 voltage=19.8+4.8*battery
 if kvn:
  if distance_flown>=SPOOL_LENGTH:_crash("Катушка закончилась",false)
 else:
  var dist:=p.distance_to(home)
  los_count+=1
  if los_count%24==0:
   occlusion=0.
   var samples:=clampi(ceili(dist/(.35 if mission==SEARCH else 2.)),2,240 if mission==SEARCH else 64)
   for n in range(1,samples):
    var ray:=p.lerp(home+Vector3.UP*2.,float(n)/samples)
    if course.blocked(ray) or (mission==SEARCH and village.blocked(ray)) or (foot_active and camp.blocked(ray)):
     occlusion=.38
     break
  var target:=maxf(0.,1.-.12*smoothstep(0.,430.,dist)-.88*smoothstep(200.,2000.,dist)-occlusion)
  signal_level=move_toward(signal_level,target,dt*1.6)
  lost_time=lost_time+dt if signal_level<.001 else 0.
  if lost_time>1.0:_crash("Потеря сигнала",false)
 if battery<=0.:_crash("Батарея разряжена",false)
 if absf(p.x)>4000 or absf(p.z)>4000 or p.y>2000 or p.y<-.5:_crash("Граница карты",false)
 if mission>=0 and flight_seconds>=120.:_crash("Время вышло",false)

func _optics() -> void:
 if on_foot():
  glass.hide()
  nose.hide()
  return
 var zoom:float=settings.boost*flow
 pov.fov = minf(143.,settings.fov+zoom)
 nose.visible=settings.nose and mode in ["flight","pause","impact"]
 if nose.visible:nose.update_view(pov,kvn,skin)
 var streak:float=flow*clampf(settings.boost/13.,0.,1.) if quality>0 else 0.
 var noise := 0. if kvn else 1.-signal_level
 glass.visible = mode!="intro" and (settings.lens>.001 or noise>.001 or streak>.005)
 lens.set_shader_parameter("distortion",settings.lens)
 lens.set_shader_parameter("noise_level",noise)
 lens.set_shader_parameter("flow",streak)

func _process(dt: float) -> void:
 if not is_instance_valid(ui):return
 if backgrounded:
  audio.tick(dt,false,0.,0.,kvn,settings.volume)
  convoy.sound(dt,false,quad.position,settings.volume)
  return
 var playback:=mode=="replay"
 var audible:=mode=="flight" or playback
 audio.tick(dt,audible and (armed or playback),replay.throttle if playback else quad.throttle,replay.airspeed if playback else quad.linear_velocity.length(),kvn,settings.volume*(.65 if playback else 1.))
 convoy.sound(dt,audible,replay.position if playback else quad.position,settings.volume)
 if mode=="intro":
  clock+=dt
  var aspect:=get_viewport().get_visible_rect().size.aspect()
  var d:=maxf(.54,1.016/aspect)
  d*=1.+.26*absf(sin(deg_to_rad(view_pitch)))
  model.position=Vector3(d*aspect*.164,d*.101+sin(clock*1.65)*.004,-d)
  var azimuth:float=(218 if kvn else 146)+sin(clock*.65)*5+view_spin
  var pitch:float=(31 if kvn else 23)+view_pitch
  model.basis=Basis(Vector3.RIGHT,deg_to_rad(pitch))*Basis(Vector3.UP,deg_to_rad(azimuth))*(.428 if kvn else .87)
 elif mode=="flight":
  var p:=quad.get_global_transform_interpolated().origin
  flow=lerpf(flow,smoothstep(3.,35.,ground_speed),1.-exp(-dt*5.5))
  _optics()
  course.tick(p)
  if foot_active:pilot_body.visible=p.distance_squared_to(player.position+Vector3.UP*player.EYE)>1.44
  for i in convoy.cars.size():
   if not convoy.burnt[i]:
    convoy.cars[i].set_dust((convoy.speed[i]/convoy.MAX_SPEED)*(1. if convoy.route[i]==1 else .34))
  if kvn:fiber.tick(p+quad.basis.z*.18,pov.global_position)
 elif mode=="impact":
  impact_time+=dt
  if impact_time>=.55:show_replay()
 elif mode=="replay":
  replay.seek(replay.elapsed+dt,dt)
  course.tick(replay.position)
  if kvn:fiber.tick(replay.position+replay.basis.z*.19,observer.position)
  if replay.elapsed>=replay.duration:observe()
 elif mode=="observer":
  impact_time+=dt
  replay.after(impact_time,hit_at)
  blast.tick(dt)
  if impact_time>=3.65:finish_view()
 elif mode=="down":
  impact_time+=dt
  scouts.aftermath(dt)
  village.damage.tick(dt)
  observer.position=shot_origin+shot_pullback*(1.-exp(-impact_time*1.1))
  if blast.on_house:
   var reveal:=smoothstep(1.12,2.52,impact_time)
   observer.fov=65.-reveal*26.
   observer.look_at(shot_center.lerp(hit_at,reveal*.89))
  blast.tick(dt)
  if impact_time>3.1:skip_view()
 elif mode=="crash" and mission==-1 and not in_settings:
  relaunch-=dt
  if relaunch<=0.:sortie()
 ultra.sync()
 ui.queue_redraw()
