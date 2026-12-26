extends SceneTree
# Automated collision test on generated geometry; no graphics context required.
var v
var f
var fails:=0
func _initialize():
 call_deferred("_test")
func check(b,name):
 print("PASS " if b else "FAIL ", name)
 if not b:fails+=1
func _test():
 var world=Node3D.new()
 root.add_child(world)
 f=preload("res://forest.gd").new()
 world.add_child(f)
 var start=Time.get_ticks_msec()
 v=preload("res://village.gd").new()
 world.add_child(v)
 v.setup(f)
 print("setup ",Time.get_ticks_msec()-start," ms")
 f.village_active=true
 f.tick(v.entrance)
 check(v.houses.size()==40 and v.routes.size()==12,"40 homes and 12 routes")
 for path in v.routes:
  var free=true
  for a in path:
   for b in path:
    for j in 101:
     var p=a.lerp(b,float(j)*.01)+Vector3.UP*.94
     if v.blocked(p) or f.blocked(p):free=false; print("Blocked ",p);break
  check(free,str(path))
 for p in v.houses:
  var ok=true
  for j in 131:
   var q=p+Vector3(0,1.45,6.5-j*.1)
   if v.blocked(q) or f.blocked(q): print("Bad ",q);ok=false;break
  for offset in [Vector3(3.27,1.7,4.),Vector3(-3.27,1.7,4.),Vector3(-5.4,1.7,1.94),Vector3(5.4,1.7,-1.94)]:
   if v.blocked(p+offset) or f.blocked(p+offset):ok=false
  for offset in [Vector3(2.,2.,4.),Vector3(0.,3.4,.2),Vector3(-3.27,.51,-4.)]:
   if not v.blocked(p+offset):ok=false
  check(ok,str(p))
 var free_passage:=true
 var launch_clear:=true
 for h in [.06,1.6,3.8,5.4]:
  for dx in [-2.,0.,2.]:
   for step in 601:
    var at=Vector3(32.+dx,h,27.-step*.05)
    if f.blocked(at) or v.blocked(at):launch_clear=false
 check(launch_clear,"Ground and airborne entrance corridor through Z+27")
 for height in [.45,1.4,2.1]:
  for dx in [-.63,0.,.63]:
   for i in 1851:
    var at=Vector3(32.+dx,height,1.-.045*i)
    free_passage=free_passage and not v.blocked(at) and not f.blocked(at)
    for center in v.houses:
     var point=center+Vector3(dx,height,7.75-.0084*i)
     free_passage=free_passage and not v.blocked(point) and not f.blocked(point)
 check(free_passage,"9 flight tracks through all 40 homes and main road")
 var windows:=true
 for center in v.houses:
  for side in [-1,1]:
   for dir in [-1,1]:
    for j in 121:
     for sample in [Vector3(side*3.27,1.78,dir*(2.92+j*.019)),Vector3(side*(4.4+j*.017),1.78,dir*1.94)]:
      var point=center+sample
      if v.blocked(point) or f.blocked(point):windows=false; print("Bad ",point);break
 check(windows,"All 320 window flight tracks")
 var lanes:=true
 for x in [32.,98.]+v.EAST_STREETS:
  for dx in [-1.6,0.,1.6]:
   for step in (940 if x==32. else 820):
    var at=Vector3(x+dx,3.6,12.-.1*step)
    if f.blocked(at) or v.blocked(at):print("road blocked ",at);lanes=false;break
 check(lanes,"All five main streets are clear")
 check(v.entrance.distance_to(v.houses[6])<21. and v.entrance.distance_to(v.houses[7])<21.,"Homes to both sides of entrance")
 var links:=true
 for step in 2031:
  var x:=98.+.1*step
  var t:=smoothstep(119.,138.,x)
  for z in [9.+t*1.5,-13.,-34.-1.5*t,-53.-5.5*t]:
   var at:=Vector3(x,1.4,z)
   if v.blocked(at) or f.blocked(at):links=false;print("Cross street blocked ",at);break
 for step in 1221:
  var at:=Vector3(160.+.1*step,1.4,-80.)
  if v.blocked(at) or f.blocked(at):links=false;print("Back street blocked ",at);break
 for step in 151:
  var x:=128.+.1*step
  var at:=Vector3(x,1.4,-66.+7.5*smoothstep(126.,143.,x))
  if v.blocked(at) or f.blocked(at):links=false;print("Fork blocked ",at);break
 check(links,"East-west streets and dirt road accessible across the new blocks")
 check(v.blocked(Vector3(251,8,-47)) and v.blocked(Vector3(186,.7,-18.65)),"Mill and market solid")
 var faces:=0
 for n in v.get_children():
  if n is MeshInstance3D:faces+=n.mesh.get_faces().size()/3
 print("Geometry incl. shadows: ",faces," tris; ",v.get_child_count()," batches")
 f.village_active=false
 f.tick(v.entrance)
 f.village_active=true
 f.tick(v.entrance)
 check(not f.blocked(v.entrance),"Forest toggle refresh")
 print("Failures: ",fails)
 quit(fails)
