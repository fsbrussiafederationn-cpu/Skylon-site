extends SceneTree
# Tests all ordered success paths with scripted inputs and simulated fixes.
# Separate runs use real flight dynamics on final approach.
const C=preload("res://missions/catalog.gd")
const D=preload("res://missions/director.gd")
const B=preload("res://missions/board.gd")
const P=preload("res://flight/player.gd")
class WingStub extends Node3D:
    func set_flying(_yes):pass
class HUD extends Control:
    var brake=false
class Session extends Node:
    var mission=-1
    var player=P.new()
    var campaign={}
    var region=0
    var weather=0
    var practice_start=2
    var slalom=true
    var contract=2
    var range_mode=true
    var free_flight=false
    var kind=0
    var hud=HUD.new()
    var records={"loops":0,"rolls":0}
    var gear_down=true
    var throttle=0.
    var distance_mode=0
    var looking=Vector2.ZERO
    var paused=false
    var _pad_brake=false
    var sound=self
    var climate=self
    var phase="runway"
    var cam_frame=Quaternion.IDENTITY
    var last_air=false
    var altitude=0.
    var assist=true
    var ends=0
    var saves=0
    func _bot(_k):return WingStub.new()
    func _say(_s):pass
    func select(n):weather=n
    func cue(_key):pass
    func _ground(_pos):return .12
    func save_state():saves+=1
    func _finish(_reason,_won):
        ends+=1
        phase="end"

var g=Session.new()
var failures:=0
func _initialize():
    call_deferred("_start")

func check(ok:bool,what:String):
    if not ok:
        push_error(what)
        failures+=1

func setup(id:int):
    g.mission=id
    g.phase="runway"
    g.player.reset_runway(g.kind)
    g.hud.brake=false
    g.ends=0
    var d:=D.new()
    g.add_child(d)
    d.setup(g)
    return d

func scripted(id:int):
    var d=setup(id)
    var p=g.player
    g.paused=true
    d.tick(.12)
    check(d.elapsed==0.,"pause")
    g.paused=false
    for _i in 20:
        if d.finished:break
        if d._unloaded:
            d.tick(1.35)
            continue
        var op=d.ops[d.index]
        var a=float(op[1]) if op.size()>=2 else 0.
        p.airborne=true
        p.velocity=Vector3.FORWARD*100.
        p.roll=0.
        if d.index in d.goals:
            if d.step=="find":
                d.tick(.1)
                check(not d.tracked and not d.props.beacon.visible,"hidden")
            p.position=d.target+Vector3.BACK*45.
            d.tick(2.4 if d.step in ["scan","drift"] else .1)
        elif d.step in D.WINGS:
            var idx=d.index
            for _j in 200:
                var spacing=Vector3(-24. if d.step=="left" else 22.,12. if d.step=="above" else -14.,-60. if d.step=="lead" else 135.)
                p.position=d.props.leader.position+spacing
                d.tick(.1)
                if d.finished or d.index!=idx:break
        else:
            var dt=2.
            match d.step:
                "lift":g.altitude=a+1.
                "level","steady":dt=a+.1
                "power":g.throttle=1.
                "gas":g.throttle=a
                "tilt":p.roll=a*.65
                "look":g.looking.x=a*.8
                "center":g.looking=Vector2.ZERO
                "cabin":g.distance_mode=2
                "outside":g.distance_mode=0
                "gain":p.position.y=d._offset+a+2.
                "climb":p.position.y=a+2.
                "return":p.position.y=d._start_altitude
                "land","glide":
                    d.tick(.016)
                    p.airborne=false
                    p.speed=40.
                    p.position=Vector3(90.,.1,2000.)
                    var current=d.index
                    d.tick(.016)
                    check(d.index==current and not d._did_land,"field must not count as runway")
                    p.airborne=true
                    p.position=Vector3(0.,2.,900.)
                    d.tick(.016)
                    p.airborne=false
                    p.position.y=.12
                "brake":
                    p.airborne=false
                    g.hud.brake=true
                "stop":
                    p.airborne=false
                    p.speed=0.
                "loop":g.records.loops+=1
                "roll":g.records.rolls+=1
                "knife":p.roll=PI*.5
                "inverted":p.roll=PI
                "watch":
                    p.position.z=0.
                    g.altitude=180.
                    dt=a
            d.tick(dt)
    d.tick(.1)
    check(d.won and d.finished and g.ends==1 and d.xp>0 and d.gold>0 and not d.summary().is_empty() and d.id==id,"scripted %d %d %s"%[id,g.kind,d.step])
    d.free()

func approach(id:int):
    var d=setup(id)
    var p=g.player
    var dt:=1./60.
    for _i in 4200:
        if d.finished or p.crashed:break
        if not p.airborne:
            g.hud.brake=true
            g.throttle=0.
        p.tick(dt,Vector2.ZERO,0.,g.throttle,g.hud.brake,.12)
        g.altitude=p.position.y-.12
        d.tick(dt)
    check(d.won and not p.crashed,"Approach %d %d"%[id,g.kind])
    print("Final ",g.kind," ",id," won=",d.won," crashed=",p.crashed," pos=",p.position," vel=",p.velocity)
    d.free()

func race_run():
    var d=setup(31)
    var p=g.player
    var dt:=1./60.
    for _i in ceili(d.deadline/dt)+5:
        if d.finished or p.crashed:break
        p.tick(dt,Vector2.ZERO,0.,1.,false,.12)
        g.altitude=p.position.y-.12
        d.tick(dt)
    print("Race ",g.kind," ",d.won," ",d.elapsed," / ",d.deadline," index ",d.index," pos ",p.position)
    check(d.won and not p.crashed,"straight race %d"%g.kind)
    d.free()

func pair_run():
    var d=setup(24)
    var p=g.player
    var dt:=1./60.
    for _i in 420:
        if d.finished or p.crashed:break
        p.tick(dt,Vector2.ZERO,0.,.47,false,.12)
        g.altitude=p.position.y-.12
        d.tick(dt)
    print("Wing ",g.kind," ",d.won," distance ",d.props.leader.position-p.position)
    check(d.won and not p.crashed,"maintain spacing %d"%g.kind)
    d.free()

func _start():
    root.add_child(g)
    g.add_child(g.player)
    var c={}
    var now=C.day()
    var daily=C.daily(now)
    check(not C.unlocked(c,1),"story lock")
    check(C.bonus(c,daily,now)==80,"daily")
    var points=C.commit(c,daily,21.,now,1)
    check(C.bonus(c,daily,now)==0 and points.y==points.x*2+80,"single payout")
    C.commit(c,daily,22.,now,0)
    check(C.best(c,daily)==21. and c["plane"+str(daily)]==1,"best")
    for n in 2:C.commit(c,n,5.,now,1)
    check(C.weekly_total(c,now)==3 and C.bonus(c,3,now)==200 and C.bonus(c,0,now)==0,"weekly")
    check(C.weekly_total(c,now+7)==0,"calendar")
    var b:=B.new()
    b.game=g
    g.add_child(b)
    b._action("tab3")
    b._action("next")
    b._action("select")
    check(g.saves==1 and g.mission==29 and g.free_flight and not g.slalom and not g.range_mode and g.contract==-1 and g.region==2 and g.weather==3,"board")
    for kind in 3:
        g.kind=kind
        for id in C.MISSIONS.size():scripted(id)
        for id in [9,16,22]:approach(id)
        race_run()
        pair_run()
    var race=setup(31)
    race.tick(race.deadline+.1)
    check(race.finished and not race.won and race.gold==0,"timeout")
    race.free()
    var wrong=setup(26)
    g.player.position=wrong.props.leader.position+Vector3(70,0,50)
    wrong.tick(.12)
    check(wrong.progress==0. and not wrong.finished,"wrong side")
    wrong.free()
    var scan=setup(19)
    g.player.position=scan.target
    scan.tick(1.6)
    g.player.roll=.87
    scan.tick(.04)
    check(scan.progress==0. and scan.index==0,"scan cancelled by bank")
    scan.free()
    var low=setup(23)
    g.player.airborne=false
    low.tick(.1)
    check(low.finished and not low.won and low.gold==0,"failed go-around")
    low.free()
    var watch=setup(47)
    watch.tick(26.)
    watch.tick(.1)
    check(g.weather==8,"weather")
    g.player.position.x=12345.
    watch.tick(.2)
    check(watch.progress==0.,"out of bounds")
    watch.free()
    g.hud.free()
    g.free()
    print("[MISSIONS] 150 scripted runs, 9 approaches, 3 races, 3 pair flights. Failures = ",failures)
    quit(1 if failures>0 else 0)
