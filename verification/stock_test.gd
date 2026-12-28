extends SceneTree
const Stock=preload("res://systems/stock.gd")
const Fleet=preload("res://fleet/catalog.gd")
var checks:=0
var bad:=0

func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)

func _initialize():call_deferred("run")
func run():
    check(Fleet.PULSE.size()==Fleet.COUNT,"one row per vehicle")
    for id in Fleet.COUNT:
        var s=Stock.new()
        s.configure(id)
        check(s.remaining>0 and s.remaining==s.capacity and s.heat==0.,"full on spawn")
        var fired:=0
        while not s.locked and fired<100:
            if s.take():fired+=1
            if not s.locked:s.advance(Stock.GAP)
        check(s.locked and s.heat==100. and not s.take(),"lock %d"%id)
        s.advance(59.99/s._cool)
        check(s.locked and not s.take() and s.heat>40.,"hold")
        s.advance(.011/s._cool)
        check(not s.locked and s.heat<=40. and s.remaining==s.capacity-fired,"resume")
        for j in s.remaining:
            s.take()
            s.advance(10.)
        check(s.remaining==0 and not s.take(),"empty")
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=0
    g.free_flight=false
    await g.launch()
    g.action("skip")
    var pilot=g.traffic._pilots[0]
    var ps=g.pulses.stock
    check(ps.capacity==600 and pilot.stock.take(),"separate accounts")
    g.traffic.respawn(0)
    check(pilot.stock.remaining==pilot.stock.capacity and pilot.stock.heat==0.,"bot refill")
    g.phase="flight"
    g.player.air_start(0,Vector3(0,1400,0),0.)
    for t in 240:g.pulses.tick(1./60.,true)
    check(ps.locked and ps.remaining==560 and not g.pulses.held,"hold cap")
    var h:float=ps.heat
    g.paused=true
    g.pulses.tick(20.,true)
    check(ps.heat==h,"pause freezes recovery")
    g.paused=false
    for t in 240:g.pulses.tick(1./60.,true)
    check(not ps.locked and ps.remaining<560,"held after unlock")
    check(g._at_base(Vector3.ZERO) and not g._at_base(Vector3(4200,0,0)),"field excluded")
    g.player.airborne=false
    g.player.velocity=Vector3.ZERO
    g.player.speed=0.
    g.throttle=0.
    g.gear_down=true
    g.player.gear=1.
    g.player.position=Vector3(0,.12,0)
    g.last_air=true
    g._physics_process(1./60.)
    check(g.phase=="runway" and ps.remaining==600 and ps.heat==0.,"refill on touchdown")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.5).timeout
    print("[Stock] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
