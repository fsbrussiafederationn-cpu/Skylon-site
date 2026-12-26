extends SceneTree
# Run with Godot --headless --script tests/traffic.gd.
const Convoy=preload("res://convoy.gd")
const Forest=preload("res://forest.gd")
const DT:=1./120.
var traffic:=Convoy.new()
var roads:=Forest.new()
var failures:=0

func _initialize():
 call_deferred("_test")

func check(works:bool,title:String):
 if not works:failures+=1
 print("PASS " if works else "FAIL ",title)

func _test():
 traffic.forest=roads
 root.add_child(traffic)
 traffic.scenario(-1)
 var car:=traffic.cars[0]
 check(traffic.cars.size()==2 and car.position.z==-55. and traffic.cars[1].position.z==-95.,"Two roads at launch")
 for step in 120:traffic.drive(DT,Vector3.ZERO)
 check(absf(car.position.z+55.+Convoy.CRUISE)<.002,"60 km/h in world units")
 for step in 240:
  traffic.drive(DT,car.position+car.basis.z*15.1)
  traffic.drive(DT,car.position-car.basis.z*10.)
  traffic.drive(DT,car.position+car.basis.z*12.+Vector3.UP*11.)
 check(is_equal_approx(traffic.speed[0],Convoy.CRUISE),"No boost ahead of car, outside 15 m, or high above")
 var smooth:=true
 for step in 840:
  var old:=traffic.speed[0]
  traffic.drive(DT,car.position+car.basis.z*(15. if step==0 else 20.))
  var dv:=traffic.speed[0]-old
  smooth=smooth and dv>=0. and dv<=Convoy.ACCELERATION*DT+.0001
  if step==359:check(absf(traffic.speed[0]*3.6-90.)<.1,"90 km/h after 3s, even at 20m after initial detection")
 check(smooth and is_equal_approx(traffic.speed[0],Convoy.MAX_SPEED),"Smooth acceleration and 120 km/h cap")
 check(is_equal_approx(traffic.speed[1],Convoy.CRUISE),"Other road unaffected")
 var snapshot:=car.position
 traffic.drive(0.,Vector3.ZERO)
 check(snapshot==car.position,"Pause does not move cars")
 for step in 60:traffic.drive(DT,car.position-car.basis.z*16.)
 check(is_equal_approx(traffic.speed[0],Convoy.MAX_SPEED),"Speed held in front of vehicle")
 for step in 1100:traffic.drive(DT,car.position+car.basis.z*20.)
 check(is_equal_approx(traffic.speed[0],Convoy.MAX_SPEED),"120 km/h sticks after losing player")
 var last_id:=traffic.generation.max() as int
 var before:=last_id
 var bounded:=true
 for step in 7000:
  var loc:=Vector3(0.,0.,[-3960.,3980.,-1800.,0.][int(step/1750.)])
  traffic.drive(1./30.,loc)
  for i in 2:
   var z:=traffic.cars[i].position.z
   bounded=bounded and absf(z)<=4000. and absf(z-loc.z)<=431.
   last_id=maxi(last_id,traffic.generation[i])
 check(bounded and last_id>before+8,"Continuous traffic around player and at map boundaries")
 check(traffic.alerted[0] and is_equal_approx(traffic.speed[0],Convoy.MAX_SPEED),"Pursuit state survives road streaming")
 snapshot=car.position
 traffic.drive(DT,Vector3(0.,0.,4100.))
 check(snapshot==car.position and traffic.generation.max()==last_id,"No recycling after player leaves map")
 var reset_ok:=true
 for loop in 42:
  var i:=loop%2
  var old_type:=traffic.type_id[i]
  var old_road:=traffic.route[i]
  traffic.wreck(i)
  reset_ok=reset_ok and traffic.burnt[i] and traffic.remaining()==1
  traffic.replace_wreck(i)
  reset_ok=reset_ok and traffic.cars.size()==2 and traffic.next_live()==i and traffic.remaining()==2
  reset_ok=reset_ok and traffic.type_id[i]!=old_type and traffic.route[i]!=old_road
  reset_ok=reset_ok and traffic.generation.min()>last_id and traffic.generation[0]!=traffic.generation[1]
  reset_ok=reset_ok and absf(traffic.cars[i].position.z)<3600. and traffic.route[0]!=traffic.route[1]
  reset_ok=reset_ok and is_equal_approx(traffic.speed[i],Convoy.CRUISE) and not traffic.cars[i]._wreck
  last_id=traffic.generation.max()
 check(reset_ok,"42 replacements, unique generations, recovered meshes, different vehicle and road")
 traffic.scenario(2)
 snapshot=traffic.cars[0].position
 for step in 120:traffic.drive(DT,snapshot+Vector3.BACK*6.)
 check(snapshot==traffic.cars[0].position and traffic.speed[0]==0.,"Parked vehicle stays put")
 for scenario in [0,1,3]:
  traffic.scenario(scenario)
  check(traffic.speed.min()==Convoy.CRUISE and traffic.speed.max()==Convoy.CRUISE,"Initial speed for scenario "+str(scenario))
 var safe:=true
 for step in 1400:
  var a:=traffic.cars[0]
  var b:=traffic.cars[1]
  traffic.drive(DT,a.position+a.basis.z*10.)
  var gap:=b.position-a.position
  safe=safe and (absf(gap.z)>8. or absf(gap.x)>2.85)
 check(safe and traffic.cars[0].position.z<traffic.cars[1].position.z,"Column can pass without overlap")
 traffic.clear()
 roads.free()
 await process_frame
 print("Failures: ",failures)
 quit(failures)
