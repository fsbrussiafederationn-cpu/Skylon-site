extends SceneTree
# Stick inputs only. Accumulate quaternion increments around the local axes,
# never use the [-90,90] indication on the artificial horizon to count loops.
const DT:=1./60.
const START:=Vector3(0,3950,0)
var checks:=0
var failures:=0
var p
func check(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        push_error(label)

func move(stick:Vector2, rudder:float=0., power:float=1., brake:bool=false) -> Vector3:
    var old:Basis=p.basis
    p.tick(DT,stick,rudder,power,brake,0.)
    var q:Quaternion=(old.transposed()*p.basis).get_rotation_quaternion()
    if q.w<0.: q=-q
    var axis:=Vector3(q.x,q.y,q.z)
    return axis.normalized()*rad_to_deg(2.*atan2(axis.length(),q.w))

func setup(k:int,acro:=false):
    p.air_start(k,START,0.)
    p.stability_assist=true
    p.acro=acro

func loop(k:int):
    setup(k)
    var amount:=Vector3.ZERO
    var above:=false
    var inverted:=false
    var below:=false
    var duration:=0.
    for i in 60*38:
        amount+=move(Vector2.DOWN)
        above=above or -p.basis.z.y>.995
        inverted=inverted or p.basis.y.y<-.995
        below=below or p.basis.z.y>.995
        duration+=DT
        if amount.x>=360.: break
    check(amount.x>=360. and above and inverted and below,"Pitch axis failed to complete loop")
    check(absf(amount.z)<.5 and p.basis.y.y>.99 and not p.crashed,"Unexpected automatic roll at vertical")
    print("Profile ",k,"  loop %.1f deg / %.2f s  unwanted roll %.3f deg"%[amount.x,duration,amount.z])

func roll(k:int):
    setup(k)
    var amount:=Vector3.ZERO
    for i in 600:
        amount+=move(Vector2.RIGHT)
        if -amount.z>360.: break
    check(-amount.z>360. and p.basis.y.y>.97 and not p.crashed,"Roll stalled at bank limit")
    setup(k)
    for i in 300:
        move(Vector2.RIGHT)
        if p.basis.y.y<-.991:break
    for i in 210: move(Vector2.ZERO)
    check(p.basis.y.y<-.96 and not p.crashed,"Assist rolled out of inverted")
    print("Profile ",k,"  roll %.1f deg  held inverted %.1f deg"%[-amount.z,rad_to_deg(p.roll)])

func bell(k:int):
    setup(k,true)
    var a:=0.
    var vertical:=false
    var min_speed:=1.e5
    var tail:=0.
    var recovery:=false
    for i in 60*30:
        if a>=86: vertical=true
        a+=move(Vector2.ZERO if vertical else Vector2.DOWN,0.,0. if vertical else 1.,vertical).x
        min_speed=minf(min_speed,p.speed)
        if -p.basis.z.y>.94 and p.velocity.y<0:
            tail=maxf(tail,p.velocity.dot(p.basis.z))
        if tail>5. and p.basis.z.y>.5 and p.velocity.y<0:
            recovery=true
            break
    check(vertical and min_speed<4. and tail>5. and recovery,"Bell needs stop, backwards slide, tip")
    print("Profile ",k,"  bell %.2f m/s minimum, %.2f m/s backwards"%[min_speed,tail])

func pivot(k:int):
    for yaw in [false,true]:
        setup(k,true)
        for i in 1200:
            move(Vector2.ZERO,0.,.16,true)
            if p.speed<p.takeoff_speed*.84:break
        var origin:Vector3=p.position
        var a:=0.
        var max_drift:=0.
        var reversed:=false
        var duration:=0.
        for i in 60*12:
            var delta:=move(Vector2.ZERO,1.) if yaw else move(Vector2.DOWN)
            a+=-delta.y if yaw else delta.x
            duration+=DT
            if p.velocity.dot(p.basis.z)>0:reversed=true
            max_drift=maxf(max_drift,p.position.distance_to(origin))
            if a>=(180. if yaw else 360.):break
        if yaw: check(a>=180. and max_drift<230.,"Low-speed turn")
        else: check(a>=360. and max_drift<250.,"Tight somersault")
        if k==1: check(reversed and duration<4.5 and max_drift<140.,"Agile jet should turn independently of velocity at low speed")
        print("Profile ",k,"  ","yaw" if yaw else "somersault"," %.1f deg / %.2f s  max displacement %.1f m"%[a,duration,max_drift])

func leaf(k:int):
    setup(k,true)
    var lo:=0.
    var hi:=0.
    var left:=0.
    var right:=0.
    var apex:=0.
    var descending:=0.
    var reversals:=0
    var last_side:=0
    for i in range(60*26):
        var lateral:=.43*cos((i-600)*PI/145.) if i>600 else 0.
        var back:=clampf((deg_to_rad(20.)-p.pitch)*2.,-.6,.6)
        move(Vector2(lateral,back),lateral*.75,.21,true)
        apex=maxf(apex,p.position.y)
        if i>600 and p.stalled and p.velocity.y<0:
            descending+=DT
            lo=minf(lo,p.roll)
            hi=maxf(hi,p.roll)
            left=minf(left,p.velocity.x)
            right=maxf(right,p.velocity.x)
            if absf(p.roll)>.16:
                var side:=signi(roundi(rad_to_deg(p.roll)))
                if last_side!=0 and last_side!=side: reversals+=1
                last_side=side
    check(reversals>=3 and descending>8. and apex-p.position.y>60.,"Falling leaf needs stalled descent with alternating banks")
    check(left<-.12 and right>.12,"Leaf should oscillate side to side")
    print("Profile ",k,"  leaf %.1f to %.1f deg  sides=%d  stalled descent %.1f s  drop %.1f m"%[rad_to_deg(lo),rad_to_deg(hi),reversals,descending,apex-p.position.y])

func _initialize():
    p=load("res://flight/player.gd").new()
    root.add_child(p)
    for k in 3:
        loop(k)
        roll(k)
        bell(k)
        pivot(k)
        leaf(k)
    p.free()
    print("[Aerobatics] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
