extends SceneTree
# Standalone map & apron acceptance. Isolate XDG_DATA_HOME before running.
var g
var mod
var checks:=0
var bad:=0

func _initialize():
    call_deferred("_start")

func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error("World6 "+msg)

func tap(point:Vector2,state:bool):
    var e:=InputEventScreenTouch.new()
    e.index=3
    e.pressed=state
    e.position=point
    root.push_input(e,true)

func _start():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.set_process(false)
    g.simulation=1
    g.region=0
    g.weather=0
    g.free_flight=true
    g.quality=0
    g.kind=0
    g.fps_cap=30
    g.mission=-1
    g.contract=-1
    g.practice_start=0
    g.slalom=false
    g.range_mode=false
    g.map_scale=1
    mod=g.up.world
    mod.prefs.clear()
    g.plus.active="world"
    g.plus.present()
    mod.choose("diagram",1)
    await process_frame
    var picker=g.screen.get_child(-1)
    var south:Vector2=picker.pos+picker.STOPS[1]*picker.factor
    tap(south,true)
    tap(south,false)
    await process_frame
    check(mod.stand()==1 and mod.prefs.manual,"south bay selected")
    check(g.screen.is_processing_input(),"tablet regains input")
    g.plus.close_panel()
    mod.select_stand(0)
    await g.launch()
    await physics_frame
    await physics_frame
    check(mod.ops.active and g.phase=="runway","manual ready")
    check(is_equal_approx(g.player.position.x,221.),"starts in bay")
    check(g.player.basis.z.x>.995,"facing west")
    var min_x:=1000.
    g.throttle=.48
    for i in 5400:
        g.hud.rudder=1. if g.player.position.x<33. and g.player.heading<6.26 and g.player.heading>4. else 0.
        g._physics_process(1./60.)
        min_x=minf(min_x,g.player.position.x)
        if g.phase=="end":break
        if not mod.ops.active:g.throttle=1.
        if g.player.speed>g.player.takeoff_speed+3.:g.hud.stick=Vector2(0,1.)
        if g.player.airborne:break
    check(g.player.airborne and not g.player.crashed and g.phase=="flight","taxi and takeoff via ground dynamics")
    check(absf(min_x)<12,"aligned on runway")
    check(not mod.ops.active,"manual guidance ends")
    var op=mod.ops
    op.clock=0.
    op.tick(5.)
    var v:Vector3=op.tug.position
    op.tick(15.)
    check(op.tug.position!=v,"second aircraft moves")
    var man:Vector3=op.greeter.position
    g.weather=7
    op.tick(23.)
    check(op.greeter.position.distance_to(man)>83.,"crew under cover")
    g.weather=8
    op.tick(2.)
    check(op.snow.visible and op.snow_cover.visible,"snow service")
    g.dynamics.refueling=true
    op.tick(.6)
    var truck:Vector3=op.tanker.position
    op.tick(.8)
    check(op.tanker.visible and op.tanker.position!=truck,"fuel truck")
    g.dynamics.refueling=false
    op.tick(4.)
    check(not op.tanker.visible,"fuel truck leaves")
    g.player.airborne=false
    var at:Vector2=g.region_world.strips[0]
    g.player.position=Vector3(at.x,.12,at.y)
    mod.landed=false
    mod.step(.1)
    check(mod.unlocked(3) and not mod.unlocked(4),"guest landing")
    mod.select_stand(3)
    op.taxi(3)
    check(g.player.position.distance_to(Vector3(at.x+155.,.12,at.y-230.))<.2,"guest apron")
    mod._tower_mode=true
    mod.step(.1)
    check(g.camera.position.y>35.,"tower camera")
    g.action("camera")
    check(not mod._tower_mode and g.distance_mode==0,"camera exits tower")
    g.player.airborne=true
    g.player.position=Vector3(0,500,0)
    g.player.velocity=-Vector3.BACK*100.
    g.phase="flight"
    var n=g.nav
    n.clear(g)
    n.put(g,Vector2(0,-2000))
    n.put(g,Vector2(0,-6000))
    mod._record_note("Встреча")
    mod._save_named("Долина")
    mod.choose("reverse",1)
    check(n.notes.back()=="Встреча","reverse labels")
    mod.choose("load",1)
    check(n.notes.front()=="Встреча" and g.nav_points[0].y==-2000,"load plan")
    check(n.eta(g,n.leg(g,1))=="00:40","leg ETA")
    g.player.position.z=-700
    n.tick(g,.9)
    check("Встреча" in g.notice_text,"approach note")
    g.hud.queue_redraw()
    for i in 3:await process_frame
    mod.choose("rotate",1)
    g.minimap._panel.update_map(g)
    check(g.minimap._panel.turn and g.minimap._panel.path.size()>0,"course-up and trace")
    mod.choose("track",1)
    g.minimap._panel.update_map(g)
    check(g.minimap._panel.path.is_empty(),"trace toggle")
    var mini:Vector2=g.hud._mini_rect.get_center()
    tap(mini,true)
    g.minimap._hold_start-=490
    tap(mini,false)
    for i in 2:await process_frame
    check(g.paused and g.map_visible,"hold opens chart")
    if g.map_visible:
        var c=g.screen
        check(c._zoom==10.,"inset zoom")
        c._zoom_at(Vector2.ZERO,c.MAP.get_center(),1.)
        var p:Vector2=c._point(Vector2(0,-4000))
        c._begin_pick(p)
        c._press("point")
        check(g.nav_points.size()==3 and g.nav_points[1].y==-4000.,"midpoint insert")
        c._press("undo")
        check(g.nav_points.size()==2 and n.notes[0]=="Встреча","undo")
        c.back()
    g.to_menu()
    await process_frame
    mod.prefs.manual=false
    g.practice_start=0
    g.region=0
    g.weather=0
    await g.launch()
    check(g.phase=="taxi" and not mod.ops.active,"autotaxi unchanged")
    var landmarks=g.region_world.landmarks

    landmarks.tick(3.,landmarks._focus[0])
    check(landmarks.movers.instance_count==24 and landmarks.main.rotation.y>.10,"alpine movement")
    g.to_menu()
    g.queue_free()
    for i in 6:await process_frame
    print("[World6] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
