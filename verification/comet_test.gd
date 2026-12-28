extends SceneTree
# Automated button gestures on throwaway demo profiles only.
var checks:=0
var failed:=0
var g
var output=OS.get_environment("FLEET_SHOTS")
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func touch(k:String,on:bool,finger:=2,cancel:=false):
    var e=InputEventScreenTouch.new()
    e.position=g.hud.get_global_transform_with_canvas()*g.hud._buttons[k].get_center()
    e.index=finger
    e.pressed=on
    e.canceled=cancel
    root.push_input(e,true)
func ticks(n):
    for i in n:g._physics_process(1./60.)
func snap(name:String):
    if output.is_empty():return
    g.world.reset_physics_interpolation()
    g.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+"/"+name+".jpg",.96)
func run():
    if FileAccess.file_exists(preload("res://career/profiles.gd").dir()+"pilot.cfg"):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    current_scene=g
    g.set_physics_process(false)
    g.region=0
    g.quality=1
    g.gold=1465
    for id in [3,4]:
        g.screen.open_shop(id)
        g.screen._click("match")
        for f in 30:
            await process_frame
            if not g.starting:break
        await process_frame
        var v=g.comet_view
        check(not g.free_flight and g.traffic.bots.size()==20 and v.remaining==60,"practice match "+str(id))
        check(g.hud._buttons.has("watch"),"follow button")
        for key in g.hud._buttons:
            if key not in ["watch","skip"]:check(not g.hud._buttons.watch.intersects(g.hud._buttons[key]),"button "+key)
        g.action("gear")
        ticks(315)
        g.action("acro")
        ticks(250)
        check(g.player.airborne,"airborne")
        await snap("base"+str(id))
        touch("tag",true)
        check(v.remaining==59,"first tap")
        ticks(26)
        check(v.remaining==57,"hold")
        touch("watch",true,3)
        touch("watch",false,3)
        ticks(4)
        check(v.live,"watch while holding")
        var pinned=v._watched
        ticks(10)
        check(pinned==v._watched,"no cutting away on repeats")
        if not output.is_empty():ticks(21)
        await snap("view"+str(id))
        touch("tag",false)
        var count:int=v.remaining
        ticks(115)
        check(v.remaining==count and v.live and pinned==v._watched,"watch continues after release")
        ticks(430)
        check(v.remaining==count and not v.live and v._saved_fov==0.,"auto return at end of clip")
        touch("watch",true,3)
        touch("watch",false,3)
        check(v.armed,"arm")
        touch("tag",true)
        ticks(2)
        check(v.live,"auto watch")
        touch("watch",true,3)
        touch("watch",false,3)
        ticks(3)
        check(not v.live,"manual return")
        touch("tag",false,2,true)
        count=v.remaining
        ticks(20)
        check(v.remaining==count,"cancel gesture")
        touch("tag",true)
        g.action("pause")
        count=v.remaining
        ticks(35)
        g.resume()
        ticks(20)
        check(v.remaining==count,"pause interruption")
        g.warning=0.
        g.alert_time=200.
        touch("tag",true)
        for f in 785:
            g._physics_process(1./60.)
            if g.phase=="end":break
        touch("tag",false)
        check(v.remaining==0,"drain to zero")
        g.action("tag")
        check(v.remaining==0,"zero floor")
        g.to_menu()
        for f in 7:await process_frame
        g=current_scene
        g.set_physics_process(false)
        check(g.gold==1465 and g.purchases.is_empty(),"wallet")
    g.queue_free()
    await create_timer(.48).timeout
    print("[Comet] ",checks," checks, ",failed," failures")
    quit(1 if failed>0 else 0)
