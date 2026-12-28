extends SceneTree
# Isolated test data only. Evaluates figure maths using sampled poses and
# exercises controls, checkpoints, wear and ground response on the main scene.
const Pilot=preload("res://flight/player.gd")
const Coach=preload("res://physics/coach.gd")
const DT:=1./60.
var tests:=0
var failures:=0
var g
var a
var shots:=false

func _initialize():
    shots=OS.get_cmdline_user_args().has("--shots")
    call_deferred("_start")

func check(pass_:bool,title:String):
    tests+=1
    if not pass_:
        failures+=1
        print("FAIL ",title)

func picture(tag:String):
    if not shots:return
    g.hud.queue_redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg("user://"+tag+".jpg",.9)

func _judging():
    var p=Pilot.new()
    root.add_child(p)
    var c=Coach.new()
    p.air_start(1,Vector3.UP*3300.,0.)
    c.begin(1,p)
    p.velocity=Vector3.UP*20.
    p.basis=Basis(Vector3.RIGHT,1.52)
    c.tick(p,DT)
    p.speed=3.
    p.velocity=Vector3.DOWN*3.
    c.tick(p,DT)
    p.basis=Basis(Vector3.RIGHT,-.8)
    c.tick(p,DT)
    p.basis=Basis.IDENTITY
    for i in 45:c.tick(p,DT)
    check(c.result.begins_with("Колокол") and c.score>75,"bell")
    c=Coach.new()
    c.begin(2,p)
    for i in 240:
        p.position.y-=.1
        p.roll=sin(i*TAU/90.)*.6
        p.basis=Basis(Vector3.FORWARD,p.roll)
        c.tick(p,DT)
    check(c.score>85 and c.result.begins_with("Падающий"),"leaf")
    p.air_start(1,Vector3.UP*3300.,0.)
    p.speed=34.
    p.velocity=Vector3.FORWARD*34.
    c=Coach.new()
    c.begin(3,p)
    for i in 182:
        p.basis=Basis(Vector3.RIGHT,i*TAU/180.)
        c.tick(p,DT)
    check(c.score>78 and c.result.begins_with("Чакра"),"chakra")
    c=Coach.new()
    p.basis=Basis.IDENTITY
    p.velocity=Vector3.DOWN*16.
    p.stalled=true
    c.begin(4,p)
    for i in 260:
        p.position.y-=.2
        p.heading=i*TAU/205.
        p.basis=Basis(Vector3.DOWN,p.heading)*Basis(Vector3.RIGHT,-.78)
        c.tick(p,DT)
    p.stalled=false
    p.basis=Basis(Vector3.DOWN,p.heading)
    for i in 45:c.tick(p,DT)
    check(c.score>75 and c.detail.begins_with("Выход"),"spin exit")
    p.basis=Basis.IDENTITY
    c=Coach.new()
    c.begin(5,p)
    for i in 5401:c.tick(p,DT)
    check(c.finished,"90s programme")
    c=Coach.new()
    c.begin(2,p)
    p.roll=.53
    for i in 335:c.tick(p,DT)
    check(c.failed and c.detail.begins_with("Сбой"),"failure cursor")
    p.free()

func _physics_figures():
    var p=Pilot.new()
    root.add_child(p)
    for k in 3:
        p.air_start(k,Vector3.UP*3300.,0.)
        p.environment_gain=1.
        p.acro=true
        p.speed=p.takeoff_speed*1.28
        p.velocity=Vector3.FORWARD*p.speed
        p.engine=.52
        var c=Coach.new()
        c.begin(3,p)
        for i in 560:
            p.tick(DT,Vector2.DOWN,0.,1.,true,.12)
            c.tick(p,DT)
            if c.result!="":break
        check(c.score>=55. and c.result.begins_with("Чакра"),"pitch rotation on actual physics "+str(k))
    p.air_start(1,Vector3.UP*3300.,0.)
    p.acro=true
    p.speed=p.takeoff_speed*1.28
    p.velocity=Vector3.FORWARD*p.speed
    var c=Coach.new()
    c.begin(2,p)
    for i in 1300:
        p.tick(DT,Vector2(.6*cos(i*.042),0),0.,0.,true,.12)
        c.tick(p,DT)
        if c.score>0:break
    check(c.result.begins_with("Падающий") and c._cycles>=4,"leaf on actual physics")
    p.air_start(0,Vector3.UP*3300.,0.)
    p.acro=true
    p.speed=p.takeoff_speed*.52
    p.velocity=Vector3.FORWARD*p.speed+Vector3.DOWN*10.
    c=Coach.new()
    c.begin(4,p)
    var asymmetry:=0.
    for i in 1300:
        p.tick(DT,Vector2.ZERO,1. if i<480 else 0.,.74,false,.12)
        c.tick(p,DT)
        asymmetry=maxf(asymmetry,absf(p.left_lift-p.right_lift))
        if c.score>0:break
    check(asymmetry>.01,"split lift")
    check(c.result.begins_with("Штопор") and c._spin_count>0,"spin on actual physics")
    for direction in [-1.,1.]:
        p.reset_runway(0)
        p.speed=17.
        p.differential_brakes=true
        for i in 18:p.tick(DT,Vector2.ZERO,direction,0.,true,.12)
        check(signf(p.brake_balance)==direction and p.position.x*direction>0.,"differential braking")
    p.free()

func _run(ticks:int):
    for i in ticks:
        if g.phase=="end":break
        g._physics_process(DT)

func _wait_start():
    for _i in 8:
        await process_frame
        if not g.starting and g.phase!="menu":break
    check(g.phase=="flight","flight starts")

func _tap(at:Vector2):
    var e=InputEventScreenTouch.new()
    e.position=at
    e.index=0
    e.pressed=true
    root.push_input(e,true)
    e.pressed=false
    root.push_input(e,true)

func _start():
    if FileAccess.file_exists("user://pilot.cfg"):
        printerr("Use a new private XDG_DATA_HOME for academy verification")
        quit(2)
        return
    _judging()
    _physics_figures()
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.quality=0
    g.kind=1
    g.weather=0
    g.region=0
    g.simulation=2
    await process_frame
    a=g.up.aero
    check(a.pages().size()>=4,"tablet")
    g.plus.present()
    a.choose("fuel",-1)
    a.choose("slow",1)
    a.choose("exercise",1)
    a.choose("effects",1)
    check(a.prefs.fuel==90 and a.prefs.slow and a.prefs.exercise==2,"settings")
    a.choose("go",1)
    await _wait_start()
    var start:Vector3=g.player.position
    check(a.training and a.slow and g.player.acro and absf(g.dynamics.fuel-.90)<.0001,"air start")
    _run(180)
    check(absf(g.clock-1.35)<.01 and g.records._flight.seconds==0.,"time dilation")
    check(a._traces._used>=6,"path batch")
    await picture("school")
    _tap(g.hud._buttons.tag.get_center())
    check(start.distance_to(g.player.position)<.01,"touch reset")
    _run(75)
    g.action("pause")
    a.choose("save",1)
    var here:Vector3=g.player.position
    check(a._valid(a.prefs.pose),"bookmark")
    g.to_menu()
    await process_frame
    a.choose("jump",1)
    await _wait_start()
    check(here.distance_to(g.player.position)<.02,"bookmark restored")
    g.to_menu()
    await process_frame
    a.prefs.exercise=7
    a.prefs.slow=false
    a.choose("go",1)
    await _wait_start()
    _run(450)
    check(g.cabin.offline in [1,2,3] and g.distance_mode==2,"gauge challenge")
    g.to_menu()
    await process_frame
    for i in 3:
        g.kind=i
        g.weather=[0,7,8][i]
        a.prefs.field=i
        a.choose("runway",1)
        await _wait_start()
        check(a._exercise==6 and g.player.gear>.98,"trainer")
        var p=g.player
        var d=g.dynamics
        var base:Vector2=Vector2.ZERO if i==0 else p.strips[i-1]
        var height:float=p.position.y
        check(height<160.,"clear approach "+str(i))
        p.position=Vector3(base.x,.126,base.y+800.)
        p.velocity=Vector3.DOWN*6.+Vector3.FORWARD*p.speed
        p.roll=-.06
        _run(1)
        check(not p.crashed and not p.airborne and d._bounce>0. and d.legs.y>d.legs.x,"independent wheel delay")
        check(g.condition.cracked and g.condition.integrity[6]<80.,"wear")
        _run(60)
        check((d._rubber._used>0)==(g.weather==0),"rubber only on dry runway")
        check(d.roll_map.size()>5,"touchdown summary")
        await picture("runway"+str(i))
        g.distance_mode=2
        _run(2)
        await picture("glass"+str(i))
        if g.weather==8:
            p.position.x=base.x+36.
            _run(10)
            check(d._rubber._used>0,"snow ruts off strip")
        var state=Vector3.ZERO
        a._reset()
        _run(10)
        state=p.position
        g.climate.weather_fx.clock+=50.
        a._reset()
        check(absf(g.climate.weather_fx.clock)<.01,"weather restart")
        _run(10)
        check(state.distance_to(p.position)<.01,"deterministic restart")
        g.to_menu()
        await process_frame
    g.kind=0
    g.weather=0
    g.free_flight=true
    g.practice_start=1
    g.mission=-1
    g.contract=-1
    g.slalom=false
    g.range_mode=false
    g.launch()
    await _wait_start()
    var condition=g.condition
    var p=g.player
    check(not a.training and not a.slow,"regular flight restored")
    _run(2)
    condition.impact(-1.,1)
    _run(20)
    check(condition.history.size()>=4 and p.engine_ceiling<.96 and p.wing_bias<0.,"engine and wing wear")
    await picture("wear")
    p.reset_runway(0)
    p.position.x=86.
    g.throttle=0.
    g.last_air=false
    g.phase="runway"
    _run(30)
    check(condition._repairing,"park")
    _run(540)
    check(not condition._repairing and condition.integrity.min()==100.,"service restored")
    p.air_start(0,Vector3.UP*1900.,.0)
    var other:=Node3D.new()
    g.world.add_child(other)
    other.position=p.position+Vector3(3.,1.,-60.)
    g.dynamics._traffic=[other]
    g.dynamics._wake_sample=0.
    _run(5)
    check(p.wake.length()>.002,"crossing wake")
    check(g.condition._damage_taken and not a._awarded,"no clean award after damage")
    print("[Academy] ",tests," checks, ",failures," failures")
    g.to_menu()
    await process_frame
    g.queue_free()
    await process_frame
    await process_frame
    quit(int(failures!=0))
