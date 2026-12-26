extends SceneTree
# Exercise the same search, crash and restart actions as the touch controls.
var g
var fails:=0

func _initialize():call_deferred("_test")
func check(ok:bool,what:String):
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",what)
func frames(n:int):
 for i in n:await process_frame

func check_start(ground:bool,label:String):
 var p:Vector3=g.quad.position
 var at:Vector3=g.course.SEARCH_START
 if ground:at.y=g.Flight.START.origin.y
 var forward:Vector3=-g.quad.basis.z
 forward.y=0.
 check(g.mode=="flight" and g.mission==g.SEARCH and p.is_equal_approx(at)
  and g.home.is_equal_approx(Vector3(p.x,0.,p.z)) and forward.normalized().is_equal_approx(Vector3.FORWARD),label+" position, home and heading")
 var nearest:=INF
 for h:Vector3 in g.village.houses:
  nearest=minf(nearest,Vector2(h.x-p.x,h.z-p.z).length())
 check(is_finite(nearest) and nearest>=600.,label+" nearest of %d houses %.1f m away"%[g.village.houses.size(),nearest])
 check(not g.course.blocked(p) and not g.village.blocked(p),label+" clear spawn")

func check_clearing(level:int):
 var start:Vector3=g.quad.position
 var trees:={}
 # The collision grid may contain four references to the same tree.
 for cell:Array in g.course._close.values():
  for tree:Vector4 in cell:
   var delta:=Vector2(tree.x-start.x,tree.y-start.z)
   if delta.length()<35.:trees[delta]=true
 var left:=0
 var right:=0
 for delta:Vector2 in trees:
  if delta.x<0.:left+=1
  else:right+=1
 var label:="Quality %d "%g.quality
 check(level==g.quality and left>=20 and right>=20,label+"trees within 35 m on each side (%d / %d)"%[left,right])
 # Cross tile boundaries with the same streaming updates as in the game.
 var clear:=true
 for i in range(341):
  var at:=start+Vector3.FORWARD*(i*.25)
  g.course.tick(at)
  for j in range(-6,7):
   var sample:=at+Vector3.RIGHT*(j*.5)
   if g.course.blocked(sample) or g.village.blocked(sample):
    clear=false
    print("Blocked at ",sample)
    break
  if not clear:break
 check(clear,label+"first 85 m clear at y=%.2f"%start.y)
 g.course.tick(start)

func _test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 for kvn in [false,true]:
  for ground in [false,true]:
   var label:=("KVN" if kvn else "FPV")+(" ground" if ground else " air")
   g.intro()
   g.select_drone(kvn,false)
   g.on_ground=ground
   g.ui.action("search")
   check(g.quad.light_frame==kvn and g.course.village_active and g.village.visible,label+" search loaded")
   check_start(ground,label)
   if not kvn:
    for level in 5:
     g.ui.action("quality%d"%level)
     check_clearing(level)
   await frames(6 if ground else 480)
   check(g.mode=="flight" and (ground or g.home.z-g.quad.position.z>=85.),label+" stable first flight")
   g._crash("Тест")
   check(g.mode=="down",label+" down")
   g.ui.action("skip")
   check(g.mode=="crash",label+" waiting to retry")
   g.ui.action("start")
   check_start(ground,label+" retry")
   await frames(5)
   g.ui.action("restart")
   check_start(ground,label+" restart")
   check(g.launches==3,label+" fresh sortie on each retry")
 for mission in [-1,0,1,2,3]:
  g.begin(mission)
  var p:Vector3=g.quad.position
  var road:float=g.course.dirt_x(p.z) if mission==1 else g.course.road_x(p.z)+1.85
  if mission==2:road=g.course.bunker_position().x-2.5
  check(g.mode=="flight" and not g.course.village_active and not g.village.visible
   and is_equal_approx(p.x,road) and absf(p.z)<120.,"Original vehicle start for mission %d"%mission)
 g.intro()
 await frames(50)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
