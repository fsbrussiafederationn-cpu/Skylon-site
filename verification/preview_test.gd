extends SceneTree
# Isolated graphic fixtures. Check the last animation keyframe, occlusion by
# touch controls and the two different indicators for in-view/out-of-view.
const Marker=preload("res://systems/clip_preview.gd")
var checks:=0
var bad:=0
var g
var output:=""
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func snap(id):
    if output.is_empty():return
    g.world.reset_physics_interpolation()
    for j in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+id+".jpg",.96)
func run():
    root.size=Vector2i(1280,720)
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=true
    g.range_mode=true
    g.map_scale=1
    g.quality=1
    g.mission=-1
    g.practice_start=0
    for k in 2:
        g.kind=k
        await g.launch()
        # No camera motion between the samples. Bypass the renderer's history
        # of the camera in the lobby after each test teleport.
        g.camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        var a=g.arena
        check(not a.preview_point.is_finite(),"not during taxi")
        g.phase="flight"
        g.instruments[0]=true
        g.hud._sync_options()
        g.notice_time=0.
        g.clock=30.
        var actor=g.player
        actor.air_start(k,Vector3(0,39,1030),0.)
        g.cam_frame=Quaternion.IDENTITY
        g.gear_down=false
        g._mechanisms(.5,Vector2.ZERO,0.)
        g.altitude=39.
        g._follow(1.)
        g.world.reset_physics_interpolation()
        var previous:=0.
        for tempo in [85,145,204,290]:
            actor.speed=tempo
            actor.velocity=Vector3.FORWARD*tempo
            a.tick(.05)
            var key:Vector3=a.preview_point
            var delta:=Vector2(key.x-actor.position.x,key.z-actor.position.z)
            check(delta.length()>previous,"clip change")
            previous=delta.length()
            if k==1:await snap("preview"+str(tempo))
            var info=Marker.zone(g.hud,key)
            check(info.has("box") and g.hud._clear_label(info.box),"control overlap")
            check(info.box.get_center().y<g.hud.size.y*.5 and not info.box.intersects(g.hud._reserved[5]),"above nose and clear of central instruments")
            if tempo==204:
                check(not info.edge,"visible point")
                var expected:Vector2=g.camera.unproject_position(key)/Vector2(g.camera.get_viewport().size)*g.hud.size
                check(info.box.get_center().distance_to(expected)<.1,"precise circle")
                var silhouette:Vector2=g.camera.unproject_position(actor.position)/Vector2(g.camera.get_viewport().size)*g.hud.size
                check(info.box.get_center().distance_to(silhouette)>130.,"clear of aircraft centre")
            var hold:Transform3D=g.camera.transform
            check(a.trigger(),"start")
            var active=a._falls.back()
            check(active.end.is_equal_approx(key),"preview locked on tap")
            var prev_height:float=active.piece.position.y
            var last:float=0.
            for j in 4:
                a.tick(active.duration*.15)
                var cur:float=active.piece.position.y
                check(prev_height-cur>last,"increasing downward motion")
                last=prev_height-cur
                prev_height=cur
            if k==1 and tempo==204:await snap("after")
            actor.speed=55.
            actor.turn_course(.27)
            for i in 200:
                if a._falls.is_empty():break
                a.tick(.05)
            check(a._falls.is_empty() and not a._clouds.is_empty(),"clip completes")
            if a._clouds.is_empty():continue
            check(a._clouds.back()[0].distance_to(key)<.01,"event matches last keyframe")
            check(g.camera.transform==hold,"no camera motion")
            actor.turn_course(-.27)
            a._clouds.clear()
            a._pool.multimesh.visible_instance_count=0
            a._bits.multimesh.visible_instance_count=0
        actor.roll=.48
        actor.pitch=.21
        if k==1:await snap("bank")
        actor.roll=0.
        actor.pitch=0.
        actor.position.y=2100.
        g.altitude=2100.
        g._follow(1.)
        g.world.reset_physics_interpolation()
        a.tick(.05)
        if k==1:await snap("edge")
        var edge_info=Marker.zone(g.hud,a.preview_point)
        check(edge_info.get("edge",false),"outside view")
        check(edge_info.box.end.y<g.hud.size.y*.5,"edge icon above aircraft")
        check(g.hud._reserved[5].get_center().is_equal_approx(g.hud.size*.5),"screen centre")
        g.camera.rotate_y(PI)
        g.camera.reset_physics_interpolation()
        check(Marker.zone(g.hud,g.camera.to_global(Vector3(0,0,85))).get("edge",false),"behind camera")
        for i in a.stock:
            check(a.trigger(),"spare")
            a.tick(.42)
        check(not a.preview_point.is_finite(),"hidden when empty")
        check(not a._falls.is_empty() and a._falls.back().end.is_finite(),"active circle even on last drop")
        check(a._falls.back().duration>4.5,"upper band takes longer")
        g.to_menu()
        await process_frame
    g.queue_free()
    await create_timer(.8).timeout
    print("[Clip display] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
