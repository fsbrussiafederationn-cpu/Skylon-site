extends SceneTree
var v
var f
var a
var cam
var fails:=0
const UP=Vector3.UP
func _initialize():
 call_deferred("_test")
func check(b,name):
 print("PASS " if b else "FAIL ", name)
 if not b:fails+=1
func hold(pos,at,ticks):
 cam.position=pos
 cam.look_at(at)
 cam.reset_physics_interpolation()
 var loss=false
 for i in ticks:
  if a.tick(1./120.,pos):loss=true
 return loss
func track(i:int,ticks:int):
 var loss=false
 for n in ticks:
  var actor=a.actors[i]
  var at:Vector3=actor.position+UP*(actor.pivot.position.y+.36)
  if hold(at+Vector3(0,.15,.41),at,1):loss=true
 return loss
func _test():
 var world=Node3D.new()
 root.add_child(world)
 f=preload("res://forest.gd").new()
 world.add_child(f)
 v=preload("res://village.gd").new()
 world.add_child(v)
 v.setup(f)
 f.village_active=true
 f.tick(v.entrance)
 a=preload("res://scouts.gd").new()
 world.add_child(a)
 a._rng.seed=6123
 a.setup(v,f)
 cam=Camera3D.new()
 world.add_child(cam)
 cam.fov=61.
 cam.make_current()
 check(a.total==12 and a.actors.size()==12 and a.found==0,"12 scouts by village")
 var p=a.actors[0].position
 var inside=a.actors[4].position
 hold(Vector3(29,1.2,-11),p+UP*1.1,1)
 hold(inside+Vector3(.4,1.55,3.54),inside+UP*1.12,1)
 a.reset()
 inside=a.actors[4].position
 hold(Vector3(30,2,540),p,47)
 check(a.states[0]==a.PATROL and a.actors[0].position!=p and a.states[4]==a.SIT and a.actors[4].position==inside,"outdoor patrol indoor still")
 hold(Vector3(30,2,194),p,2000)
 check(a.states[0]==a.HIDE and a.actors[0].position.distance_to(a._homes[0])<5.4 and a.actors[0].crouch>1.,"crouched in assigned yard or house")
 var hide=a.actors[0].position
 hold(Vector3(30,2,194),p,296)
 check(a.actors[0].position==hide,"remains in cover")
 hold(hide+Vector3(3.1,1.7,-2.2),hide+UP,1)
 hold(Vector3(30,2,540),p,119)
 check(a.actors[0].position!=hide and a.states[0]==a.PATROL,"walk after leaving")
 a.reset()
 inside=a.actors[4].position
 var around=inside+Vector3(.1,7.,.1)
 hold(around,inside+UP,140)
 check(not a.seen[4] and a.states[4]==a.SIT,"Roof blocks detection")
 track(4,73)
 check(a.seen[4] and a.states[4]==a.RUN,"Indoor spotting and escape")
 a.reset()
 var near=Vector3(32,3.8,1)
 hold(near,p+UP,30)
 check(not a.seen[0] and a.progress>0.1,"Detection dwell")
 hold(near,p+UP,32)
 check(a.seen[0] and a.found>0 and a.states[0]==a.RUN,"Camera and near reaction")
 hold(near,p+UP,41)
 check(a.flash>0. and a.alerts>=1 and a.danger>0.,"Arcade retaliation")
 var old_danger=a.danger
 hold(Vector3(28,3,121),p,180)
 check(a.danger<old_danger,"Recovery")
 check(a.danger<.1,"Behind cover, exposure stays low")
 var loss=track(0,1900)
 check(loss and a.danger>=1.,"Loss possible")
 a.reset()
 check(a.found==0 and a.danger==0. and a.actors[0].position.is_equal_approx(p),"Full reset")
 check(a.contact(p+UP*1.1+Vector3.LEFT*3.,p+UP*1.1+Vector3.RIGHT*3.)==0 and a.contact(p+UP*5.,p+UP*6.)==-1,"Segment crossing")
 for i in a.total:
  track(i,86)
  check(a.seen[i],"Can spot NPC "+str(i))
 check(a.found==a.total,"Can win search")
 a.reset()
 cam.keep_aspect=Camera3D.KEEP_WIDTH
 cam.fov=117.
 for n in 1100:
  var eye=v.entrance+Vector3.FORWARD*(n*11./120.)
  hold(eye,eye+Vector3.FORWARD,1)
 check(a.found<=2,"Straight pass requires active search")
 a.reset()
 for q in 7:await process_frame
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
