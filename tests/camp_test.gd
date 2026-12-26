extends SceneTree
# Forest geometry and camp colliders must remain aligned after a mode switch.
var failures:=0
var base
var forest
func _initialize():call_deferred("_test")
func check(ok:bool,what:String):
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",what)
func corridor(start:Vector3,target:Vector3)->bool:
 var steps:=ceili(start.distance_to(target)/.1)
 for i in steps+1:
  var p:=start.lerp(target,float(i)/steps)
  for y in [.31,1.,1.64,1.96]:
   for dx in [-.46,0.,.46]:
    var point:=p+Vector3(dx,y,0.)
    if base.blocked(point) or forest.blocked(point):
     print("Blocked ",point)
     return false
 return true
func trees()->int:
 var positions:={}
 for trees_in_cell:Array in forest._close.values():
  for mark:Vector4 in trees_in_cell:
   if absf(mark.x-base.medic.x)<14. and absf(mark.y-base.medic.z)<9.:positions[mark]=true
 return positions.size()
func _test():
 var world:=Node3D.new()
 root.add_child(world)
 forest=preload("res://forest.gd").new()
 world.add_child(forest)
 base=preload("res://camp.gd").new()
 world.add_child(base)
 var start:Vector3=forest.SEARCH_START*Vector3(1.,0.,1.)
 var center:Vector3=base.medic
 check(start.distance_to(center)<25. and start.distance_to(center)>10.,"Medic reachable from the forest")
 check(base.blocked(center+Vector3(3.,1.,4.)) and base.blocked(center+Vector3(0.,3.2,4.)),"Canvas walls and gable block movement")
 check(base.blocked(center+Vector3(1.51,.49,-1.2)) and base.blocked(center+Vector3(-2.87,.27,1.84)),"Table and cot collision")
 check(base.blocked(center+Vector3(0.,4.,0.)) and not base.blocked(center+Vector3(0.,5.,0.)),"Roof contact and open air above")
 forest.village_active=true
 for level in 5:
  forest.set_quality(level)
  forest.tick(start)
  var before:=trees()
  forest.camp_active=true
  forest.tick(start)
  check(trees()==0,"No trees inside camp "+str(level))
  check(corridor(start,center) and corridor(center,center+Vector3.FORWARD*9.),"Clear approach, treatment and onward path "+str(level))
  forest.tick(Vector3.ZERO)
  forest.tick(center)
  check(trees()==0 and corridor(start,center),"Streaming back from the village "+str(level))
  forest.camp_active=false
  forest.tick(center)
  check(before>0 and trees()==before,"Trees restored in other modes "+str(level))
 await process_frame
 print("Failures: ",failures)
 quit(failures)
