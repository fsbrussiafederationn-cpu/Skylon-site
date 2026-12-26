extends SceneTree
# Automated UI regression test for Godot --fixed-fps 60. Isolate XDG_DATA_HOME.
var game
var failed:=0
func _initialize():
 call_deferred("_test")
func check(b:bool,what:String):
 print("PASS " if b else "FAIL ",what)
 if not b:failed+=1
func frames(n):
 for i in n:await process_frame
func steer(change:float):
 var p:Vector2=game.ui.left_center
 game.ui.touch(9,p,1)
 for n in 4:
  game.ui.touch(9,p+Vector2(0,change*(n+1)*.25),0)
  await frames(1)
 game.ui.touch(9,p+Vector2(0,change),-1)
func _test():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 await frames(4)
 for is_kvn in [true,false]:
  game.intro()
  game.select_drone(is_kvn,false)
  game.ui.action("spawn0")
  game.ui.action("free")
  await frames(39)
  var fleet=game.convoy
  var replay=game.replay
  var first=fleet.generation[0]
  check(game.mode=="flight" and game.mission==-1 and fleet.remaining()==2 and game.destroyed==0,"Two vehicles and fresh score")
  await steer(25.)
  for i in 550:
   await frames(1)
   if game.mode=="replay":break
  check(game.mode=="replay" and game.destroyed==1 and game.hit_index==0,"Actual flight into replay")
  if game.mode!="replay":continue
  check(replay.visible and replay.subject.visible and replay.rotors.size()==4 and game.observer.current,"Player aircraft and chase camera")
  check(is_equal_approx(replay.duration,5.) and replay.count==replay.capacity and replay.head>0,"Last 5 seconds after wrapping the buffer")
  check(absf(fleet.speed[0]*3.6-60.)<.1,"Engine audio follows recorded speed before acceleration")
  var start:Vector3=replay.position
  var car:Vector3=fleet.cars[0].position
  await frames(120)
  check(start.distance_to(replay.position)>35. and car.distance_to(fleet.cars[0].position)>25.,"Recorded motion of aircraft and traffic")
  check(game.observer.is_position_in_frustum(replay.position) and game.observer.is_position_in_frustum(fleet.cars[0].position+Vector3.UP),"Both in shot")
  check(replay.position.distance_to(replay.pilot[replay._pair(replay.elapsed*replay.hz)].origin)<.5,"Drone moving according to sampled positions")
  await frames(176)
  check(game.mode=="replay" and replay.elapsed>4.8,"Replay has not ended early")
  await frames(6)
  check(game.mode=="observer" and game.blast.visible and not replay.visible and fleet.burnt[0],"Observer shot after 5s")
  check(fleet.cars[0].position.distance_to(game.hit_at)<.05,"Explosion at recorded position")
  await frames(228)
  check(game.mode=="flight" and game.destroyed==1 and game.record>=1,"Automatic takeoff and retained score")
  check(fleet.remaining()==2 and fleet.generation[0]!=first and not fleet.cars[0]._wreck,"Fresh vehicle")
  game._crash("Test")
  await frames(160)
  check(game.mode=="flight" and game.destroyed==1 and fleet.remaining()==2,"Auto recovery after crash")
  game.ui.action("restart")
  await frames(75)
  check(game.destroyed==1 and game.mode=="flight","Manual restart retains score")
  game.hit(0)
  await frames(35)
  check(game.mode=="replay" and replay.duration>1. and replay.duration<1.5,"Short flights replay in full")
  game.skip_view()
  check(game.mode=="observer" and fleet.burnt[0],"Skip to explosion")
  game.skip_view()
  await frames(3)
  check(game.mode=="flight" and game.destroyed==2 and game.record>=2 and fleet.remaining()==2,"Next life and cumulative score")
  game.intro()
  await frames(4)
  check(game.mode=="intro" and not replay.active,"Exit and clear replay")
 await frames(44)
 OS.delay_msec(300)
 await frames(8)
 print("Failures: ",failed)
 quit(failed)
