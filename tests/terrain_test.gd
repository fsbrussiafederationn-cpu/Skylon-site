extends SceneTree
# Проверяем карту высот независимо от способа её отрисовки.
var g
var land
var fails:=0

func _initialize():call_deferred("test")

func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:fails+=1

func frames(n:int):
 for i in n:await process_frame

func surface(x:float,z:float)->Vector3:
 var at:=Vector3(x,0.,z)
 at.y=land.ground_y(at)
 return at

func clearings():
 var road_error:=0.
 for z in range(-3990,3991,37):
  for x in [land.road_x(z)-1.85,land.road_x(z)+1.85,land.dirt_x(z)]:
   road_error=maxf(road_error,absf(surface(x,z).y))
 check(road_error<.015,"Both driving lanes and dirt route stay level")
 var pad_error:=absf(land.ground_y(g.camp.medic))
 for z in range(565,651):
  pad_error=maxf(pad_error,absf(surface(land.SEARCH_START.x,z).y))
 check(pad_error<.015,"Forest takeoff strip and camp keep their datum")
 var town_error:=0.
 for house:Vector3 in g.village.houses:
  town_error=maxf(town_error,absf(land.ground_y(house)))
 for x in range(10,310,9):
  for z in range(-88,22,6):
   town_error=maxf(town_error,absf(surface(x,z).y))
 check(town_error<.015,"Village houses and lanes sit on level ground")

func physics_samples():
 var space:PhysicsDirectSpaceState3D=g.get_world_3d().direct_space_state
 var rng:=RandomNumberGenerator.new()
 rng.seed=914912
 var samples:Array[Vector3]=[]
 for i in 200:
  samples.append(surface(rng.randf_range(-3999.,3999.),rng.randf_range(-3999.,3999.)))
 for sign_x in [-1,1]:
  for sign_z in [-1,1]:
   samples.append(surface(sign_x*3999.25,sign_z*3999.75))
 # Попадаем в обе половины ячейки, на диагональ и на границу участка.
 for x in [143.99,144.,144.01,144.6,146.,147.42]:
  for z in [431.99,432.,432.01,432.8,434.,435.77]:
   samples.append(surface(x,z))
 var missing:=0
 var worst:=0.
 var place:=Vector3.ZERO
 var low:=0.
 var high:=0.
 for p in samples:
  high=maxf(high,p.y)
  low=minf(low,p.y)
  var query:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*100.,p+Vector3.DOWN*100.,1,[g.quad.get_rid()])
  var hit:=space.intersect_ray(query)
  if hit.is_empty():
   missing+=1
   continue
  var error:=absf(hit.position.y-p.y)
  if error>worst:
   worst=error
   place=p
 check(high>3. and low< -3.,"Hills and gullies span %.2f to %.2f m"%[low,high])
 check(missing==0,"%d ray samples across map and edges, %d misses"%[samples.size(),missing])
 check(worst<.02,"Collider height error %.4f m at %s"%[worst,place])

func seams():
 # В headless рендер не строит сетку. Создаём её тем же методом, что в игре.
 var mesh:ArrayMesh=land.terrain.mesh
 if not mesh:mesh=land.terrain._rings()
 var data:=mesh.surface_get_arrays(0)
 var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
 var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
 var welded:={}
 for i in v.size():welded[v[i]]=i
 var edges:={}
 var invalid:=0
 for i in range(0,idx.size(),3):
  var a:=v[idx[i]]
  var b:=v[idx[i+1]]
  var c:=v[idx[i+2]]
  if a==b or b==c or c==a:continue
  # Три разные точки на прямой превращаются в вертикальную стенку
  # после смещения по высоте. Угол каждого кольца особенно уязвим.
  if (b-a).cross(c-a).y>=0.:invalid+=1
  for j in 3:
   var edge:=Vector2i(welded[v[idx[i+j]]],welded[v[idx[i+(j+1)%3]]])
   if not edges.erase(Vector2i(edge.y,edge.x)):edges[edge]=true
 var gaps:=0
 var extent:=mesh.get_aabb().end.x
 for edge:Vector2i in edges:
  var a:=v[edge.x]
  var b:=v[edge.y]
  if a.x==b.x and absf(a.x)==extent:continue
  if a.z==b.z and absf(a.z)==extent:continue
  gaps+=1
 check(idx.size()>0 and invalid==0,"Terrain grid, %d folded or collinear faces"%invalid)
 check(not edges.is_empty() and gaps==0,"Matching LOD seams, %d unpaired inner edges"%gaps)

func trees(center:Vector3):
 land.tick(center)
 var near_count:=0
 var far_count:=0
 var worst:=0.
 # Dummy возвращает IDENTITY из MultiMesh. Читаем исходные трансформы
 # из тех же участков, которые поданы на отрисовку.
 for batch:Array in land._tiles.values():
  for entry:Array in batch:
   if entry[0]>1:continue
   var p:Vector3=entry[1].origin
   var y:float=land.ground_y(p)
   if absf(y)<1.:continue
   worst=maxf(worst,absf(p.y-y))
   if center.distance_squared_to(p)<70.*70.:near_count+=1
   elif center.distance_squared_to(p)>240.*240.:far_count+=1
 check(near_count>0 and far_count>0 and worst<.02,"Tree roots on relief, near %d, distant %d, max error %.4f m"%[near_count,far_count,worst])
 if DisplayServer.get_name()=="headless":return
 # При проверке с дисплеем читаем и фактические экземпляры обоих LOD.
 worst=0.
 var raised:=0
 for i in 4:
  var mm:MultiMesh=land._pool[i]
  for j in mm.visible_instance_count:
   var p:=mm.get_instance_transform(j).origin
   if absf(p.y)>1.:raised+=1
   worst=maxf(worst,absf(p.y-land.ground_y(p)))
 check(raised>0 and worst<.02,"Visible trees on relief, max error %.4f m"%worst)

func find_slope(below:bool)->Array:
 # Ищем свободные четыре метра склона с запасом для взлёта.
 # Положение отдельных деревьев может меняться при смене моделей.
 for zone:Vector2 in [Vector2(158.,460.),Vector2(250.,620.),Vector2(-280.,380.),Vector2(490.,740.)]:
  land.tick(Vector3(zone.x,0.,zone.y))
  for x in range(int(zone.x)-44,int(zone.x)+45,4):
   for z in range(int(zone.y)-44,int(zone.y)+45,4):
    var a:=surface(x+.37,z+.21)
    var b:=surface(x+.37,z+4.21)
    if below and maxf(a.y,b.y)> -3.4:continue
    if not below and minf(a.y,b.y)<2.:continue
    if absf(a.y-b.y)<.45 or absf(a.y-b.y)>1.45:continue
    var clear:=true
    for i in range(-9,30):
     if not g.player.fits(surface(a.x,a.z+float(i)*.2)):
      clear=false
      break
    if clear:return [a,b] if (a.y>b.y)==below else [b,a]
 return []

func traverse(below:bool):
 var label:="Ravine" if below else "Hill"
 var run:=find_slope(below)
 check(run.size()==2,label+" walkable slope found")
 if run.is_empty():return
 var p=g.player
 var start:Vector3=run[0]
 var end:Vector3=run[1]
 p.position=start
 p.yaw=PI if end.z>start.z else 0.
 p.activate()
 await frames(2)
 var worst:=0.
 p.stick=Vector2.UP
 for i in 67:
  if i==52:p.stick=Vector2.ZERO
  await process_frame
  worst=maxf(worst,absf(p.position.y-land.ground_y(p.position)))
 var feet:Vector3=p.position
 check(feet.distance_to(end)<.32 and worst<.02,label+" walk follows slope from %s to %s"%[start,feet])
 p.command("launch")
 await frames(66)
 check(g.mode=="flight" and g.quad.enabled and g.home.distance_to(feet)<.03 and g.pilot_body.position.distance_to(feet)<.03,label+" launch retains actual ground elevation")
 if below:
  check(g.mode=="flight" and g.quad.position.y< -.5 and g.quad.position.y>land.ground_y(g.quad.position),label+" flight below zero stays inside map")
 if g.mode=="flight":g.ui.action("restart")
 await frames(3)
 check(g.mode=="foot" and p.cam.current and p.position.distance_to(feet)<.02,label+" return to same spot on slope")

func test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 g.begin_foot()
 land=g.course
 await frames(3)
 clearings()
 seams()
 await physics_frame
 physics_samples()
 trees(Vector3(158.,0.,460.))
 await traverse(false)
 if g.mode!="foot":g.begin_foot()
 await traverse(true)
 g.intro()
 await frames(44)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
