extends "res://verification/map_test.gd"
var g
var output:=""
func snap(at:Vector3,target:Vector3,title:String):
    if output.is_empty():return
    g.camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    g.camera.position=at
    g.camera.look_at(target)
    g.camera.fov=52.
    g.hud.hide()
    for j in 4:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+title+".jpg",.94)
func _test():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=0
    await g.launch()
    g.action("skip")
    var line=g.region_world.ramp
    check(line.places.size()==28 and line.get_child_count()==6,"fixed pools")
    for j in 4:
        check(line._batches[j].instance_count==7 and line.MODELS[j].get_faces().size()<=8100,"low detail")
    for i in line.places.size():
        var pos:Vector3=line.places[i]
        check(g.region_world.is_apron(pos),"paving")
        check(line.contact(pos+Vector3.UP*18.,pos)==i,"stand occupied")
        for j in i:check(not line.boxes[i].intersects(line.boxes[j]),"clear wings")
    check(g.region_world.roof_height(Vector2(-383,-380))>80.,"office")
    check(line.get_parent().get_node("Fence").multimesh.instance_count>800,"perimeter")
    check(g.region_world.hit_structure(Vector3(-490,0,-1030),Vector3(-454,0,-1030)),"barrier")
    check(not g.region_world.hit_structure(Vector3(-490,0,-1082),Vector3(-454,0,-1082)),"west gate")
    check(not g.region_world.hit_structure(Vector3(0,.12,-1640),Vector3(0,.12,-1500)),"open approach")
    await snap(Vector3(-424.,9.,-1041.),Vector3(-478.,1.,-1077.),"gate")
    await snap(Vector3(-145.,29.,-313.),Vector3(-361,42,-380),"office")
    await snap(Vector3(-417,37,-1175),Vector3(-319,3,-1167),"ramp")
    await snap(Vector3(-356,9,-1235),Vector3(-320,3,-1250),"west")
    await snap(Vector3(222,8,-1120),Vector3(290,4,-1096),"east")
    var p:Vector3=line.places[0]
    check(not g.pulses._parked(p+Vector3.UP*8.,p),"friendly scenery")
    line.destructible=true
    check(g.pulses._parked(p+Vector3.UP*8.,p),"flag enables alternative rules")
    check(line.contact(p+Vector3.UP*8.,p)<0 and not line.remove_at(0),"no phantom after removal")
    check(g.score==0,"no bot score")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Flight line] ",checks," checks, ",errors," errors")
    quit(int(errors>0))
