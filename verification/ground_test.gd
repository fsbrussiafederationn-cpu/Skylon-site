extends SceneTree
# Contact regression tests use fixed clocks and independent terrain fixtures.
const Pilot=preload("res://flight/player.gd")
const Regions=preload("res://maps/regions.gd")
var p=Pilot.new()
var checks:=0
var bad:=0
var step:=1./60.
var shape:="plain"
func _initialize():call_deferred("run")
func check(ok:bool,what:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(what+" at "+str(p.position)+" air="+str(p.airborne)+" speed="+str(p.speed))

func height(at:Vector3)->float:
    match shape:
        "ocean":return -12.
        "coast":return -6.
        "slope":return 90.+(2000.-at.z)*.025
        "cliff":return 90.+(2000.-at.z)*.71
        "ridge":return 90.-absf(at.x-5000.)*.6
        "step":return 99. if at.z<1993. else 90.
        "wave":return 90.+sin((2000.-at.z)*.6)*.08
    return 90.

func start(k:int,terrain: String="plain",sink:float=2.,ratio:float=1.15):
    shape=terrain
    var at:=Vector3(5000,0,2000)
    at.y=height(at)+.002
    p.air_start(k,at,0.)
    p.gear=1.
    p.speed=ratio*p.takeoff_speed
    p.velocity=Vector3.FORWARD*p.speed+Vector3.DOWN*sink

func advance(control:=Vector2.ZERO,thrust:=0.,brake:=false):
    p.tick(step,control,0.,thrust,brake,height(p.position))

func cycle(k:int,rate:int):
    step=1./rate
    for terrain in ["plain","wave","coast","slope"]:
        start(k,terrain)
        advance()
        var label:="%s k=%d rate=%d"%[terrain,k,rate]
        check(not p.crashed and not p.airborne and p.strip_index(p.position)<0,"off-strip touchdown "+label)
        for i in range(rate*6):advance(Vector2.ZERO,0.,true)
        check(not p.crashed and not p.airborne and p.speed<.1,"rolled to stop "+label)
        check(absf(p.position.y-height(p.position))<.002,"wheel datum "+label)
        for i in range(rate*12):
            advance(Vector2.DOWN,1.)
            if p.airborne:break
        for i in range(rate):advance(Vector2(0.,.42),1.)
        check(p.airborne and not p.crashed and p.position.y-height(p.position)>1.,"depart "+label)
    for terrain in ["ocean","cliff","ridge","step"]:
        start(k,terrain)
        for i in rate:advance()
        check(p.crashed,"unsafe "+terrain)
    start(k,"plain",13.)
    advance()
    check(p.crashed,"hard arrival")
    start(k)
    p.basis=Basis(Vector3.BACK,.81)
    advance()
    check(p.crashed,"wing first")
    start(k)
    p.basis=Basis(Vector3.RIGHT,-.41)
    advance()
    check(p.crashed,"nose first")
    start(k,"plain",.9,2.4)
    advance()
    check(p.brushed and p.airborne and not p.crashed,"fast gentle skim")
    start(k,"plain",6.,2.4)
    advance()
    check(p.crashed,"fast hard collision")
    if k==2:return
    start(k,"plain",1.)
    p.gear=0.
    advance()
    check(p.airborne and not p.crashed and p.brushed and p.velocity.y>0.,"gear-up skim")
    p.position.y=90.002
    p.velocity.y=-1.
    advance()
    check(not p.crashed and not p.airborne and p.skidding,"second gentle touch becomes a slide")
    var entry:float=p.speed
    for i in rate*15:advance(Vector2.DOWN,1.)
    check(not p.crashed and not p.airborne and p.speed<.1 and entry>5.,"skid friction under power")
    p.gear=1.
    advance()
    check(not p.skidding,"restored wheels")
    start(k,"plain",3.9)
    p.gear=0.
    advance()
    check(not p.crashed and p.brushed,"recoverable gear-up scrape")
    start(k,"plain",7.9)
    p.gear=0.
    advance()
    check(p.crashed,"hard arrival without wheels")
    start(k,"plain",2.,2.8)
    p.basis=Basis(Vector3.BACK,.22)
    advance()
    check(not p.crashed and p.airborne and p.brushed,"fast shallow brush at 12 degrees")
    for j in 3:
        p.position.y=90.002
        p.velocity.y=-1.
        advance()
        check(not p.crashed,"successive low pass contacts")
    start(k,"slope",4.)
    p.basis=Basis(Vector3.BACK,.32)
    advance()
    check(not p.airborne and not p.crashed,"angled contact on shallow ground")

func run():
    root.add_child(p)
    p.sample_ground=height
    for k in 3:
        for rate in [30,60,120]:cycle(k,rate)
    var region=Regions.new()
    region._register(Vector3(1000,92,0),Vector3(5,6,5))
    check(region.hit_structure(Vector3(1000,90,16),Vector3(1000,90,-16)),"swept building collision")
    check(not region.hit_structure(Vector3(1010,90,16),Vector3(1010,90,-16)),"clear of building")
    region.free()
    p.free()
    print("[Ground] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
