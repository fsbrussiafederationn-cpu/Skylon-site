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

const Panels=preload("res://sortie/spars.gd")
const Sections=Panels.Sections
func vertices(m:Mesh)->int:
    var n:=0
    if m:
        for i in m.get_surface_count():n+=m.surface_get_array_len(i)
    return n

func faces(m:Mesh)->int:
    var n:=0
    if m:
        for i in m.get_surface_count():n+=maxi(m.surface_get_array_index_len(i),m.surface_get_array_len(i) if m.surface_get_array_index_len(i)<=0 else 0)
    return n/3

func run():
    var local:=Panels.new()
    for id in 17:
        local.reset(id)
        local.mark(0,37.,Vector3.LEFT,.5,Vector2.ZERO)
        local.mark(1,37.,Vector3.RIGHT,.5,Vector2.ZERO)
        check(local.pending()==0,"isolated holes %d"%id)
        local.mark(1,37.,Vector3.RIGHT,.5,Vector2.ZERO)
        check(local.pending()==(2 if id!=13 else 4),"same section %d"%id)
        local.reset(id)
        local.mark(2,70.,Vector3.LEFT,.5,Vector2.ZERO)
        check(local.jam.x==.5 and local.stuck.x==0. and local.stuck.y<0.,"local jam %d"%id)
        for i in 120:local.load_step(DT,5.,6.,0.)
        check(local.pending()>0,"delayed fracture %d"%id)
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
    var kit=live.sections
    var h=live.health
    var rack=g.craft.wing
    var body=kit.bodies[p]
    check(kit.bodies.size()==21,"player and 20 bots")
    for actor in kit.bodies:
        var entry=kit.bodies[actor]
        var total:=0
        var count:=0
        for part in entry.pieces:
            total+=vertices(part.mesh)
            count+=faces(part.mesh)
        check(total<=vertices(entry.skin.mesh)*1.48,"compact vertices")
        check(count==faces(entry.skin.mesh),"no lost triangles")
    var tip:=Vector3(-6.,2.34,2.1)
    var root_hit:=Vector3(-3.45,2.33,1.97)
    check(h.spar.classify(tip)==0 and h.spar.classify(root_hit)==2,"left panel coordinates")
    g.sticks.x=.62
    h.strike(0,37.,tip)
    check(h.spar.detached==0 and rack.count==6,"resists one hit")
    h.strike(0,19.,tip)
    check(h.spar.bend_mask()==1 and body.bent==1 and body.root.visible,"warning before separation")
    check(body.groups[1].basis!=Basis.IDENTITY and body.groups[2].basis==Basis.IDENTITY,"left only bends")
    check(rack.slots[4].y>rack.anchors[4].y and rack.slots[5]==rack.anchors[5] and rack.count==6,"outer station attached during flex")
    g.camera.position=p.position+Vector3(-1.,3.7,13.4)
    g.camera.look_at(p.position+Vector3(-3.5,2.4,.4))
    await snap("00-buckle")
    h.strike(0,18.,tip)
    check(body.bent==0 and rack._tilt[0]==Transform3D.IDENTITY,"wear silhouette no longer bent after loss")
    check(h.spar.lost(1) and not h.spar.lost(2),"outer left")
    check(rack.count==5 and rack.capacity==5,"one rail lost")
    check(body.skin.visible==false and body.root.visible,"panels replace whole")
    var scrap=body.groups[1]
    var before:Vector3=scrap.global_position
    kit.tick(.13)
    check(scrap.global_position.distance_to(before)>4.,"debris travels separately")
    check(not scrap.is_ancestor_of(p) and not p.is_ancestor_of(scrap) and scrap.visible,"independent piece")
    h.before()
    check(p.panel_lift<1. and p.wing_bias<0. and p.roll_authority<1.,"lost lift")
    var partial:float=p.wing_bias
    h.adjust(1)
    h.before()
    check(p.wing_bias>partial,"trim")
    for i in 5:kit.tick(.019)
    g.camera.position=p.to_global(Vector3(0.,17.,11.))
    g.camera.look_at(p.to_global(Vector3(0.,1.4,0.)),p.basis.y)
    g.camera.fov=52.
    await snap("01-tip")
    h.strike(2,61.,root_hit)
    h.strike(4,43.,root_hit)
    g.flap_down=true
    g._mechanisms(2.,Vector2(1.,.1),0.)
    check(h.panels.x<.01 and h.panels.y>.95 and g.craft.panel_flaps==h.panels,"asymmetric flaps")
    for i in 100:h.structural_load(DT,7.4)
    check(h.spar.missing(0) and not h.spar.missing(1),"weak root tears off")
    check(rack.count==3 and rack.capacity==3,"wing carried away two rails")
    check(live.logbook.events.size()>=5,"causal flight log")
    kit.tick(.21)
    await snap("02-root")
    h.strike(Panels.MOTOR,120.,Vector3(-1.,2.,4.))
    h.before()
    check(p.asymmetry<0. and p.engine_ceiling>=.45 and p.engine_ceiling<=.55 and g.craft.engine_out==1,"one live engine")
    h.strike(Panels.DISH,110.,Vector3(0.,2.,-8.))
    check(not h.radar_on() and live.radar_range()==0.,"radar isolated")
    h.strike(Panels.TANK,58.,Vector3.ZERO)
    h.tick(DT)
    var time_left:int=h.fuel_time()
    check(h.leak>0. and time_left>0 and h._fuel_trace.emitting,"leak and forecast")
    h.mark(1,180.)
    g.gear_down=true
    g._mechanisms(4.,Vector2.ONE,0.)
    check(p.gear<.1 and h.jammed_gear,"main release jammed")
    p.speed=110.
    h.gravity_release()
    g._mechanisms(4.,Vector2.ONE,0.)
    check(p.gear>.98 and h.locks==7 and h.released,"reserve release")
    h.strike(Panels.LEG,92.,Vector3(1.,.11,1.))
    g._mechanisms(.01,Vector2.ZERO,0.)
    check(h.locks==5 and not g.craft._parts.LegR.visible,"missing right gear")
    h.restore()
    h.before()
    g._mechanisms(DT,Vector2.ZERO,0.)
    check(rack.count==3 and rack.capacity==6 and not rack.broken,"no free missiles on repair")
    check(p.panel_lift==1. and p.asymmetry==0. and not h.spar.detached and not body.root.visible and body.skin.visible,"repair")
    var foe
    for actor in g.traffic._pilots:
        if actor.wing:
            foe=actor
            break
    var idx:int=g.traffic.bots.find(foe.node)
    for i in 2:g.traffic.strike(foe.node,foe.node.to_global(Vector3(6.,2.,1.)))
    check(foe.spar.lost(2) and foe.patrol.broken and foe.wing.count==5,"same bot fracture")
    g.traffic.respawn(idx)
    check(foe.wing.count==6 and not foe.spar.detached and not kit.bodies[foe.node].lost,"reset bot panels")
    for i in 17:
        var stage:=Node3D.new()
        g.world.add_child(stage)
        var model=load("res://planes/aircraft.gd").new()
        stage.add_child(model)
        model.setup(i,false)
        model.show_slots()
        model.set_flying(true)
        kit.bind(stage,model)
        var entry=kit.bodies[stage]
        check(kit.detach(stage,3,Vector3.BACK*14.),"part detached %d"%i)
        if i==13:check(not model._fleet_model.wing_panels[0].visible,"F14 pivot captured")
        if i in [0,1,11,12,13,14]:check(entry.groups[6].mesh!=null,"jet canopy")
        kit.tick(.14)
        kit.restore(stage)
        check(entry.skin.visible and not entry.root.visible,"restored %d"%i)
        if i==13:check(model._fleet_model.wing_panels[0].visible,"F14 pivot reattached")
        stage.hide()
    check(kit._pool.size()==10,"bounded debris")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[structure] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
