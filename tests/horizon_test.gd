extends SceneTree
var fails:=0
func _initialize():call_deferred("_test")
func check(b:bool,what:String):
 if not b:fails+=1
 print("PASS " if b else "FAIL ",what)
func frames(n:int):
 for i in n:await process_frame
func _test():
 var g=preload("res://main.tscn").instantiate()
 root.add_child(g)
 await frames(3)
 var hud=g.ui.hud
 var c:=Vector2(780.,360.)
 hud.attitude(Basis.IDENTITY,c,190.)
 var straight:PackedVector2Array=hud.horizon.duplicate()
 check(straight.size()==24 and is_equal_approx(straight[11].y,c.y) and is_equal_approx(straight[23].y,c.y),"12 horizontal dashes when level")
 check(straight[0].x<c.x-20. and straight[12].x>c.x+20.,"Reticle gap")
 hud.attitude(Basis(Vector3.UP,1.56),c,190.)
 check(straight==hud.horizon,"Yaw independent")
 hud.attitude(Basis(Vector3.BACK,-.48),c,190.)
 check(hud.horizon[11].y>c.y and hud.horizon[23].y<c.y,"Right bank, world rises to the right")
 hud.attitude(Basis(Vector3.BACK,.48),c,190.)
 check(hud.horizon[11].y<c.y and hud.horizon[23].y>c.y,"Left bank")
 hud.attitude(Basis(Vector3.RIGHT,.63),c,190.)
 check(hud.horizon[11].y>c.y and hud.horizon[23].y>c.y,"Pitch up sends horizon down")
 hud.attitude(Basis(Vector3.RIGHT,-.63),c,190.)
 check(hud.horizon[11].y<c.y and hud.horizon[23].y<c.y,"Pitch down sends horizon up")
 var ok:=true
 for pitch in range(-90,91,5):
  for bank in range(-180,181,10):
   hud.attitude(Basis(Vector3.RIGHT,deg_to_rad(pitch))*Basis(Vector3.BACK,deg_to_rad(bank)),c,190.)
   for p in hud.horizon:
    if not p.is_finite() or p.distance_to(c)<23. or p.distance_to(c)>235.:ok=false
 check(ok,"Full attitude sweep including vertical and inverted")
 g.select_drone(true,false)
 g.on_ground=false
 g.begin(-1)
 await frames(6)
 check(hud.horizon.size()==24 and hud.horizon[0].y<g.ui.h*.5,"KVN flight displays horizon")
 g.ui.touch(9,g.ui.right_center+Vector2(76,0),1)
 await frames(12)
 g.ui.touch(9,g.ui.right_center,-1)
 check(absf(hud.horizon[23].y-hud.horizon[11].y)>15.,"HUD responds to actual stick input")
 g.intro()
 g.select_drone(false,false)
 g.begin(-1)
 await frames(6)
 check(hud.horizon.is_empty() and hud.readouts.has("-o-"),"Radio FPV retains its own sight only")
 g.intro()
 await frames(60)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
