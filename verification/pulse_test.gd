extends SceneTree
# Automated bot fixtures. Checks the game rule independently of the tag marker.
var g
var checks:=0
var bad:=0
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
    for i in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+id+".jpg",.96)
func run():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.range_mode=false
    g.mission=-1
    g.practice_start=0
    g.region=0
    g.quality=1
    for kind in 3:
        g.kind=kind
        await g.launch()
        var fire=g.pulses
        fire.tick(.1,true)
        check(fire._count==0,"taxi lock")
        g.phase="flight"
        g.notice_time=0.
        g.clock=30.
        g.player.air_start(kind,Vector3(0,1160,1030),0.)
        g.cam_frame=Quaternion.IDENTITY
        g.gear_down=false
        g._mechanisms(.5,Vector2.ZERO,0.)
        g.altitude=1160.
        g._follow(1.)
        var origin:Vector3=g.player.position
        var a:Node3D=g.traffic.bots[0]
        var b:Node3D=g.traffic.bots[1]
        for j in g.traffic.bots.size():
            g.traffic.bots[j].position=origin+Vector3(1500+j*90,80,0)
        a.position=origin+Vector3(75,0,-80)
        b.position=origin+Vector3(0,0,-360)
        g._closest()
        check(g.nearest==a and g.can_score,"closer visible bot marked")
        fire.tap()
        fire.tick(.01,false)
        check(fire._count==1 and not fire.held,"quick tap")
        check(not g.score and b.get_meta("round_hp")==3,"no instant credit")
        check(fire._visual.visible and fire._visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"single batch")
        var frozen:Vector3=fire._shots[0].pos
        g.paused=true
        fire.tick(1.,true)
        check(not fire.held and fire._shots[0].pos==frozen,"paused")
        g.paused=false
        g.player.turn_course(-.75)
        for i in 24:fire.tick(1./60.,false)
        check(a.get_meta("round_hp")==3 and b.get_meta("round_hp")==2 and fire.hit_flash>0.,"collision independent of marker and later turn")
        for i in 140:fire.tick(1./60.,true)
        check(g.score==0 and a.get_meta("round_hp")==3 and b.get_meta("round_hp")==2,"misses never score")
        for i in 100:fire.tick(1./60.,false)
        check(not fire._visual.visible and fire._puffs.is_empty(),"idle")
        g.player.turn_course(.75)
        g.tag_target=1
        g.sparks.start_effect(b)
        g.sparks.opponent=b
        g.warning=2.
        if kind==1:
            for j in 14:fire.tick(1./60.,true)
            await snap("burst")
            for j in 23:fire.tick(1./60.,false)
        else:
            for j in 34:fire.tick(1./60.,true)
        check(g.score==1 and b.get_meta("round_hp")==0 and b.visible,"three contacts, single score, visible wreck")
        g.traffic._eye=origin+Vector3.UP*5000.
        for i in 9000:
            if g.traffic._pilots[1].down<0.:break
            g.traffic._tumble(1,1./60.)
        check(b.get_meta("round_hp")==3 and b.visible,"fresh hp after timed return")
        check(g.tag_target==-1 and g.warning==0. and g.sparks.opponent==null,"no duplicate round score")
        for j in 95:fire.tick(1./60.,false)
        g._round(.1)
        check(g.score==1,"old marker cancelled")
        for fps in [30,60,120]:
            var n:int=fire._count
            for i in fps:fire.tick(1./fps,true)
            check(fire._count-n==10,"same cadence %d"%fps)
            for i in fps*2:fire.tick(1./fps,false)
        a.position=origin+Vector3(0,0,-620)
        b.position=origin+Vector3(0,0,-190)
        g._closest()
        for i in 15:fire.tick(1./60.,i==0)
        check(a.get_meta("round_hp")==3 and b.get_meta("round_hp")==2,"one contact per projectile")
        if kind==1:await snap("hit")
        b.position=origin+Vector3(75,0,-80)
        for i in 45:fire.tick(1./60.,false)
        check(a.get_meta("round_hp")==3,"no penetration")
        var wall:=StaticBody3D.new()
        var box:=CollisionShape3D.new()
        box.shape=BoxShape3D.new()
        box.shape.size=Vector3(55,55,2)
        wall.add_child(box)
        g.world.add_child(wall)
        wall.position=origin+Vector3(0,0,-220)
        await physics_frame
        await physics_frame
        for i in 65:fire.tick(1./60.,i<12)
        check(a.get_meta("round_hp")==3 and g.score==1,"world collision")
        wall.free()
        g.score=4
        for i in 65:fire.tick(1./60.,i<16)
        check(g.phase=="end" and g.score==5 and g.reward==150,"fifth point")
        g.to_menu()
        await process_frame
    g.queue_free()
    await create_timer(.6).timeout
    print("[Arcade shots] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
