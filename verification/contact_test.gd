extends SceneTree
var g
var checks:=0
var bad:=0
var output:=""
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        if bad<10:push_error(msg)

func snap(key:String):
    if output.is_empty():return
    g.world.reset_physics_interpolation()
    for i in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+key+".jpg",.96)

func run():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=1
    g.quality=1
    g.mission=-1
    g.region=0
    await g.launch()
    g.phase="flight"
    g.clock=30.
    g.notice_time=0.
    g.hint=""
    g.altitude=1130.
    g.player.air_start(1,Vector3(0,1640,1010),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    g.world.reset_physics_interpolation()
    var h=g.hud
    var lab=h.contacts
    var bots=g.traffic.bots
    var origin:Vector3=g.player.position
    for j in bots.size():
        bots[j].position=origin+Vector3(4000+j*90,80,0)
    bots[0].position=origin+Vector3(-80,65,-185)
    bots[1].position=origin+Vector3(145,84,-295)
    bots[2].position=origin+Vector3(-95,8,425)
    bots[3].position=origin+Vector3(165,-24,-590)
    bots[4].position=origin+Vector3(-110,7,-720)
    bots[3].set_meta("team",0)
    g._closest()
    lab.refresh(h,.2)
    lab.arrange(h)
    check(lab.count==4 and not lab.cards[4].chosen,"closest four")
    check(lab.cards[2].arrow!=Vector2.ZERO,"arrow behind")
    check(lab.cards[3].team==0 and lab.cards[1].team==1,"team colours")
    check(lab.cards[1].info.contains(bots[1].get_meta("callsign")) and lab.cards[1].info.contains(" м"),"callsign + distance")
    for i in lab.count:check(lab.order[i].box.has_area(),"space at edges")
    await snap("traffic")
    for j in 4:
        bots[j].position=origin+Vector3(1.+j*3,0,-410.-j*4)
    for k in 70:
        bots[0].position.x+=.6
        lab.refresh(h,1./60.)
        lab.arrange(h)
        for i in lab.count:
            var box:Rect2=lab.order[i].box
            check(box.has_area() and h._clear_label(box),"slot %d visible"%i)
            for j in i:check(not box.intersects(lab.order[j].box),"no overlap")
    await snap("cluster")
    bots[3].position=origin+Vector3(10000,0,0)
    bots[4].position=origin+Vector3(0,0,-2999)
    lab.refresh(h,.25)
    check(lab.cards[4].chosen,"enter")
    bots[4].position.z-=20.
    lab.refresh(h,.25)
    check(lab.cards[4].chosen,"edge hold")
    bots[4].position.z-=200.
    lab.refresh(h,.25)
    check(not lab.cards[4].chosen,"exit")
    bots[1].set_meta("round_hp",0)
    lab.arrange(h)
    check(not lab.cards[1].box.has_area(),"hide immediately on exit")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Contacts] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
