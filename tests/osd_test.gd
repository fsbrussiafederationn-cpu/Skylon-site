extends SceneTree
# Test OSD, profiles and search transitions, including input with three simultaneous touches.
var game
var ui
var fails:=0
func _initialize():
 call_deferred("_test")
func check(b:bool,what:String):
 if not b:fails+=1
 print("PASS " if b else "FAIL ",what)
func frames(n:int):
 for i in n:await process_frame
func tap(key:String):
 if not ui.buttons.has(key):
  check(false,"Missing "+key)
  return
 var p:Vector2=ui.buttons[key].get_center()*ui.scale_ui
 ui.touch(101,p,1)
 ui.touch(101,p,-1)
func clean_layout():
 for k in ui.hud.readouts:
  var r:Rect2=ui.hud.readouts[k]
  if not Rect2(-1,-1,ui.w+2,ui.h+3).encloses(r):
   print("Clipping ",k,r)
   return false
  for obstacle in ui.hud.exclusion:
   if obstacle.intersects(r):
    print("Occlusion ",k,r,obstacle)
    return false
 return true
func _test():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 ui=game.ui
 await frames(4)
 for is_kvn in [false,true]:
  game.intro()
  game.select_drone(is_kvn,false)
  for key in game.DEFAULTS:game.settings[key]=game.DEFAULTS[key]
  game.on_ground=false
  game.apply_settings()
  await frames(3)
  var shapes:=[]
  for n in 3:
   var mesh=game.pods[int(is_kvn)].get_node("Fairing").mesh
   shapes.append(mesh.get_aabb().size)
   tap("pod_next")
   await frames(2)
  check(game.skin==0 and shapes[0]!=shapes[1] and shapes[1]!=shapes[2] and shapes[2]!=shapes[0],"Distinct selectable models")
  tap("pod_prev")
  check(game.skin==2,"Reverse selector wraps")
  tap("free")
  check(game.armed and game.flight_seconds==0 and game.mah==0 and game.voltage>24.,"Flight reset")
  await frames(9)
  check(ui.hud.kvn_style==is_kvn and ui.hud.readouts.has("link: on")==is_kvn,"Automatic OSD")
  check(clean_layout() and ui.buttons.has_all(["arm","restart","acro","pause"]),"Fields clear of buttons")
  if is_kvn:
   check(ui.hud.readouts.has_all(["ACRO","4.1V","SN: 618792885","БПЛА","Пульт","НСУ","Запись","Вкл. тепл.","Станд.","Тепл. Загр."]),"KVN status and voltage")
  else:
   check(ui.hud.readouts.has_all(["ACRO","-40","2:100","-o-"]),"FPV digital signal and sight")
  check(game.pitch_angle< -30. and game.quad.throttle>.4,"Live attitude and throttle")
  var start:float=game.voltage
  await frames(75)
  check(game.mah>2. and game.current_amps>5. and game.voltage<start and game.flight_seconds>1.,"Live energy, time and voltage")
  tap("pause")
  var spent:float=game.mah
  var seconds:float=game.flight_seconds
  await frames(4)
  check(game.mah==spent and game.flight_seconds==seconds and game.mode=="pause","Pause holds counters")
  tap("resume")
  await frames(3)
  var l:Vector2=ui.left_center*ui.scale_ui
  var r:Vector2=ui.right_center*ui.scale_ui
  ui.touch(2,l,1)
  ui.touch(3,r+Vector2(45,0),1)
  tap("arm")
  await frames(3)
  check(not game.armed and ui.fingers.is_empty() and game.quad.throttle==0. and game.quad.axes==Vector3.ZERO,"ARM releases both sticks")
  tap("arm")
  check(game.armed and ui.left.y==0.,"Rearm without throttle jump")
  tap("restart")
  check(game.mah==0. and game.flight_seconds==0. and game.armed and game.distance_flown==0.,"New resets timer and battery")
  await frames(4)
  tap("acro")
  await frames(2)
  check(game.in_settings and game.mode=="pause" and ui.tab==0,"Acro opens rates while paused")
  tap("close_save")
  await frames(2)
  tap("resume")
  await frames(4)
  game.home+=Vector3(1200.,0.,0.)
  await frames(49)
  if is_kvn:
   check(game.link_on and game.signal_level==1. and game.lens.get_shader_parameter("noise_level")==0.,"Fiber immune to distance")
   game.distance_flown=game.SPOOL_LENGTH
   await frames(3)
   check(not game.link_on and game.mode=="crash","Fiber exhausted")
  else:
   check(game.lq<70 and game.rssi< -60 and game.lens.get_shader_parameter("noise_level")>.2,"Signal loss follows distance")
  game.intro()
  await frames(3)
  tap("search")
  await frames(4)
  check(game.mission==game.SEARCH and game.mode=="flight" and game.village.visible and game.scouts.total==12 and game.convoy.cars.is_empty(),"Search mode activation")
  await frames(320)
  check(game.mode=="flight" and game.scouts.found<=2,"Straight pass still requires player search")
  var t:float=game.scouts._time
  game.pause()
  await frames(7)
  check(game.scouts._time==t,"Pause freezes actors")
  game.resume()
  game._crash("Дрон сбит")
  await frames(4)
  check(game.mode=="down" and game.blast.visible and game.blast._style==2 and game.observer.current,"Search crash and selected FX")
  tap("skip")
  await frames(3)
  check(game.mode=="crash","Down to crash menu")
  var known:int=game.scouts.found
  tap("start")
  await frames(3)
  check(game.mode=="flight" and game.scouts.found==known and game.pov.current and game.scouts.danger==0.,"Search progress retained, danger reset")
  game.scouts.found=game.scouts.total
  await frames(4)
  check(game.mode=="flight","Discovering everyone does not stop the flight")
  tap("pause")
  await frames(3)
  tap("search_result")
  await frames(3)
  check(game.mode=="result" and not paused,"Optional search results from pause")
  tap("home")
  await frames(2)
  check(game.mode=="intro" and not game.village.visible and not game.course.village_active and not game.scouts.visible,"Home restores normal map")
 game.select_drone(false,false)
 check(game.skin==2,"Drone-specific choice retained")
 await frames(40)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
