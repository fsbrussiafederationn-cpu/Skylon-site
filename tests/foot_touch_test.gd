extends SceneTree
# Run with --fixed-fps 60 --resolution 520x240 and a graphical display.
# Use the same scaled screen touch and drag events as Android.
var g
var u
var failures:=0
var frame_count:=0

func _initialize():call_deferred("_test")
func _process(_dt):
 frame_count+=1
 if frame_count>860:
  print("FAIL test watchdog")
  quit(1)
 return false
func frames(n:=2):
 for i in n:await process_frame
func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:failures+=1

func finger(id:int,p:Vector2,phase:int):
 var e
 if phase==0:e=InputEventScreenDrag.new()
 else:
  e=InputEventScreenTouch.new()
  e.pressed=phase==1
  e.canceled=phase< -1
 e.index=id
 e.position=Vector2(p.x*root.size.x/u.w,p.y*root.size.y/u.h)
 Input.parse_input_event(e)
 Input.flush_buffered_events()

func tap(k:String):
 if not u.buttons.has(k):
  check(false,"Missing button "+k+" in "+str(u.buttons.keys()))
  return
 var pt:Vector2=u.buttons[k].get_center()
 finger(4,pt,1)
 finger(4,pt,-1)
 await frames()

func layout(keys:Array)->bool:
 var screen:=Rect2(0,0,u.w,u.h)
 for a:String in keys:
  if not u.buttons.has(a) or not screen.encloses(u.buttons[a]):return false
  for b:String in keys:
   if not u.buttons.has(b) or (a!=b and u.buttons[a].intersects(u.buttons[b])):return false
 return true

func finish_action(ticks:int):
 RenderingServer.render_loop_enabled=false
 await frames(ticks)
 RenderingServer.render_loop_enabled=true
 await frames(3)

func _test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 u=g.ui
 await frames(4)
 await tap("foot")
 check(g.mode=="foot" and g.player.cam.current,"Touch menu opens first-person camera")
 var p=g.player
 var field:=["pause","launch","bag","left","right","aim","sprint","fire","reload","throw"]
 check(layout(field),"Foot buttons fit, no overlap")
 var fire:Vector2=u.buttons.fire.get_center()
 var stick:Vector2=u.left_center
 var look:=Vector2(u.w*.6,u.h*.5)
 var start:Vector3=p.position
 var neutral:=Vector2(u.w*.39,u.h*.61)
 finger(0,neutral,1)
 check(p.stick==Vector2.ZERO,"Touch away from the stick cannot move the player")
 finger(0,neutral,-1)
 finger(0,stick,1)
 finger(0,stick+Vector2.UP*96,0)
 finger(1,look,1)
 finger(1,look+Vector2(45,-25),0)
 finger(2,fire,1)
 await frames(10)
 check(p.position.distance_to(start)>.12 and p.yaw<0. and p.pitch>0. and p.ammo<29 and p.firing,"Three touches move, look and hold fire")
 var yaw:float=p.yaw
 finger(1,fire,-1)
 finger(2,fire+Vector2(-28.,0.),0)
 check(p.yaw>yaw and p.firing,"Drag on fire adjusts camera, independent of released swipe")
 finger(2,look,-1)
 check(not p.firing and p.stick.y<-.9,"Release fire outside button keeps movement")
 finger(2,fire,1)
 finger(0,stick,-2)
 check(p.stick==Vector2.ZERO and not p.firing and u.foot_ui.held.is_empty(),"Touch cancellation clears movement and automatic fire")
 await tap("left")
 check(p.lean== -1,"Left lean")
 await tap("right")
 check(p.lean==1,"Right lean")
 await tap("right")
 await tap("sprint")
 check(p.lean==0 and p.sprint,"Tap again centres view, sprint enabled")
 await tap("aim")
 check(not p.sprint and p.aiming,"Aim exits sprint")
 finger(1,stick+Vector2.RIGHT*72.,1)
 await finish_action(8)
 await tap("bag")
 var bag_position:Vector3=p.position
 check(p.inventory and p.stick==Vector2.ZERO and layout(["bag","leg","arm","kit","strap","tourniquet"]),"Inventory captures input, visible controls")
 finger(1,stick,-1)
 await tap("leg")
 check(p.leg,"Leg selected")
 await tap("arm")
 check(not p.leg,"Arm selected")
 await tap("kit")
 check(p.inventory and p.kit==1 and not p.message.is_empty(),"Full health feedback preserves kit")
 await tap("bag")
 await finish_action(8)
 check(p.position==bag_position,"Closing inventory does not restart a released movement")
 finger(1,stick+Vector2.RIGHT*72.,1)
 await finish_action(8)
 await tap("pause")
 var paused_position:Vector3=p.position
 check(g.mode=="pause" and p.stick==Vector2.ZERO and not p.firing,"Pause releases controls")
 finger(1,stick,-1)
 await tap("resume")
 await finish_action(8)
 check(p.position==paused_position,"Resuming with no touch keeps player at paused position")
 check(g.mode=="foot" and layout(field),"Restore foot HUD")
 await tap("reload")
 check(p.action=="reload","Touch on ammo starts reload")
 finger(0,stick+Vector2.UP*96,1)
 await tap("bag")
 check(not p.inventory and p.stick.y<-.9,"Unavailable bag during reload keeps active movement")
 await tap("launch")
 check(p.action=="reload" and p.stick.y<-.9,"Unavailable launch during reload keeps active movement")
 finger(0,stick,-1)
 await finish_action(105)
 check(p.ammo==30 and p.mags==3,"One magazine consumed")
 p.hp=20.
 await tap("bag")
 await tap("kit")
 check(p.action=="kit" and not p.inventory,"Kit starts from inventory")
 await finish_action(164)
 check(p.hp==90. and p.kit==0,"Kit heals 70")
 await tap("sprint")
 finger(1,stick+Vector2.UP*96,1)
 await finish_action(18)
 var takeoff_position:Vector3=p.position
 await tap("launch")
 finger(1,stick,-1)
 check(p.action=="launch","Launch starts")
 await finish_action(60)
 check(g.mode=="flight" and u.buttons.has("restart") and g.pov.current,"FPV inputs replace foot inputs")
 check(g.home.distance_to(takeoff_position)<.01,"Launch during sprint stays at the position of the tap")
 await tap("restart")
 check(p.position==takeoff_position,"Operator stays put on return")
 check(g.mode=="foot" and p.cam.current and not p.inventory and layout(field),"Return to player after flight")
 await tap("pause")
 await tap("home")
 check(g.mode=="intro" and not g.foot_active,"Return to main menu")
 await finish_action(44)
 OS.delay_msec(300)
 print("Failures: ",failures)
 quit(failures)
