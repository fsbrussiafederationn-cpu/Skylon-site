extends SceneTree
# Standalone stop on the main runway. Advance the game clock, never wall time.
var g
var output=OS.get_environment("PREVIEW_TEST_OUTPUT")
var bad:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func snap(label:String,close:=false):
    if output.is_empty():return
    if close:
        g.hud.hide()
        g.camera.position=g.player.position+Vector3(-10.,7.6,22.)
        g.camera.look_at(g.player.position+Vector3(0,1.9,9.))
        g.camera.fov=52.
    else:
        g.hud.show()
        g._follow(1.)
    g.world.reset_physics_interpolation()
    for i in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+label+".jpg",.96)
func run():
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.quality=1
    g.mission=-1
    await g.launch()
    await physics_frame
    g.action("skip")
    var wing=g.craft.wing
    var p=g.player
    var s=g.turnaround
    check(s!=null and not s.visible,"service built once")
    var early:=get_node_count()
    var ids:Array=s.find_children("*","",true,false).map(func(a):return a.get_instance_id())
    var pool:RID=s.cargo.get_rid()
    for i in 6:wing.pop()
    p.speed=0.
    p.position=Vector3(3200.,.12,3500.)
    s.tick(g,75.)
    check(not s.visible and wing.count==0,"off field")
    p.position=Vector3(0.,.12,320.)
    p.speed=6.9
    s.tick(g,60.)
    check(not s.active,"active taxi")
    p.speed=0.
    g.throttle=.2
    s.tick(g,60.)
    check(not s.active,"no automatic credit at idle velocity with throttle")
    g.throttle=0.
    g.notice_time=0.
    for i in 30:g._physics_process(1./60.)
    check(s.visible and s.active and s.cargo.visible_instance_count==6,"begins with truck and stock")
    var x:float=s.truck.position.x
    s.tick(g,10.5)
    check(absf(s.truck.position.x-x)>18. and s.crew[0].visible,"approach")
    await snap("truck",true)
    s.tick(g,17.)
    check(s.mobile.visible and s.cargo.visible_instance_count==5 and wing.count==0,"one moving prop")
    await snap("service")
    await snap("crane",true)
    var clock:float=s.elapsed
    g.paused=true
    s.tick(g,120.)
    check(wing.count==0 and is_equal_approx(clock,s.elapsed),"no paused time")
    g.paused=false
    s.tick(g,23.)
    check(s._cart.visible and s.mobile.visible,"crew")
    await snap("workers",true)
    s.tick(g,8.99)
    check(wing.count==0 and is_equal_approx(s.elapsed,59.99),"not early")
    s.tick(g,.01)
    check(wing.count==1 and s.active and s.elapsed<.001,"60 seconds")
    s.tick(g,37.)
    g.throttle=.25
    s.tick(g,1.)
    check(not s.active and wing.count==1 and not s.mobile.visible,"leaving keeps only finished slots")
    s.tick(g,8.)
    check(not s.visible,"clear apron")
    g.throttle=0.
    s.tick(g,59.)
    check(wing.count==1 and s.elapsed==59.,"no interrupted credit")
    s.tick(g,1.)
    check(wing.count==2,"return")
    s.tick(g,240.)
    check(wing.count==6 and not s.active,"remaining four")
    s.tick(g,12.)
    check(wing.count==6 and not s.visible,"no duplicate")
    for i in 6:wing.pop()
    var nodes:=get_node_count()
    print("[Turnaround] scene at start/after drawing ",early,"/",nodes,"  service nodes ",ids.size())
    for i in 21600:
        s.tick(g,1./60.)
        if i%3600==3598:check(wing.count==i/3600,"hold until last tick")
        if i%3600==3599:check(wing.count==(i+1)/3600,"one credit per minute")
    check(get_node_count()==nodes,"no node creation during 21600 uninterrupted ticks")
    check(ids==s.find_children("*","",true,false).map(func(a):return a.get_instance_id()) and pool==s.cargo.get_rid(),"unchanged service scene and prop pool across arrivals")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.6).timeout
    print("[Turnaround] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
