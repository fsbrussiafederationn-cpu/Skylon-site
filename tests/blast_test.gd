extends SceneTree
# Godot --headless --fixed-fps 60 --script tests/blast_test.gd
# Exercise the same RigidBody3D contact and deferred crash signal as a real flight.
var game
var fails:=0
var floor_crashes:=0

func _initialize():
 call_deferred("_test")

func check(ok:bool,label:String):
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",label)

func frames(n:int):
 for i in n:await process_frame

func place_body(at:Vector3):
 # Allow the game's regular physics integration and collision tests to run.
 game.ui.clear()
 game.quad.reset_flight()
 game.quad.position=at
 game.last_position=at
 game.quad.reset_physics_interpolation()
 game.quad.enabled=true

func wait_impact():
 for i in 90:
  if game.mode!="flight":return
  await process_frame

func ground_drop(kvn:bool):
 game.intro()
 game.select_drone(kvn,false)
 game.on_ground=false
 game.begin(game.SEARCH)
 var scouts=game.scouts
 var actor=scouts.actors[0]
 var start:Vector3=actor.position
 var before:=floor_crashes
 check(scouts.eliminated==0 and not scouts.seen[0],"Clean search round "+("KVN" if kvn else "FPV"))
 # The body lands clear of the NPC's collision volume. No camera identification.
 place_body(start+Vector3(1.95,.86,0))
 await wait_impact()
 check(floor_crashes==before+1 and game.mode=="down" and game.hit_at.y<.2,"Ground impact fires once")
 var gap:=Vector2(game.hit_at.x-actor.position.x,game.hit_at.z-actor.position.z).length()
 check(gap>1. and gap<2.5 and game.blast.visible,"Near miss on the ground causes visible explosion")
 check(game.last_hits==1 and scouts.eliminated==1 and scouts.down[0] and actor.fallen,"Nearby NPC defeated without direct contact")
 var high:float=actor.helmet.global_position.y
 await frames(70)
 check(actor.helmet.global_position.y<high-.45,"Fall animates during observer shot")
 check(scouts.eliminated==1 and scouts.down.count(true)==1,"Animation does not score a second hit")
 game.skip_view()
 check(game.mode=="crash","Continue to sortie menu")
 var rested:Transform3D=actor.helmet.global_transform
 game.retry()
 await frames(10)
 check(game.mode=="flight" and game.last_hits==0 and scouts.eliminated==1 and scouts.down[0],"Next sortie keeps score and clears per-flight tally")
 check(actor.fallen and actor.helmet.global_transform.is_equal_approx(rested),"Downed actor stays still across sorties")
 var here:Vector3=actor.position+Vector3.UP*.8
 check(scouts.contact(here-Vector3.RIGHT,here+Vector3.RIGHT)==-1,"Downed actor no longer triggers another crash")
 check(scouts.blast_at(here)==0 and scouts.eliminated==1,"Same location cannot score twice")
 game.begin(game.SEARCH)
 check(scouts.eliminated==0 and not scouts.down.has(true) and not actor.fallen and actor.position.is_equal_approx(start),"New round restores actor and score")

func _test():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 await frames(4)
 game.quad.crashed.connect(func():floor_crashes+=1)
 for kvn in [false,true]:await ground_drop(kvn)
 var scouts=game.scouts
 var point:Vector3=scouts.actors[0].position+Vector3.UP*.85
 place_body(point)
 var before:=floor_crashes
 await wait_impact()
 check(game.mode=="down" and game.last_hits==1 and scouts.down[0] and floor_crashes==before,"Direct NPC contact is distinct from ground impact")
 game.skip_view()
 game.retry()
 check(scouts.down[0] and scouts.actors[0].fallen,"Immediate skip preserves defeat")
 game.begin(game.SEARCH)
 place_body(Vector3(game.course.SEARCH_START.x,.86,game.course.SEARCH_START.z))
 await wait_impact()
 check(game.mode=="down" and floor_crashes==before+1 and game.last_hits==0 and scouts.eliminated==0,"Distant ground explosion leaves NPCs active")
 game.skip_view()
 game.begin(game.SEARCH)
 point=scouts.actors[0].position+Vector3.UP*.85
 scouts.blast_at(point+Vector3.RIGHT*5.05)
 check(not scouts.down[0],"Just outside the arcade boundary")
 scouts.blast_at(point+Vector3.RIGHT*4.95)
 check(scouts.down[0],"Just inside the arcade boundary")
 game.begin(game.SEARCH)
 place_body(point+Vector3.RIGHT*1.9)
 game.distance_flown=game.SPOOL_LENGTH
 await wait_impact()
 check(game.mode=="crash" and game.last_hits==0 and scouts.eliminated==0 and not game.blast.visible,"Depleted fiber near an NPC does not cause a blast")
 game.begin(game.SEARCH)
 # Prepare a last-actor scenario through the same score path as earlier hits.
 for i in range(1,scouts.total):
  scouts.blast_at(scouts.actors[i].position+Vector3.UP*.8,i)
  scouts.settle()
 place_body(point)
 await wait_impact()
 check(game.mode=="down" and game.last_hits==1 and scouts.eliminated==scouts.total and scouts.found==scouts.total,"Final NPC tallied before observer finishes")
 game.skip_view()
 await frames(3)
 check(game.mode=="result" and not game.quad.enabled and not game.blast.visible,"Last hit reaches search result instead of crash menu")
 game.intro()
 await frames(48)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
