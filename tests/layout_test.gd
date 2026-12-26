extends SceneTree
# Headless layout sweeps in logical viewport pixels.
var game
var ui
var fails:=0
func _initialize():call_deferred("_test")
func check(b:bool,what:String):
 if not b:fails+=1
 print("PASS " if b else "FAIL ",what)
func frames(n:int):
 for i in n:await process_frame
func check_rects()->bool:
 var field=ui.hud.readouts
 var screen=Rect2(-1,-1,ui.w+2,ui.h+3)
 for k in field:
  var r:Rect2=field[k]
  if not screen.encloses(r):print("Clipping ",k,r);return false
  for obstacle in ui.hud.exclusion:
   if obstacle.intersects(r):print("Overlap ",k,r,obstacle);return false
 for area in ui.hud.exclusion:
  if not screen.encloses(area):print("Clipped control ",area);return false
 return true
func _test():
 game=preload("res://main.tscn").instantiate()
 root.add_child(game)
 ui=game.ui
 await frames(3)
 ui.set_anchors_preset(Control.PRESET_TOP_LEFT)
 for is_kvn in [true,false]:
  game.intro()
  game.select_drone(is_kvn,false)
  game.on_ground=true
  game.begin(-1)
  for aspect in [4./3.,16./9.,18./9.,19.5/9.,20./9.,2800./1280.,21./9.]:
   ui.size=Vector2(maxf(1280,720.*aspect),maxf(720,1280./aspect))
   var result:=true
   for setting in [[78.,-55.,-28.],[114.,0.,0.],[149.,112.,112.]]:
    game.settings.radius=setting[0]
    game.settings.offset_x=setting[1]
    game.settings.offset_y=setting[2]
    await frames(3)
    result=result and check_rects()
   check(result,("KVN" if is_kvn else "FPV")+" aspect %.3f"%aspect)
  game.intro()
  game.on_ground=false
  game.begin(-1)
  var obstacle:=game.course.bunker_position() as Vector3
  game.home=obstacle+Vector3(0,0,-12.)
  game.quad.position=obstacle+Vector3(0,1.9,12.)
  game.quad.linear_velocity=Vector3.ZERO
  game.quad.rotation=Vector3.ZERO
  ui.left.y=.40
  game.last_position=game.quad.position
  game.los_count=23
  await frames(17)
  if is_kvn:check(game.signal_level==1. and game.occlusion==0.,"No radio penalty for KVN behind shelter")
  else:check(game.occlusion>.1 and game.signal_level<.9 and game.lq<90 and game.rssi< -46,"Physical obstacle reduces FPV LQ and RSSI")
 game.intro()
 await frames(50)
 OS.delay_msec(300)
 print("Failures: ",fails)
 quit(fails)
