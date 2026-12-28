extends SceneTree
var g
var bad:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func run():
    var output:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=1
    g.quality=1
    g.mission=-1
    await g.launch()
    g.phase="flight"
    g.player.air_start(1,Vector3(0,1640,1010),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    var fx=g.air_effects
    var m=fx.marks
    var b=g.traffic.bots[0]
    var center:Vector3=g.player.position
    check(m._parts.size()==21,"player and all bots")
    b.position=center+Vector3(3,10,-55)
    m.contact(b,b.position+Vector3(1,3,2),false)
    fx.tick(.1)
    var anchor:Vector3=b.to_local(m._pool.get_instance_transform(0).origin)
    b.rotate_object_local(Vector3.FORWARD,2.)
    b.position.x+=10.
    fx.tick(.1)
    if DisplayServer.get_name()!="headless":
        check(b.to_global(anchor).distance_to(m._pool.get_instance_transform(0).origin)<.02,"body relative mark")
    check(m._pool.visible_instance_count==1 and not anchor.is_zero_approx(),"visible hit")
    for j in 17:m.contact(b,b.position+Vector3(j%5-2,3,j%9-4),true)
    fx.tick(.1)
    check(m._pool.visible_instance_count==6 and fx.clouds.visible_instance_count>0,"oldest reused with smoke")
    g.traffic.respawn(0)
    fx.tick(.1)
    check(m._pool.visible_instance_count==0,"fresh aircraft")
    g.player.basis=Basis.IDENTITY
    for p in [Vector3(-3.1,3,2),Vector3(-1.,3.,1.),Vector3(1.,3.,3.1),Vector3(0,3,-3),Vector3(4,3,3),Vector3(-4,3,3.8)]:
        m.contact(g.player,center+p,false)
    fx.tick(.1)
    check(m._pool.visible_instance_count==6,"player marks")
    if output!="":
        g.hud.hide()
        g.camera.position=center+Vector3(4.,12.,6.)
        g.camera.look_at(center+Vector3(0,2,1.))
        g.world.reset_physics_interpolation()
        for i in 3:await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_jpg(output+"marks.jpg",.96)
    fx.tick(25.)
    check(m._pool.visible_instance_count==0,"aged away")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.4).timeout
    print("[Marks] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
