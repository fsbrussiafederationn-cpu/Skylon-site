extends SceneTree
var g
var bad:=0
var checks:=0
var output=OS.get_environment("PREVIEW_TEST_OUTPUT")
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func button(k:String):
    var zone:Rect2=g.hud._taxi_rect() if k=="enter" else g.hud._buttons[k]
    for pressed in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.position=zone.get_center()
        e.pressed=pressed
        e.index=0
        g.hud._input(e)
func run_for(seconds:float):
    for i in roundi(seconds*60.):
        g._physics_process(1./60.)
        if g.player.speed>25.001/3.6 or g.player.airborne or g.phase=="end":
            check(false,"speed or posture")
            return
func run():
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=0
    g.mission=-1
    g.free_flight=false
    g.quality=1
    await g.launch()
    await physics_frame
    var p=g.player
    var move=g.ground_drive
    var start:Vector3=p.position
    check(g.phase=="taxi" and g.hud._hit(g.hud._taxi_rect().get_center())=="taxi_control","intro option")
    button("enter")
    check(g.phase=="runway" and move.active and p.position.is_equal_approx(start),"take control without a jump")
    check(absf(p.heading-PI*1.5)<.001 and p.basis.z.x>.995,"heading transfer")
    button("gear")
    run_for(2.)
    check(p.position.x>start.x+3. and p.velocity.x>0. and move.reverse,"backward motion")
    g.throttle=1.
    run_for(2.)
    check(is_equal_approx(p.speed,move.LIMIT),"exact 25 km/h")
    if output!="":
        g.world.reset_physics_interpolation()
        for i in 3:
            g.hud.queue_redraw()
            await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_jpg(output+"taxi.jpg",.94)
    button("acro")
    check(move.active and g.throttle==0.,"no reverse jump into flight")
    g.hud.brake=true
    run_for(1.5)
    check(p.speed==0. and p.velocity==Vector3.ZERO,"brakes")
    g.hud.brake=false
    button("flap")
    g.throttle=1.
    run_for(6.)
    check(p.position.x<start.x and p.velocity.x<0.,"forward from stand")
    g.hud.rudder=1.
    run_for(1.)
    check(p.heading>PI*1.5+.05,"steering")
    g.hud.rudder=0.
    g.hud.brake=true
    run_for(1.5)
    button("acro")
    check(not move.active and g.throttle==0. and not p.crashed,"normal thrust")
    check(not g._at_base(Vector3(29000,0,-20000)),"no service off-airport")
    p.position=Vector3(0,.12,1300)
    p.turn_course(-p.heading)
    button("acro")
    check(move.active,"reenter from runway")
    button("flap")
    run_for(1.5)
    check(p.speed>.01 and p.position.z<1300.,"runway")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.5).timeout
    print("[Ground drive] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
