extends SceneTree
var g
var p
var npc
var fails:=0
func _initialize():call_deferred("test")
func check(ok:bool,what:String):
 print("PASS " if ok else "FAIL ",what)
 if not ok:fails+=1
func frames(n:int):
 for i in n:await process_frame
func test():
 g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(4)
 g.begin_foot()
 p=g.player
 npc=g.scouts
 var h:Vector3=g.village.houses[0]
 p.position=h+Vector3(1.7,0.,5.2)
 g.course.tick(p.position)
 p._update_view(.1)
 npc.actors[0].position=h+Vector3(1.7,0.,2.8)
 p.command("fire")
 check(p.ammo==29 and not npc.down[0],"Exterior wall blocks shot")
 check(not p.can_launch(),"Launch refused at closed wall")
 p.stick=Vector2.UP
 await frames(40)
 check(p.position.z>h.z+4.3,"Whole body stopped at wall")
 p.position=h+Vector3(0.,0.,6.)
 p.stick=Vector2.UP
 await frames(57)
 p.stick=Vector2.ZERO
 check(p.position.z<h.z+3. and p.position.z>h.z-.1,"Can walk through a door")
 p.position=h+Vector3(0.,0.,5.6)
 p._update_view(.03)
 npc.actors[0].position=h+Vector3(0.,0.,2.4)
 npc.actors[1].position=h+Vector3(0.,0.,1.4)
 p.pitch=-.22
 p._update_view(.03)
 p.command("fire")
 check(npc.down[0] and not npc.down[1] and p.hitmark>0. and npc.eliminated==1,"Single hit limited to first visible NPC")
 await frames(76)
 check(npc.actors[0].fallen and npc.actors[0]._fall_time>.9,"Fall continues while walking")
 g.begin_foot()
 p.position=Vector3(30,0,-12.)
 g.course.tick(p.position)
 p._update_view(.01)
 npc.actors[0].position=Vector3(30.,0.,-15.)
 for frame in 112:
  if p.hp<100.:break
  await process_frame
 check(p.hp<100. and p.flash>0. and p.bleed>0.,"Live NPCs can wound the player")
 p.injure(100.,true)
 check(g.mode=="dead" and p.hp==0.,"Health at zero ends movement")
 g.ui.action("respawn")
 check(g.mode=="foot" and p.position==g.camp.medic and p.hp==100. and p.bleed==0.,"Respawn with medic")
 g.begin_foot()
 p.command("throw")
 await frames(40)
 check(p.grenades==3 and p.effects.live,"Uses one grenade")
 var at:Vector3=p.position+Vector3(0.,.07,-5.)
 p.effects._grenade.position=at
 p.effects._age=2.099
 p.effects._velocity=Vector3.ZERO
 npc.actors[0].position=at+Vector3.RIGHT*2.
 npc.actors[1].position=at-Vector3.RIGHT*2.
 await frames(3)
 check(npc.down[0] and npc.down[1] and g.mode=="foot","Area effect without ending player control")
 await frames(92)
 check(p.effects._blast.visible and npc.eliminated==2,"No repeated hits")
 for i in range(2,npc.total):npc.defeat(i,Vector3.ZERO)
 await frames(4)
 check(g.mode=="result" and npc.eliminated==npc.total,"Foot-mode round ends")
 g.ui.action("repeat")
 check(g.mode=="foot" and npc.eliminated==0 and p.ammo==30 and p.grenades==4 and not p.effects.live,"New round resets player and targets")
 g.intro()
 await frames(44)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
