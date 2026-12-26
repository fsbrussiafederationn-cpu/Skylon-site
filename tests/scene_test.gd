extends SceneTree
# Search integration: level entry, contextual sound, shared impact event and line of sight.
var g
var fails:=0
func _initialize():call_deferred("_test")
func check(b:bool,what:String):
 if not b:fails+=1
 print("PASS " if b else "FAIL ",what)
func frames(n):
 for i in n:await process_frame
func _test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 for kvn in [true,false]:
  g.intro()
  g.select_drone(kvn,false)
  for ground in [true,false]:
   g.on_ground=ground
   g.begin(g.SEARCH)
   var at:Vector3=g.course.SEARCH_START
   var p:Vector3=g.quad.position
   check(p.x==at.x and p.z==at.z and (p.y<.1 if ground else p.y==at.y),"Forest anchor for both starts and both drones")
   check(not g.village.blocked(p) and not g.course.blocked(p),"Spawn clear")
   var front:=0
   for h:Vector3 in g.village.houses:
    if h.distance_to(at)<600.:front+=1
   check(front==0,"Nearest house at least 600m away")
   await frames(5)
   check(g.mode=="flight" and g.pov.current and g.quad.enabled and g.village.visible and g.course.village_active,"Live village")
 g.begin(g.SEARCH)
 var s=g.scouts
 var h:Vector3=g.village.houses[0]
 var point:=h+Vector3(1.7,.12,5.3)
 s.actors[0].position=h+Vector3(1.7,.0,2.4)
 g._crash("Тест",true,-1,point)
 check(g.mode=="down" and not s.down[0],"Solid wall prevents through-wall hit")
 check(g.boom.stream==g.OUTDOOR_HIT and g.boom.playing and g.boom.stream.get_length()>3.,"Outdoor rolling tail")
 g.skip_view()
 g.begin(g.SEARCH)
 s.actors[0].position=h+Vector3(0.,0.,2.8)
 s.actors[1].position=h+Vector3(1.,0.,6.)
 g._crash("Тест",true,-1,h+Vector3(0.,.12,5.15))
 check(s.down[0] and s.down[1] and g.last_hits==2,"Door gap passes proximity and counts two separate actors")
 check(s.found==2 and s.eliminated==2,"Score independent of prior discovery")
 g._crash()
 check(s.eliminated==2 and g.last_hits==2,"Duplicate signal ignored")
 g.skip_view()
 g.retry()
 check(g.launches==2 and s.eliminated==2 and s.found==2 and g.mah==0.,"Next sortie retains progress, fresh battery")
 g._crash("Тест",true,-1,h+Vector3(.1,1.,1.4))
 check(g.boom.stream==g.INDOOR_HIT and g.boom.playing and g.boom.stream.get_length()<2.6,"Indoor audio")
 await frames(193)
 check(g.mode=="crash","Automatic transition after impact")
 g.retry()
 g.settings.volume=0.
 g._crash("Тест",true,-1,h+Vector3(1.9,1.,1.))
 check(not g.boom.playing and g.blast.visible,"Muting audio preserves effects")
 g.skip_view()
 g.intro()
 g.settings.volume=.75
 g.begin(g.SEARCH)
 check(s.found==0 and s.eliminated==0 and g.launches==1,"Fresh search begins clean")
 g.intro()
 await frames(50)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
