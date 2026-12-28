extends SceneTree
# Receiver microbenchmark. Fixed time, no drawing. Not a phone FPS measurement.
var g
var p
var r
var checks:=0
var bad:=0
var total:=0
func _initialize():call_deferred("run")
func check(v:bool,s:String):
    checks+=1
    if not v:
        bad+=1
        push_error(s)
func check_rate(hz:int,minutes:int):
    var frame:=1./hz
    var prev_nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
    var prev_resources:=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
    var prev_bus:=AudioServer.bus_count
    var start:=Time.get_ticks_usec()
    var ticks:=minutes*60*hz
    for i in ticks:
        # Fixed 60 Hz physics and 30/60/120 UI. Keep the aircraft in level flight.
        if hz<60 or hz>60 and i%2==0:r.motion(p,1./60.)
        if hz<=60:r.motion(p,1./60.)
        r.tick(g,frame)
    var cost:=Time.get_ticks_usec()-start
    var nodes:=int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))-prev_nodes
    var resources:=int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))-prev_resources
    check(nodes==0,"nodes leaked")
    check(resources==0,"resources leaked")
    check(AudioServer.bus_count==prev_bus,"bus leaked")
    check(not r.playing and not r.busy(),"no warnings in stable cruise")
    total+=ticks
    print("[Budget] ",hz," Hz, ",ticks," ticks, nodes delta ",nodes,", resources delta ",resources,", buses delta ",AudioServer.bus_count-prev_bus,", wall us/tick ",snappedf(float(cost)/ticks,.001))
func run():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated test directory");quit(2);return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
    g.kind=1
    g.hangar_id=-1
    g.free_flight=false
    g.practice_start=0
    g.radio_on=false
    g.rita_on=true
    g.weather=0
    g.region=0
    await g.launch()
    g.set_process(false)
    p=g.player
    p.air_start(1,Vector3(4350.,4500.,3800.),0.)
    g.clock=30.
    g.phase="flight"
    g.altitude=2100.
    g.throttle=.6
    p.basis=Basis.IDENTITY
    p.wind=Vector3.ZERO
    p.speed=185.
    p.velocity=Vector3.FORWARD*p.speed
    g.hud._terrain_ahead=false
    p.gear=0.
    p.stalled=false
    g.dynamics.fuel=.94
    g.dynamics._forecast=0.
    r=g.radio.rita
    r._air_time=8.
    r.silence(g)
    for i in 200:
        r.motion(p,1./60.)
        r.tick(g,1./60.)
    for hz in [30,60,120]:check_rate(hz,10)
    p.speed=58.
    p.velocity=Vector3.FORWARD*58.
    g.altitude=52.
    r.tick(g,.11)
    check(r.playing and r.current=="PullUp","alerts remain available")
    g.altitude=260.
    p.velocity=Vector3(0.,8.,-145.)
    p.speed=145.
    r.tick(g,.11)
    check(not r.busy() and not r.playing,"recovery")
    for j in 128:
        r.silence(g)
        r._next.fill(0.)
        p.velocity=Vector3(0.,-.5,-58.)
        p.speed=58.
        g.altitude=52.
        r.tick(g,.11)
        check(r.current=="PullUp","warning after pause")
        g.paused=true
        r.tick(g,.11)
        check(not r.busy() and not r.playing,"pause")
        g.paused=false
        if j%8==0:await process_frame
    print("[Budget] ",total," steady ticks and 128 repetitions, ",checks," checks, ",bad," failures")
    g._clear()
    g.queue_free()
    for i in 5:await process_frame
    await create_timer(.4,true,false,true).timeout
    quit(1 if bad else 0)
