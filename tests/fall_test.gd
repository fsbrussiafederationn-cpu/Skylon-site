extends SceneTree
# Defeat pose, recovery and replay skip at different frame rates.
const Actor=preload("res://scout_model.gd")
var fails:=0
func _initialize():call_deferred("_test")
func check(b:bool,label:String):
 print("PASS " if b else "FAIL ",label)
 if not b:fails+=1
func _test():
 var kit:=Actor.meshes()
 var a:=Actor.new()
 root.add_child(a)
 a.assemble(kit)
 for n in 4:
  var origin:=Vector3(10+n,0.,15.)
  a.position=origin
  a.floor_height=.073 if n==1 else 0.
  var low:float=[0.,1.29,1.31,0.][n]
  var speed:=4.1 if n==3 else 0.
  var look:=Vector3.RIGHT if n==3 else Vector3.ZERO
  var heading:=Vector3.BACK.rotated(Vector3.UP,n*1.8)
  a.pose(0.,speed,low,heading,look)
  var start:=a.pivot.transform
  var dir:=Vector3.ZERO if n==0 else Vector3(.3,0.,-.8)
  var step:float=1./[30.,60.,90.,120.][n]
  a.knock_down(dir)
  a.fall_tick(.15)
  var moving:=a.pivot.position.y<start.origin.y and a.pivot.position.y>a.floor_height+.21
  var safe:=true
  for i in ceili(1.3/step):
   a.fall_tick(step)
   for joint in a._joints:
    safe=safe and joint.global_transform.is_finite() and absf(joint.basis.determinant()-1.)<.003
   safe=safe and a.position.is_equal_approx(origin) and a.helmet.global_position.y>a.floor_height+.05
  check(moving and safe,"Finite motion at frame interval "+str(step))
  var end:=a.pivot.transform
  var rest:=a.helmet.global_transform
  check(a.fallen and a.chest.mesh==kit.relaxed and a._dropped.visible and rest.origin.y<a.floor_height+.42,"Resting pose "+str(n))
  a.pose(.1,2.,0.,Vector3.RIGHT,Vector3.LEFT)
  a.knock_down(Vector3.LEFT)
  a.fall_tick(1.)
  check(a.helmet.global_transform.is_equal_approx(rest),"No motion after defeat "+str(n))
  a.revive()
  check(not a.fallen and a.pivot.transform.is_equal_approx(start) and a.chest.mesh==kit.chest and not a._dropped.visible,"Restored stance "+str(n))
  a.knock_down(dir)
  a.finish_fall()
  check(a.helmet.global_transform.is_equal_approx(rest) and a.pivot.transform.is_equal_approx(end),"Skip equivalent to animation "+str(n))
  a.revive()
 print("Failures: ",fails)
 quit(fails)
