extends SceneTree
# Один и тот же слой препятствий используется на земле и в воздухе.
var fails:=0
var land
var scenery
var camp

func _initialize():call_deferred("test")

func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:fails+=1

func pad_clear()->bool:
 land.tick(camp.PAD)
 for x in range(-4,5):
  for z in range(-4,5):
   for j in range(1,151):
    var at:Vector3=camp.PAD+Vector3(x,j*.1,z)
    if land.blocked(at) or camp.blocked(at):return false
 return true

func lanes_clear()->bool:
 for z in range(-4000,4000):
  for dx in [-3.6,-2.,0.,1.8,3.6]:
   if scenery.blocked(Vector3(land.road_x(z)+dx,.62,z)):return false
  for dx in [-2.,0.,2.]:
   if scenery.blocked(Vector3(land.dirt_x(z)+dx,.62,z)):return false
 return true

func test():
 land=preload("res://forest.gd").new()
 root.add_child(land)
 # Обновляем уже прогруженную местность. Деревья не должны остаться в домах.
 land.village_active=true
 land.tick(Vector3.ZERO)
 scenery=preload("res://war_scenery.gd").new()
 root.add_child(scenery)
 scenery.setup(land)
 land.scenery=scenery
 camp=preload("res://camp.gd").new()
 root.add_child(camp)
 land.camp_active=true
 check(pad_clear(),"Open approach over the whole landing pad")
 check(camp.blocked(camp.medic+Vector3(-24.03,1.,-1.)),"Workshop wall beyond old yard")
 check(camp.blocked(camp.medic+Vector3(-20.,4.65,11.2)),"Tower deck")
 check(lanes_clear(),"Scenery clear of both lanes and dirt route")
 check(scenery.wrecks.size()==3 and scenery.fallen.size()==7,"Static scene population")
 for at:Vector3 in scenery.wrecks:
  land.tick(at)
  check(land.blocked(at+Vector3.UP) and not land.blocked(at+Vector3.UP*5.),"Wreck contact and clear smoke "+str(at))
 for at:Vector3 in [Vector3(29,0,415),Vector3(48,0,33),Vector3(126,0,490)]:
  var door:=at+Vector3(0,1.53,4.25)
  land.tick(door)
  check(not land.blocked(door) and land.blocked(door+Vector3.RIGHT*1.41),"Open door and solid masonry "+str(door))
 for at:Vector3 in [Vector3(54,0,561),Vector3(53,0,148),Vector3(2,0,377)]:
  var wall:=at+Vector3(.8,0.,0.)
  land.tick(at)
  wall.y=land.ground_y(wall)+.82
  check(land.blocked(wall) and not land.blocked(wall-Vector3.RIGHT*1.42),"Walkable trench and solid bank "+str(at))
 check(pad_clear(),"Pad stays clear after streaming")
 print("Failures: ",fails)
 quit(fails)
