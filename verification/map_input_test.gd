extends SceneTree
# Isolated XDG_DATA_HOME required, since real settings write pilot.cfg.
var g
var passed:=0
var failed:=0
func _initialize():call_deferred("_start")
func check(result:bool,label:String):
    if result:passed+=1
    else:
        failed+=1
        push_error(label)

func touch(finger:int,p:Vector2,kind:String):
    var sheet=g.screen
    var e:InputEvent=InputEventScreenDrag.new() if kind=="drag" else InputEventScreenTouch.new()
    e.position=sheet._origin+p*sheet._factor
    e.index=finger
    if kind!="drag":
        e.pressed=kind=="down" or kind=="double"
        e.double_tap=kind=="double"
    root.push_input(e,true)

func idle_draw():
    for i in 3:await process_frame

func _start():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.set_process(false)
    g.free_flight=true
    g.quality=0
    g.fps_cap=30
    g.mission=-1
    g.practice_start=1
    g.region=0
    g.slalom=false
    g.map_scale=3
    g.nav_points=[Vector2(3500,3500),Vector2(-6900,8340)]
    await g.launch()
    await idle_draw()
    var mini=g.minimap._panel
    check(is_instance_valid(mini),"map layer created")
    if not is_instance_valid(mini):
        print(g.hud._mini_rect," ",g.phase)
        quit(1)
        return
    check(mini.visible and mini.zoom==3,"full district visible")
    g.action("clean")
    check(g.hud.modulate.a==0.,"clean view")
    g.action("clean")
    check(g.hud.modulate.a==1. and mini.visible,"clean view restored")
    g.action("chart")
    await idle_draw()
    var chart=g.screen
    check(not mini.visible and g.paused,"chart hides inset")
    var points:Array=g.nav_points.duplicate()
    var focus:Vector2=chart._spot
    var midpoint=Vector2(348,340)
    touch(0,Vector2(268,340),"down")
    touch(1,Vector2(428,340),"down")
    touch(0,Vector2(188,310),"drag")
    touch(1,Vector2(508,310),"drag")
    touch(0,Vector2(188,310),"up")
    touch(1,Vector2(508,310),"up")
    check(absf(chart._zoom-2.)<.003,"pinch x2")
    check(chart._point(Vector2.ZERO).distance_to(Vector2(348,310))<1.,"translated centre")
    check(chart._spot==focus and g.nav_points==points,"gesture preserves selection and plan")
    check(chart._touches.is_empty() and not chart._pinching and chart._id==-2,"gesture reset")
    await idle_draw()
    if "screenshots" in OS.get_cmdline_user_args():
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("/dev/shm/p5/pinch.png")
    var point:=Vector2(-2277,-508)
    touch(0,chart._point(point),"down")
    touch(0,chart._point(point),"up")
    check(chart._spot.distance_to(point)<.2,"precise point after pinch")
    touch(0,midpoint,"double")
    touch(0,midpoint,"up")
    check(chart._zoom==1. and chart._center==Vector2.ZERO,"reset full map")
    chart.back()
    g.hud.queue_redraw()
    await idle_draw()
    check(mini.visible,"resume restores map")
    for step in 4:
        g.action("pause")
        await idle_draw()
        check(not mini.visible,"paused")
        var adv=preload("res://lobby/advanced.gd").new()
        adv.tab=1
        adv.click(g.screen,"adv_map+" if step%2==0 else "adv_map-")
        g.resume()
        g.hud.queue_redraw()
        await idle_draw()
        check((not mini.visible and g.map_scale==0 and not g.hud._mini_rect.has_area()) if step%2==0 else (mini.visible and g.map_scale==3 and g.hud._mini_rect.has_area()),"toggle map in settings")
        check(mini==g.minimap._panel,"inset layer reused")
    g.hud._mini_rect=Rect2(620,140,130,130)
    g.hud.queue_redraw()
    await idle_draw()
    check(mini.get_rect()==g.hud._mini_rect,"live HUD move")
    g.to_menu()
    await idle_draw()
    check(not is_instance_valid(mini),"inset released")
    g.queue_free()
    await idle_draw()
    print("[Map input] ",passed," passed, ",failed," failed")
    quit(int(failed>0))
