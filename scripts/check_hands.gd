extends SceneTree
func _initialize():call_deferred("_test")
func _test():
 var h=preload("res://hands.gd").new()
 root.add_child(h)
 var n:=0
 for action in ["reload","kit","strap","tourniquet","throw","launch"]:
  for leg in [false,true]:
   for i in 121:
    var t:=i/120.
    h.pose(action,t,leg,.5,t*12.,0.,0.,leg)
    for child in h.stage.get_children():
     if child.visible and not child.transform.is_finite():
      print("FAIL ",action," ",i)
      quit(1)
      return
    if action=="kit" and i==84 and h.thumb.get_blend_shape_value(0)<.99:
     print("FAIL pressed thumb")
     quit(1)
     return
    if action=="throw" and i==84 and h.glove_r.get_blend_shape_value(0)<.99:
     print("FAIL open hand")
     quit(1)
     return
    n+=1
 print("PASS ",n)
 quit()
