extends SceneTree
var g
var bad:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    if not v:
        bad+=1
        push_error(msg)
func candidate()->Vector3:
    for x in [-125.,-85.,-70.,-55.,-46.]:
        var at:=Vector3(x,0.,906.)
        var base:float=g._ground(at)
        if base<=-10.:continue
        var valid:=true
        for n in 66:
            var sample:=at+Vector3.FORWARD*(n*10.)
            if absf(g._ground(sample)-base)>1. or g.region_world.hit_structure(sample,sample+Vector3.FORWARD*10.):valid=false
        if valid:
            at.y=base+.006
            return at
    return Vector3.INF
func snap():
    var output:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if output.is_empty():return
    g._follow(1.)
    g._mechanisms(.5,Vector2.ZERO,0.)
    g._tips(0.)
    g.world.reset_physics_interpolation()
    for i in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+"field.jpg",.96)
func run():
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.set_process(false)
    g.free_flight=true
    g.simulation=0
    g.weather=0
    g.quality=0
    g.mission=-1
    g.contract=-1
    g.practice_start=0
    g.slalom=false
    g.range_mode=false
    for i in 5:
        g.region=i
        g.kind=(i+1)%3
        await g.launch()
        var at=candidate()
        check(at.is_finite(),"site unavailable "+str(i))
        if at.is_finite():
            for kind in [g.kind]:
                var p=g.player
                p.air_start(kind,at,0.)
                p.speed=p.takeoff_speed*1.12
                p.velocity=Vector3.FORWARD*p.speed+Vector3.DOWN*1.4
                p.gear=1.
                g.gear_down=true
                g.phase="flight"
                g.throttle=0.
                g.last_air=true
                g.hud.brake=true
                g._physics_process(1./60.)
                print("site ",i," xyz ",at," touchdown ",g.phase," ",g.notice_text)
                check(g.phase=="runway" and not p.crashed and g.dynamics.last_strip==-1 and g.notice_text.contains("Грунт"),"arrival "+str(i))
                if i==0:await snap()
                for t in 360:g._physics_process(1./60.)
                check(g.phase=="runway" and p.speed<.2,"stopped "+str(i))
                g.throttle=1.
                g.hud.brake=false
                g.hud.stick=Vector2.DOWN
                for t in 750:
                    g._physics_process(1./60.)
                    if g.phase=="flight" or g.phase=="end":break
                print("depart ",g.phase," ",p.position)
                check(g.phase=="flight" and not p.crashed,"depart "+str(i))
        g.to_menu()
        await process_frame
    g.queue_free()
    await create_timer(.5).timeout
    print("Map run errors ",bad)
    quit(int(bad>0))
