extends SceneTree
var count:=0
var failures:=0
const C=preload("res://flight/controls.gd")
func check(ok:bool):
    count+=1
    if not ok:
        failures+=1
        push_error("Control check #"+str(count))
func _initialize():
    var c=C.new()
    var v=C.DEFAULT.duplicate()
    c.reset(v)
    var dt:=1./60.
    check(c.stick(Vector2(.25,-.6),1.,dt).is_equal_approx(Vector2(.25,-.6)))
    v[0]=10
    check(c.stick(Vector2(.08,.02),1.,dt).is_zero_approx())
    check(c.stick(Vector2.ONE,1.,dt).is_equal_approx(Vector2.ONE))
    v[0]=0
    v[1]=50
    v[2]=150
    v[3]=50
    var adjusted:=c.stick(Vector2(.5,.5),1.,dt)
    check(adjusted.x<.5 and adjusted.y>.5)
    check(is_equal_approx(c.pedals(-.5),-.25))
    v[4]=100
    c.reset(v)
    check(c.stick(Vector2.ONE,1.,dt).length()<.25)
    for k in 120:c.stick(Vector2.ONE,1.,dt)
    check(c.stick(Vector2.ONE,1.,dt).x>.999)
    v[4]=0
    v[5]=12
    check(is_equal_approx(c.stick(Vector2.ZERO,1.,dt).y,.12))
    check(is_equal_approx(c.stick(Vector2.ONE,1.,dt).y,1.))
    var g={"player":{"position":Vector3.ZERO,"airborne":true,"speed":100.,"velocity":Vector3.UP*5,"takeoff_speed":65.},"kind":0,"phase":"flight","altitude":120.,"gear_down":true,"flap_down":true}
    c.assist(g)
    check(g.gear_down and g.flap_down)
    v[8]=1
    v[9]=1
    c.reset(v)
    c.assist(g)
    check(not g.gear_down and not g.flap_down)
    g.gear_down=true
    c.assist(g)
    check(g.gear_down)
    g.gear_down=false
    g.player.velocity=Vector3.DOWN*4
    g.player.position.x=4000
    c.assist(g)
    check(not g.gear_down)
    g.player.position.x=25
    c.assist(g)
    check(g.gear_down and g.flap_down)
    c.assist(g)
    check(g.gear_down and g.flap_down)
    g.kind=2
    g.altitude=500.
    c.assist(g)
    check(g.gear_down)
    print("[Controls] ",count," checks, ",failures," failures")
    quit(int(failures!=0))
