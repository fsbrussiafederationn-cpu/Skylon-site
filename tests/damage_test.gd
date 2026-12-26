extends SceneTree
# Run real collision substeps. A second flight must pass through the hole.
var g
var fails:=0
func _initialize():call_deferred("_test")
func check(ok:bool,label:String):
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",label)
func frames(n:int):
 for i in n:await process_frame
func launch_side(h:Vector3):
 g._launch(h+Vector3(9.,1.62,0.),11.,PI/2.)
 for i in 28:
  await process_frame
  if g.mode!="flight":break
func _test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 for kvn in [true,false]:
  g.intro()
  g.select_drone(kvn,false)
  g.on_ground=false
  g.begin(g.SEARCH)
  var v=g.village
  var h:Vector3=v.houses[0]
  var side:=Vector3(5.4,1.62,0.)
  var p:=h+side
  var opposite:=h+Vector3(-5.4,1.62,0.)
  var next:Vector3=v.houses[1]+side
  var d=v.damage
  check(d.surfaces.size()==40 and d.cuts.is_empty(),"Clean 40-house round")
  check(v.blocked(p) and v.blocked(next) and v.blocked(opposite),"Walls initially solid")
  check(not v.break_surface(h+Vector3(3.45,.64,-.48)) and d.cuts.is_empty(),"Furniture is not an exterior wall")
  await launch_side(h)
  check(g.mode=="down" and g.blast.on_house and g.hit_at.distance_to(p)<.44,"Actual collision at wall triggers single impact")
  check(d.cuts.size()==1 and d.cuts[0].size()==1 and d.surfaces[0].get_shader_parameter("cut_count")==1,"One visual opening")
  check(not v.blocked(p) and v.blocked(opposite) and v.blocked(next) and v.blocked(p+Vector3.DOWN*1.35),"Only one local part is removed")
  check(g.scouts._open_span(p+Vector3.RIGHT,p-Vector3.RIGHT),"Sight through breach")
  var debris=d.falling
  var before:Vector3=debris._pos[1]
  await frames(20)
  check(debris.multimesh.instance_count>20 and before.distance_to(debris._pos[1])>.1,"Fragments move")
  g.skip_view()
  check(d.falling==null and debris._age>=2.6,"Skip settles rubble")
  g.retry()
  check(not v.blocked(p) and g.quad.position==g.course.SEARCH_START,"Damage persists on retry from forest")
  await launch_side(h)
  check(g.mode=="flight" and g.quad.position.x<h.x+4.8,"Drone passes through opening on second flight")
  var roof:=h+Vector3(-1.,4.55,2.)
  check(v.blocked(roof),"Solid roof")
  g._launch(h+Vector3(-1.,7.,2.),0.,0.)
  g.quad.linear_velocity=Vector3.DOWN*9.
  for i in 50:
   await process_frame
   if g.mode!="flight":break
  check(g.mode=="down" and g.blast.on_house and not v.blocked(roof),"Vertical impact removes part of roof")
  check(d.cuts[0].size()==2 and not v.blocked(p) and v.blocked(opposite),"New and previous damage coexist")
  await frames(151)
  check(g.mode=="down" and g.observer.fov<43. and g.blast._clouds.visible_instance_count==0,"Smoke clears to show the damage")
  await frames(45)
  check(g.mode=="crash" and d.falling==null,"Automatic camera end")
  g.begin(g.SEARCH)
  await frames(3)
  check(v.blocked(roof) and v.blocked(p) and d.surfaces[0].get_shader_parameter("cut_count")==0 and d.get_child_count()==0,"Fresh round repairs walls, roof, debris")
  g._crash("Тест",false)
  check(d.cuts.is_empty(),"Signal loss does not damage houses")
 g.intro()
 await frames(45)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
