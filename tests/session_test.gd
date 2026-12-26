extends SceneTree
# Each test process has a private user:// directory (scripts/test.sh).
var g
var failures:=0
func _initialize():call_deferred("_test")
func frames(n:=3):
 for i in n:await process_frame
func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:failures+=1

func _menu_fits()->bool:
 var ui=g.ui
 var area:=Rect2(ui.hud.inset,0.,ui.w-2*ui.hud.inset,ui.h-ui.hud.bottom)
 for key in ui.buttons:
  var rect:Rect2=ui.buttons[key]
  if not area.encloses(rect):return false
  for other in ui.buttons:
   if other!=key and rect.intersects(ui.buttons[other]):return false
 return ui.buttons.has_all(["pod","mission3","fpv","kvn","spawn0","spawn1","start","foot","search","free"])

func _test():
 var cfg:=ConfigFile.new()
 cfg.set_value("pilot","roll",585.)
 cfg.set_value("pilot","volume",4.)
 cfg.set_value("pilot","quality",12)
 cfg.set_value("pilot","skin",-23)
 cfg.set_value("pilot","fps",-1)
 cfg.set_value("pilot","radius","broken")
 cfg.set_value("kvn","quality",1)
 cfg.set_value("kvn","tilt",25.)
 cfg.set_value("kvn","counter",false)
 cfg.set_value("free","revision",5)
 cfg.set_value("free","record",12)
 cfg.set_value("campaign","completed",3)
 cfg.save("user://acro.cfg")
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 check(g.quality==2 and g.skin==0 and Engine.max_fps==60,"Invalid options restore their own defaults")
 check(g.settings.radius==g.DEFAULTS.radius and g.settings.volume<=1.,"Invalid slider data uses a safe range")
 check(g.settings.roll==585. and g.completed==3 and g.record==12,"Unrelated pilot data and progress retained")
 var ui=g.ui
 ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
 for aspect in [4./3.,16./9.,20./9.,21./9.]:
  ui.size=Vector2(maxf(1280,720.*aspect),maxf(720,1280./aspect))
  await frames()
  check(_menu_fits(),"Menu targets at aspect %.2f"%aspect)
 ui.action("kvn")
 check(g.quality==1 and g.settings.tilt==25.,"Switch profile retains valid options")
 await frames()
 ui.touch(71,Vector2(ui.w*.68,220.),1)
 g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
 check(ui.fingers.is_empty(),"Focus loss clears menu drag")
 g._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
 ui.action("search")
 await frames()
 var visible_fps=false
 for s in ui.hud.readouts:
  if s.contains("FPS"):visible_fps=true
 check(not visible_fps,"Counter off hides both KVN FPS fields")
 var saved:float=ui.left.y
 ui.touch(2,ui.right_center+Vector2.RIGHT*32.,1)
 g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
 await frames()
 check(g.mode=="pause" and ui.right==Vector2.ZERO and ui.fingers.is_empty(),"Flight paused, sticks released")
 g._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
 check(g.mode=="pause","Regaining focus requires explicit resume")
 ui.action("resume")
 await frames()
 check(g.mode=="flight" and ui.left.y==saved,"Acro throttle retained on resume")
 g.intro()
 g.begin(0)
 g.flight_seconds=110.1
 await frames()
 check(not g.settings.markers and ui.hud.readouts.has("Осталось  10 с"),"Mission deadline visible with markers off")
 g.intro()
 await frames(44)
 OS.delay_msec(300)
 print("Failures: ",failures)
 quit(failures)
