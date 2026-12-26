extends SceneTree
# Check floor-level clearance, rerouting and per-round placement.
var v
var f
var a
var fails:=0
func _initialize():call_deferred("_test")
func check(ok:bool,what:String):
 if not ok:fails+=1
 print("PASS " if ok else "FAIL ",what)
func streets_clear()->bool:
 for i in v.houses.size():
  var home:Vector3=v.houses[i]
  for pair in a.LINKS:
   if pair[1] in [a.START_L,a.CORNER_L] and i!=1:continue
   if pair[1] in [a.START_R,a.CORNER_R] and i!=0:continue
   var start:Vector3=home+a.SPOTS[pair[0]]
   var end:Vector3=home+a.SPOTS[pair[1]]
   var steps:=ceili(start.distance_to(end)/.12)
   for step in steps+1:
    var at:=start.lerp(end,float(step)/steps)
    for offset in [Vector3(0,.15,0),Vector3(.19,.83,0),Vector3(-.19,.83,0),Vector3(0,.83,.19),Vector3(0,.83,-.19),Vector3(0,1.64,0)]:
     if v.blocked(at+offset) or f.blocked(at+offset):
      print("Obstruction ",i," ", pair," ",at," ",offset)
      return false
 return true
func _test():
 f=preload("res://forest.gd").new()
 root.add_child(f)
 v=preload("res://village.gd").new()
 root.add_child(v)
 v.setup(f)
 f.village_active=true
 f.tick(v.entrance)
 a=preload("res://scouts.gd").new()
 root.add_child(a)
 a._rng.seed=6124
 a.setup(v,f)
 check(streets_clear(),"All paths through 40 homes, gardens and doors are open")
 var all:={}
 var unique:=true
 for n in 64:
  var homes:={}
  var streets:={}
  a.reset()
  for h in a._homes:
   all[h]=true
   homes[h]=true
   streets[v.houses.find(h)/8]=true
  if homes.size()!=12 or streets.size()!=5:unique=false
 check(all.size()==40 and unique,"New rounds use all 40 homes, with 12 distinct lots covering every street")
 var pos:=Vector3(157.,8.,168.)
 var clear:=true
 var entered:={}
 for frame in 1100:
  a.tick(1./60.,pos)
  for i in a.total:
   var p:Vector3=a.actors[i].position
   if v.blocked(p+Vector3.UP*.38):clear=false
   if not a._seated[i] and absf(p.z-a._homes[i].z)<3.7:entered[i]=true
 check(clear and entered.size()==8,"All outdoor patrols use actual doors, never crossing solid walls")
 var saved:=[]
 var indoors:=0
 var hidden:=0
 for i in a.total:
  var actor=a.actors[i]
  saved.append(actor.position)
  if actor.floor_height>0.:indoors+=1
  if actor.crouch>1. and a.states[i] in [a.SIT,a.HIDE] and not a._clear(actor.position+Vector3.UP*1.2,pos):hidden+=1
 check(indoors>=7 and hidden>=8,"Covered, crouched positions on approach (%d indoors, %d obscured)"%[indoors,hidden])
 a.reset(true)
 var stayed:=true
 for i in a.total:
  if a.actors[i].position!=saved[i]:stayed=false
 check(stayed,"Relaunch does not teleport survivors back to the street")
 # Put an actor behind a solid section and expose it by removing the wall.
 a._homes[4]=v.houses[6]
 var h:Vector3=a._homes[4]
 var at:=h+Vector3(-1.72,0.,2.95)
 a.actors[4].position=at
 a._node[4]=a.WINDOW_L
 a.states[4]=a.HIDE
 a._routes[4].clear()
 var player:=at+Vector3(8.,12.,34.)
 for k in 195:a.tick(1./60.,player)
 check(a.actors[4].position==at,"Concealed actor waits behind intact wall")
 check(v.break_surface(h+Vector3(-1.72,1.22,4.)),"Opening exposes hiding place")
 for k in 130:a.tick(1./60.,player)
 check(a.actors[4].position.distance_to(at)>.5,"Exposed actor finds new cover before close-range alert")
 print("Failures: ",fails)
 quit(fails)
