extends SceneTree
var g
var checks:=0
var failed:=0
const DT:=1./60.
func _initialize():call_deferred("run")
func check(result:bool,what:String):
    checks+=1
    if not result:
        failed+=1
        push_error(what)

func snap(key:String):
    var dir:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if dir.is_empty():return
    if is_instance_valid(g.world):g.world.reset_physics_interpolation()
    if is_instance_valid(g.hud):g.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(dir+key+".jpg",.96)

const Types=preload("res://cockpit/types.gd")
const Fleet=preload("res://fleet/catalog.gd")

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.mission=-1
    g.sortie.data.realism=1
    await g.launch()
    g.action("skip")
    g.phase="flight"
    var p=g.player
    p.air_start(1,Vector3(0.,2600.,-3800.),0.)
    g.gear_down=false
    g.altitude=2580.
    g.last_air=true
    g.throttle=.61
    g.cam_frame=p.basis.get_rotation_quaternion()
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(.2)
    var live=g.sortie.live
    g.distance_mode=2
    g._follow(.2)
    var mask=live.helmet
    live.cfg.visor=1
    var u:Vector2=g.hud.size
    var b=g.traffic.bots[0]
    for a in g.traffic.bots:a.hide()
    b.show()
    b.set_meta("team",1)
    b.position=g.camera.position-g.camera.basis.z*520.+g.camera.basis.x*80.
    g.camera.reset_physics_interpolation()
    await process_frame
    live.sensors.scan(.18)
    mask.collect(g,live,u)
    check(mask.count==1 and mask.chosen==0,"helmet brackets fresh contact")
    await snap("01-eyes")
    live.sensors.tracks[0].observe(b,false,false,.16)
    mask.collect(g,live,u)
    check(mask.count==0,"no hidden track")
    b.position=g.camera.position+g.camera.basis.z*510.
    live.sensors.tracks[0].observe(b,true,false,.16)
    mask.collect(g,live,u)
    check(mask.count==0,"no rear cue")
    b.position=g.camera.position-g.camera.basis.z*510.
    live.sensors.tracks[0].observe(b,false,true,.16)
    live.health._jammed=true
    mask.collect(g,live,u)
    check(mask.count==0,"no power")
    live.health._jammed=false
    live.cfg.visor=0
    mask.collect(g,live,u)
    check(mask.count==0,"disabled")
    g.condition.integrity[4]=0.
    p.engine=.5
    live.health.panels=Vector2(.5,.2)
    live.health.locks=5
    live.health._propulsion()
    g.cabin.gauges.refresh()
    var v=g.cabin.gauges.data
    check(v.output.x==0. and v.output.y>=.99 and v.stopped==1,"independent motors")
    check(v.locks==5 and v.angles==Vector2i(15,6),"faulted mechanics")
    live.crew.step=0
    g.cabin.gauges.refresh()
    check(g.cabin.gauges.data.step==0,"no power before startup")
    g.purchases=range(3,Fleet.COUNT)
    var unique:Dictionary={}
    for i in [3,0,1,16,13,14,2,4,5,6,7,8,9,10,11,12,15]:
        g.to_menu()
        await process_frame
        await process_frame
        check(g.select_vehicle(i),"vehicle selection "+str(i))
        g.region=3
        g.free_flight=true
        g.practice_start=1
        g.sortie.data.realism=0
        await g.launch()
        g.set_physics_process(false)
        g.distance_mode=2
        g._follow(.2)
        var cabin=g.cabin
        g.throttle=.61
        var lever:Vector3=cabin.lever.position
        g.sticks=Vector2(.81,.71)
        g.pedals=.6
        g.throttle=.9
        for n in 4:g._follow(.082)
        check(cabin.stick.rotation.z<-.2 and cabin.lever.position.z<lever.z and cabin.feet[0].position.z>cabin.feet[1].position.z,"physical controls %s"%i)
        var data=cabin.gauges.data
        check(data.height==roundi(g.altitude) and data.speed==roundi(g.player.instrument_speed()*3.6),"calibrated instruments %s"%i)
        check(cabin.type_id==i and cabin._origin==Types.EYES[i] and not unique.has(Types.PANEL[i]),"distinct layout %s"%i)
        unique[Types.PANEL[i]]=true
        g.hud.look.y=.38
        for n in 17:g._follow(.06)
        if i in [0,1,2,3,4,13,15,16]:await snap("deck-%02d"%i)
        if i in [0,3,4,5,13,14]:
            live=g.sortie.live
            live.checklist.focus(1)
            for n in 60:
                live.checklist.tick(DT)
                g._follow(DT)
            check(g.looking.is_finite() and cabin.exterior._bound,"starboard view %d"%i)
            if i in [0,3,13]:await snap("wing-%02d"%i)
    check(unique.size()==17,"fleet coverage")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[decks] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
