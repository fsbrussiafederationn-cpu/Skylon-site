extends SceneTree
const Pilot=preload("res://flight/player.gd")
const Fleet=preload("res://fleet/catalog.gd")
var player=Pilot.new()
var checks:=0
var failed:=0
var throttle:=.5
var phase:="flight"
class FX:
    func cue(_key):pass
var sound:=FX.new()
func _say(_line):pass
func check(ok:bool,what:String):
    checks+=1
    if not ok:
        failed+=1
        push_error(what+" airframe "+str(player.airframe))
func init_pose(id:int,forward:=false):
    player.airframe=id
    player.air_start(Fleet.slot(id),Vector3(0.,900.,0.),0.)
    throttle=.5
    if not forward:
        player.speed=0.
        player.velocity=Vector3.ZERO
func fly(sec:float,v:=Vector2.ZERO,pedal:=0.,hz:=60):
    for i in roundi(sec*hz):
        player.tick(1./hz,v,pedal,throttle,false,.12)
func figure(id:int,hz:int,sc:Vector2):
    init_pose(id,true)
    player.rotor_action("manual",self)
    var turned:=0.
    var low:=1.
    var max_step:=0.
    var elapsed:=0.
    var vel_at_entry:Vector3=player.velocity
    var exit_v:=Vector3.ZERO
    for i in range(7*hz):
        var old:Basis=player.basis
        fly(1./hz,sc,0.,hz)
        var arc:=old.get_rotation_quaternion().angle_to(player.basis.get_rotation_quaternion())
        turned+=arc
        elapsed+=1./hz
        max_step=maxf(max_step,arc)
        if player.basis.y.y<low:
            low=player.basis.y.y
            exit_v=player.velocity
        if turned>=TAU:break
    check(low<-.99,"past inverted")
    check(turned>=TAU and elapsed<6.,"continuous full turn")
    check(max_step<.105,"no orientation jump")
    check(player.basis.is_finite() and absf(player.basis.determinant()-1.)<.0002,"stable body frame")
    check(vel_at_entry.dot(exit_v)>0. and exit_v.y< -1.,"inverted loses height with inertia")
    check(player.position.y<890. and player.basis.y.y>.99,"returns upright after 360")
    player.rotor_action("acro",self)
    fly(14.,Vector2.ZERO,0.,hz)
    check(player.rotor.hold and not player.rotor.manual and player.basis.y.y>.997 and player.speed<.11,"hover recovery")
    return elapsed
func _initialize():call_deferred("run")
func run():
    root.add_child(player)
    for id in [3,4]:
        for sc in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
            var a:float=figure(id,30,sc)
            var b:float=figure(id,60,sc)
            var c:float=figure(id,120,sc)
            check(maxf(absf(a-b),absf(b-c))<.055,"refresh independent rotation")
            print("airframe ",id," stick ",sc," 360° elapsed ",snappedf(b,.01)," s")
        init_pose(id)
        player.rotor_action("manual",self)
        fly(.43,Vector2.RIGHT*.72)
        fly(.75)
        var bank:float=player.roll
        fly(.8)
        check(bank>.5 and absf(player.roll-bank)<.01,"release holds bank")
        check(player.velocity.x>2.,"bank produces movement")
        init_pose(id)
        fly(.62,Vector2.RIGHT*.48)
        fly(2.)
        check(absf(player.roll)<.02,"stabilized release")
        init_pose(id)
        var inverted:=false
        for n in 132:
            fly(1./60.,Vector2.RIGHT)
            if player.basis.y.y<-.99:inverted=true
        check(inverted and player.position.y<899.,"no hard stop in assist")
        init_pose(id)
        player.basis=Basis(Vector3.FORWARD,PI)
        player.rotor_action("acro",self)
        fly(10.)
        check(player.basis.y.y>.995 and player.speed<.1,"recover exactly inverted")
        init_pose(id)
        player.rotor_action("manual",self)
        fly(1.,Vector2.ZERO,.42)
        check(player.heading>.2 and absf(player.roll)<.03,"pedal pivot")
    player.free()
    print("[RotorAttitude] ",checks," checks, ",failed," failures")
    quit(1 if failed>0 else 0)
