extends SceneTree
# Run with godot --headless -s verification/speed_test.gd
# Use actual integrated displacement and the live velocity, not display values.
const Pilot=preload("res://flight/player.gd")
const DT:=1./60.
const CRUISE:=[917,1800,185]
const TOP:=[2655,2600,236]
var failures:=0
var checks:=0

func check(ok:bool,what:String):
    checks+=1
    if not ok:
        push_error(what)
        failures+=1

func fly(p,kind:int,height:float,power:float,seconds:int,breeze:=Vector3.ZERO)->float:
    p.air_start(kind,Vector3.UP*height,0.)
    p.wind=breeze
    p.velocity+=breeze
    var once:bool=false
    var distance:=0.
    var first_km:=INF
    var peak:=0.
    for i in seconds*60:
        p.tick(DT,Vector2.ZERO,0.,power,false,0.)
        distance+=p.velocity.length()*DT
        peak=maxf(peak,p.speed*3.6)
        if not once and roundi(p.speed*3.6)==TOP[kind]:
            first_km=distance*.001
            once=true
    var label:="k%d altitude %.0f throttle %.2f"%[kind,height,power]
    check(not p.crashed and not p.stalled and absf(p.position.y-height)<.01,"level flight "+label)
    check(absf(p.position.length_squared()-height*height-distance*distance)<distance*distance*.001,"world displacement "+label)
    check(absf(p.speed-(p.velocity-breeze).length())<.001,"air-relative reading "+label)
    check(peak<=TOP[kind]+.01,"speed cap "+label)
    if height>=9500. and power==1. and breeze==Vector3.ZERO:
        check(first_km<60.,"top speed reachable within one crossing "+label)
    print("[Speed] ",label," -> %.1f km/h"%[p.speed*3.6])
    return p.speed*3.6

func _initialize():
    var p=Pilot.new()
    root.add_child(p)
    for k in 3:
        check(Pilot.start_speed(k)*3.6<=CRUISE[k]+.01,"air start within cruise")
        var h:=10000. if k<2 else 600.
        var cruise:=fly(p,k,h,.70,300)
        check(roundi(cruise)==CRUISE[k],"cruise")
        var top:=fly(p,k,h,1.,120)
        check(roundi(top)==TOP[k],"maximum")
        if k<2:
            var low:=fly(p,k,500.,1.,130)
            var middle:=fly(p,k,5500.,1.,130)
            check(low<middle and middle<top,"jet altitude progression")
        var windy:=fly(p,k,h,1.,120,Vector3.FORWARD*12.)
        check(absf(windy-top)<.1 and p.velocity.length()>p.speed+11.9,"wind drift independent of cap")
    p.free()
    print("[Speed] ",checks," checks, ",failures," failures")
    quit(int(failures!=0))
