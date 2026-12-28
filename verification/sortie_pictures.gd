extends "res://verification/avionics_test.gd"
## Optional release gallery for a real graphics device or Xvfb. Keep the
## profile isolated and set PZ_PICTURES to an absolute, writable directory.
var where:=OS.get_environment("PZ_PICTURES")
func shot(key:String):
    g._follow(.32)
    q.eyes.step()
    g.world.reset_physics_interpolation()
    g.hud.queue_redraw()
    for i in 4:await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    check(image.save_jpg(where.path_join("air-%s.jpg"%key),.96)==OK,"save "+key)
    print("Shot ",key)
func run():
    if DisplayServer.get_name()=="headless" or where=="" or FileAccess.file_exists(Book.dir()+Book.MAIN):
        push_error("Use an isolated, empty user directory and PZ_PICTURES")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[11,12,13,14,15,16]
    g.simulation=1
    g.quality=1
    g.sortie.data.strict=0
    var kit=g.sortie.preset(13)
    kit.visor=1
    kit.seek=1
    await fly(13,{},true,true)
    sim(24)
    await shot("tomcat")
    g.action("systems")
    check(g.paused and g.screen.panel=="ops","live systems screen")
    await shot("systems")
    g.screen._click("ops_done")
    check(not g.paused and g.phase=="flight","return from systems")
    g.action("optic")
    check(q.eyes.glasses==1 and q.eyes.layer.visible,"NV layer")
    await shot("night")
    g.action("optic")
    check(q.eyes.glasses==2 and q.eyes.layer.visible,"thermal layer")
    await shot("thermal")
    g.action("optic")
    check(q.eyes.glasses==0 and not q.eyes.layer.visible,"turn off optics")
    await fly(14,{},false)
    if g.phase=="taxi":g.action("skip")
    g.action("vector")
    g.throttle=.98
    sim(330)
    await shot("vertical")
    await fly(15,{},true,true)
    sim(30)
    await shot("b17")
    g.sortie.data.strict=2
    await fly(15,{},true,true)
    sim(10)
    await shot("stereo")
    g.sortie.data.strict=0
    await fly(16,Flight.checked({"type":4}))
    sim(10)
    await shot("pby")
    await fly(13,Flight.checked({"type":3}))
    sim(10)
    await shot("deck")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Pictures] ",ran," checks, ",failed," errors")
    quit(int(failed>0))
