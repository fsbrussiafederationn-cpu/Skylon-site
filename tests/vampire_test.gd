extends SceneTree
# Один и тот же полёт через радиотень выполняется на разных профилях.
var g
var u
var failures:=0
func _initialize():call_deferred("_test")
func frames(n:=2):
 for i in n:await process_frame
func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:failures+=1

func tap(key:String):
 if not u.buttons.has(key):
  check(false,"Missing button "+key)
  return
 var p:Vector2=u.buttons[key].get_center()*u.scale_ui
 u.touch(4,p,1)
 u.touch(4,p,-1)
 await frames()

func behind_shelter():
 var bunker:Vector3=g.course.bunker_position()
 g.home=bunker+Vector3(0,0,-12.)
 g.quad.position=bunker+Vector3(0,1.9,12.)
 g.last_position=g.quad.position
 g.quad.airborne(g.quad.position,0.,0.)
 u.left.y=.40
 g.los_count=23
 await frames(20)

func clean_signal()->bool:
 return g.mode=="flight" and g.link_on and g.signal_level==1. and g.occlusion==0. and g.lost_time==0. and g.lens.get_shader_parameter("noise_level")==0.

func cards_fit()->bool:
 var cards=u.hud.vampire.cards
 if cards.size()!=3:return false
 for rect in cards:
  if not Rect2(0.,0.,u.w,u.h).encloses(rect):return false
  for key in u.buttons:
   if key!="route_map" and rect.intersects(u.buttons[key]):return false
  for center in [u.left_center,u.right_center]:
   if rect.intersects(Rect2(center,Vector2.ZERO).grow(u.radius+19)):return false
 return true

func dashboard():
 check(g.settings.vampire_osd and u.hud.vampire.cards.size()==3 and u.buttons.has("route_map"),"Vampire instruments visible")
 g.quad.rotation.y=-PI/2.
 await frames()
 var view=u.hud.vampire
 check(is_equal_approx(view.heading,90.) and view.altitude>0. and is_equal_approx(view.home_distance,g.quad.position.distance_to(g.home)),"OSD uses scene heading, altitude and range")
 g.quad.rotation.y=0.
 await tap("hud_switch")
 var cfg:=ConfigFile.new()
 check(cfg.load("user://acro.cfg")==OK and cfg.get_value("vampire","vampire_osd",true)==false and not g._load_profile(cfg,"vampire").vampire_osd,"Saved Vampire OSD preference")
 check(view.cards.is_empty() and not u.buttons.has("route_map") and u.buttons.has("drop") and u.buttons.has("hover"),"Hidden instruments preserve controls")
 await tap("hud_switch")
 u.set_anchors_preset(Control.PRESET_TOP_LEFT)
 for aspect in [4./3.,16./9.,18./9.,19.5/9.,20./9.,2800./1280.,21./9.]:
  u.size=Vector2(maxf(1280.,720.*aspect),maxf(720.,1280./aspect))
  var fits:=true
  for preset in [[78.,-55.,-28.],[114.,0.,0.],[149.,112.,112.]]:
   g.settings.radius=preset[0]
   g.settings.offset_x=preset[1]
   g.settings.offset_y=preset[2]
   await frames(3)
   fits=fits and cards_fit()
  check(fits,"Vampire cards clear of controls at %.3f"%aspect)
 u.size=Vector2(1280,720)
 for k in ["radius","offset_x","offset_y"]:g.settings[k]=g.DEFAULTS[k]
 await frames(3)

func _test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 u=g.ui
 await frames(4)
 await tap("vampire")
 g.settings.tilt=24.
 g.settings.mission_tilt=32.
 g.settings.search_tilt=14.
 g.on_ground=false
 g.workshop.mount(8)
 await tap("free")
 check(g.lift.held and g.replay.controls[0].y==0.,"Hover starts at rest")
 await dashboard()
 await behind_shelter()
 check(clean_signal() and g.los_count==0,"No radio shadow in hover")
 await tap("hover")
 check(g.quad.enabled and is_equal_approx(g.pov.rotation_degrees.x,24.),"Endless Acro angle")
 g.home=Vector3(-3400,0,3500)
 g.distance_flown=52000.
 g.signal_level=0.
 g.lost_time=1.2
 g.occlusion=.38
 await frames(165)
 check(clean_signal() and not g.kvn and g.distance_flown>50000.,"Acro stays connected outside FPV range and beyond KVN stock")
 await tap("pause")
 await tap("resume")
 check(clean_signal(),"Resume without noise")
 g.intro()
 g.begin(0)
 await frames()
 await tap("hover")
 check(is_equal_approx(g.pov.rotation_degrees.x,32.),"Mission Acro angle")
 g.intro()
 g.begin(g.SEARCH)
 await frames()
 await tap("hover")
 check(is_equal_approx(g.pov.rotation_degrees.x,14.),"Search Acro angle")
 await tap("down_cam")
 check(is_equal_approx(g.pov.rotation_degrees.x,-89.),"Downward view overrides saved angle")
 await tap("hover")
 await tap("route_map")
 check(g.lift.map_visible and not u.buttons.has("arm") and not u.buttons.has("drop"),"Chart replaces flight controls")
 var point:Vector2=u.buttons.chart.get_center()+Vector2(12.,-55.)
 u.touch(1,point*u.scale_ui,1)
 u.touch(1,point*u.scale_ui,-1)
 var keep:Vector2=g.lift.mark
 await tap("pause")
 check(g.mode=="pause" and u.buttons.has("resume"),"Pause from map")
 var key:=InputEventKey.new()
 key.keycode=KEY_SPACE
 key.pressed=true
 u._input(key)
 await frames()
 check(g.mode=="flight" and g.lift.map_visible and g.lift.mark==keep,"Space restores chart and selection")
 await tap("pad")
 var gas:Vector2=u.left_center*u.scale_ui
 u.touch(3,gas,1)
 u.touch(3,gas-Vector2(0,98),0)
 check(g.lift.flying and is_equal_approx(u.left.y,.40) and not u.fingers.has(3),"Autopilot ignores gas drags")
 await frames(64)
 var idx:int=posmod(g.replay.head-1,g.replay.capacity)
 check(g.replay.controls[idx].y>0. and is_equal_approx(g.replay.controls[idx].y,g.lift.speed),"Replay records hover travel speed")
 g.home=Vector3(3911.,0.,-3800.)
 await frames(460)
 check(clean_signal() and not g.lift.flying and g.lift.held,"No link loss on automatic travel")
 var pos:Vector3=g.quad.position
 await frames(60)
 check(pos.distance_to(g.camp.PAD)<2. and pos.is_equal_approx(g.quad.position),"Aircraft stays over H after arrival")
 u.touch(3,gas,-1)
 g.mah=g.BATTERY_MAH
 await frames()
 check(g.mode=="crash" and g.reason=="Батарея разряжена","Battery still ends the flight")
 g.intro()
 g.select_drone(true)
 g.begin(-1)
 g.distance_flown=g.SPOOL_LENGTH
 await frames()
 check(g.mode=="crash" and g.reason=="Катушка закончилась","Fiber limit retained")
 g.intro()
 g.select_drone(false)
 g.begin(-1)
 await behind_shelter()
 check(g.occlusion>.1 and g.lens.get_shader_parameter("noise_level")>.06,"FPV keeps radio shadow and visual noise")
 g.home=Vector3(-3400,0,3500)
 await frames(124)
 check(g.mode=="crash" and g.reason=="Потеря сигнала","FPV still loses distant signal")
 g.intro()
 await frames(36)
 g.queue_free()
 await frames(3)
 OS.delay_msec(300)
 print("Failures: ",failures)
 quit(failures)
