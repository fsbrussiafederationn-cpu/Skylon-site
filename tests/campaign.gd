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
func test_sortie(id:int,slot:int):
 await frames(39)
 check(game.mode=="flight" and game.mission==id,"Launch "+str(id))
 var traffic=game.convoy
 var count:int=traffic.remaining()
 var gone:=false
 var lever:float=[25.,33.,60.,35.][id]
 await steer(lever)
 var active_view:=false
 for i in 1260:
  await frames(1)
  if game.mode=="impact":gone=true
  if game.mode=="observer":active_view=game.observer.current and game.blast.visible
  if game.mode in ["crash","result"]:break
 print("Round ",id,". ",game.mode," ",game.reason," ",game.hit_index," ",game.flight_seconds," ",game.quad.position)
 check(game.mode=="result" and game.hit_index==slot and active_view,"Success, destruction and camera "+str(id))
 check(gone==game.kvn,"Video loss indicator matches profile")
 check(traffic.remaining()==count-1 and traffic.burnt[slot] and traffic.cars[slot]._wreck,"Wreck kept in scene")
 if game.mode!="result":return false
 game.ui.action("next")
 return true
func _test():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 await frames(4)
 for is_kvn in [false,true]:
  game.intro()
  game.select_drone(is_kvn,false)
  game.ui.action("spawn1")
  game.ui.action("mission0")
  game.ui.action("start")
  await frames(12)
  check(game.quad.position.y<.08 and game.mode=="flight" and game.quad.throttle==0.,"Ground start")
  game.intro()
  game.ui.action("spawn0")
  game.completed=0
  game.ui.action("start")
  for n in 4:
   if not await test_sortie(n,0):break
   if n==3:
    check(game.convoy.remaining()==1 and game.convoy.burnt[0],"Column keeps first wreck")
    if not await test_sortie(3,1):break
  check(game.completed==15 and game.mode=="intro","Campaign complete")
  game.intro()
  game.begin(0)
  await frames(360)
  check(game.mode=="flight" and game.hit_index==-1 and not game.convoy.burnt[0],"No automatic win on pass")
  game.ui.action("pause")
  var p:Vector3=game.convoy.cars[0].position
  await frames(5)
  check(game.convoy.cars[0].position==p,"Traffic paused")
  game.ui.action("resume")
  game.ui.action("restart")
  await frames(5)
  check(game.mode=="flight" and game.flight_seconds<.2,"Restart")
  game.intro()
 await frames(44)
 OS.delay_msec(300)
 await frames(8)
 print("Failures: ",failed)
 quit(failed)
