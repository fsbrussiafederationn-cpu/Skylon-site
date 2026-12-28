extends SceneTree
# Test effect layers independently of real-time performance and camera motion.
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        push_error(msg)
        failures+=1
func run():
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=true
    g.kind=0
    g.region=0
    g.range_mode=true
    g.practice_start=1
    g.quality=2
    g.sortie.preset(0).fab=2
    await g.launch()
    var a=g.arena
    var m=a._pool.multimesh
    var dots=a._bits.multimesh
    var p:Vector3=g.player.position
    var fixed:Transform3D=g.camera.transform
    for lite in [false,true]:
        g.up.mobile.prefs.reduced=lite
        for density in 3:
            g.up.mobile.prefs.smoke=density
            a._clouds.clear()
            for j in 8:a._clouds.append([p,0.,-1,.12*j])
            a._effects(.12)
            check(m.visible_instance_count>0 and m.visible_instance_count<=m.instance_count,"sprite budget")
            check(dots.visible_instance_count>0 and dots.visible_instance_count<=dots.instance_count,"debris budget")
            var flashes:=0
            for j in m.visible_instance_count:
                if m.get_instance_custom_data(j).b>.85:flashes+=1
            if DisplayServer.get_name()!="headless":check(flashes==(0 if lite else 8),"reduce flash")
            a._effects(2.9)
            check(m.visible_instance_count>0 and dots.visible_instance_count==0,"aftermath")
            a._effects(2.6)
            check(m.visible_instance_count>0,"long-lived heavy smoke")
            a._effects(8.7)
            check(m.visible_instance_count==0 and a._clouds.is_empty(),"pool clears")
            check(g.camera.transform==fixed,"no camera motion")
    g.player.position=a.centers[0]+Vector3.UP*250.
    a.tick(.06)
    var shift:Vector3=a.centers[0]-a.preview_point
    shift.y=0.
    g.player.position+=shift
    a.tick(.06)
    check(a.trigger(),"event")
    var ticks:=floori(a._falls.back().duration/.05)-1
    for j in ticks:a.tick(.05)
    check(a._clouds.is_empty(),"no early flash")
    for j in 6:a.tick(.05)
    check(g.score==2 and m.visible_instance_count>0 and dots.visible_instance_count>0,"impact")
    check(g.camera.transform==fixed,"no camera movement on impact")
    for j in 110:a.tick(.05)
    check(m.visible_instance_count>0 and dots.visible_instance_count==0,"burning site")
    g.queue_free()
    await create_timer(.8).timeout
    print("[visual_fx] checks ",checks," failures ",failures)
    quit(int(failures>0))
