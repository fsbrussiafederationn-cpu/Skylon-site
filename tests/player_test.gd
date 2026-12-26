extends SceneTree
# Реальные такты основной сцены. Не зависит от FPS устройства.
var g
var p
var fails:=0
func _initialize():call_deferred("test")
func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:fails+=1
func frames(n:int):
 for i in n:await process_frame
func action(key:String):
 p.command(key)
 for n in 212:
  if p.action.is_empty():return
  await process_frame
 check(false,"Animation stopped "+key)
func travel(seconds:float)->float:
 var start:Vector3=p.position
 p.stick=Vector2.UP
 await frames(roundi(seconds*60.))
 p.stick=Vector2.ZERO
 await frames(15)
 return start.distance_to(p.position)

func test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(3)
 g.begin_foot()
 p=g.player
 await frames(4)
 check(g.mode=="foot" and g.foot_active and p.cam.current and not g.quad.enabled and g.camp.visible,"Foot mode camera, world, grounded state")
 check(p.hp==100. and p.ammo==30 and p.mags==4 and p.grenades==4 and p.kit==1 and p.strap==1 and p.tourniquet==1,"Full initial inventory with 5 magazines")
 # A brief stop in the aid area does not count as a completed visit.
 p.position=g.camp.medic
 await frames(20)
 check(p.in_camp and p.treatment_progress>0. and p.treatment_progress<1.,"Medic starts treatment inside the tent")
 p.position=g.camp.medic+Vector3.BACK*4.
 await frames(2)
 check(not p.in_camp and p.treatment_progress==0. and not p.message.contains("Лечение и пополнение"),"Leaving the tent early cancels treatment and its prompt")
 p.reset_round()
 var normal:float=await travel(1.)
 check(normal>4. and normal<5.,"Walking speed")
 p.command("right")
 await frames(20)
 check(p.cam.position.x>.23 and p.cam.rotation.z<-.16,"Lean right")
 p.command("left")
 await frames(25)
 check(p.cam.position.x<-.23 and p.cam.rotation.z>.16,"Lean left")
 p.command("left")
 p.injure(80.,true)
 check(p.bleed>0. and p.hurt_leg,"Leg injury")
 p.command("kit")
 await frames(88)
 check(p.hp<21. and p.kit==1 and p.hands.needle.visible and p.hands.arm.visible,"Syringe animation precedes health effect")
 var t:float=p.progress
 g.pause()
 await frames(8)
 check(p.progress==t and g.mode=="pause","Pause freezes item use")
 g.resume()
 await frames(90)
 check(p.hp>87. and p.hp<90. and p.kit==0 and p.bleed>0.,"Kit adds 70 without stopping bleeding")
 p.command("kit")
 check(p.action=="" and p.kit==0,"Cannot reuse kit")
 p.command("leg")
 p.command("strap")
 await frames(97)
 check(p.hands.knee.visible and p.hands.rubber.visible,"Leg strap animation")
 await frames(58)
 check(p.limp and p.strap==0 and not p.hurt_leg and p.bleed==0.,"Limp persists after dressing")
 var slow:float=await travel(1.)
 check(slow<normal*.57 and slow>1.8,"Shorter limping stride")
 p.injure(33.,false)
 p.command("arm")
 p.command("tourniquet")
 await frames(83)
 check(p.hands.arm.visible and p.hands.buckle.visible,"Tourniquet shown on arm")
 await frames(56)
 check(p.bleed==0. and p.tourniquet==0 and p.limp,"Separate treatment for each limb")
 p.sprint=true
 p.stick=Vector2.UP
 for n in 480:
  if p.in_camp and p.position.z<629.:break
  await process_frame
 p.stick=Vector2.ZERO
 check(p.in_camp and p.hp<100.,"Walk from clearing into tent")
 await frames(133)
 check(p.hp==100. and not p.limp and p.kit==1 and p.strap==1 and p.tourniquet==1,"Medic restores health, supplies and mobility")
 p.command("fire")
 await frames(15)
 check(p.ammo==29 and p.kick==0.,"Single shot and recovery")
 p.firing=true
 await frames(34)
 p.firing=false
 check(p.ammo<26 and p.ammo>21,"Sustained fire")
 await action("reload")
 check(p.mags==3 and p.ammo==30,"Reload consumes a spare")
 p.command("throw")
 await frames(18)
 check(p.hands.bomb.visible and p.grenades==4,"Grenade held before release")
 await frames(24)
 check(p.grenades==3 and p.effects.live and p.effects._grenade.visible,"Thrown object visible and counted once")
 await frames(128)
 check(not p.effects.live and p.effects._blast.visible and not p.effects._grenade.visible,"Grenade explodes and disappears")
 await frames(145)
 check(not p.effects._blast.visible,"Grenade effect ends cleanly")
 # Return to clearing and walk away from the original start before each launch.
 for kvn in [false,true]:
  g.intro()
  g.select_drone(kvn,false)
  g.on_ground=kvn
  g.begin_foot()
  await travel(1.25)
  p.yaw=.12
  p.command("fire")
  await frames(14)
  var start:Vector3=p.position
  p.command("launch")
  await frames(29)
  check(p.hands.joy.visible,"Controller animation")
  await frames(55)
  check(g.mode=="flight" and g.quad.enabled and g.pov.current and g.kvn==kvn and g.pilot_body.visible,"Take off FPV/KVN")
  check(g.home.distance_to(start)<.03 and g.pilot_body.position.distance_to(start)<.03 and g.quad.position.y>1.2,"Home and operator stay at launch point, including ground setting")
  g._crash("Тест")
  g.skip_view()
  check(g.mode=="foot" and p.cam.current and not g.pilot_body.visible and p.position==start and p.ammo==29,"Return after crash keeps position / supplies")
  await action("launch")
  g.pause()
  g.ui.action("restart")
  check(g.mode=="foot" and not paused and p.position==start,"Manual return from drone pause")
  await action("launch")
  g._crash("Тест",false)
  check(g.mode=="foot" and p.position==start and g.launches==3,"Return after signal loss")
 g.intro()
 g.begin(g.SEARCH)
 check(not g.foot_active and not g.camp.visible and not g.course.camp_active and not p.visible and g.pov.current,"Regular search has no camp, player hands or walking controls")
 g.intro()
 await frames(44)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
