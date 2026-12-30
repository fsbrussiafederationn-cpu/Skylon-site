extends RefCounted
## One state per aircraft. The same visual flies, falls and comes to rest.
## An aircraft is never recycled in flight, even over a very deep valley.
const FIRE_TIME:=65.
const DRAG:=.054
const DOWN:=11.8
const SETTLE:=1.15
var active:=false
var elapsed:=0.
var grounded:=false
var rest:=0.
var motion:=Vector3.ZERO
var contact:=Vector3.ZERO
var _roll:=0.
var _side:=1.
var _support:=Vector3.UP
var _belly:=1.
var _pose:=Basis.IDENTITY
var _impact:=Basis.IDENTITY
var _heading:=Vector3.FORWARD
var _spin:=0.
var _slide:=Vector3.ZERO

func start(body:Node3D,flow:Vector3,side:float,id:int,wheels:=false):
    active=true
    grounded=false
    elapsed=0.
    rest=0.
    motion=flow
    _side=signf(side) if absf(side)>.05 else 1.
    _spin=_side*1.35
    _roll=0.
    _heading=-body.basis.z
    # Origin is on the tyre contact plane. With folded wheels use the
    # underside of each mesh, not its origin, as the resting height.
    _belly=.04 if wheels or id==2 else 1.53 if id==1 else .94 if id in [0,11,12] else .69

func reset():
    active=false
    grounded=false
    elapsed=0.
    rest=0.
    motion=Vector3.ZERO

func _normal_at(point:Vector3,floor_at:Callable)->Vector3:
    var x:float=floor_at.call(point-Vector3.RIGHT*3.)-floor_at.call(point+Vector3.RIGHT*3.)
    var z:float=floor_at.call(point-Vector3.BACK*3.)-floor_at.call(point+Vector3.BACK*3.)
    return Vector3(x,6.,z).normalized()

func _land(body:Node3D,height:float,floor_at:Callable):
    contact=body.position
    contact.y=height
    grounded=true
    _support=_normal_at(contact,floor_at)
    _impact=body.basis
    _slide=motion.slide(_support).limit_length(48.)
    _heading=_heading.slide(_support).normalized()
    if _heading.length_squared()<.2:_heading=Vector3.RIGHT.slide(_support).normalized()
    _pose=Basis.looking_at(_heading,_support)*Basis(Vector3.BACK,.092*_side)*Basis(Vector3.RIGHT,-.041)
    motion=Vector3.ZERO
    body.position=contact+Vector3.UP*.38

func step(body:Node3D,dt:float,floor_at:Callable)->bool:
    if not active:return false
    elapsed+=dt
    if grounded:
        rest+=dt
        if rest<SETTLE+dt:
            var u:=smoothstep(.0,SETTLE,rest)
            var next:=contact+_slide*(dt*(1.-u))
            var h:float=floor_at.call(next)
            if absf(h-contact.y)<.65+dt*_slide.length()*.38:
                contact=Vector3(next.x,h,next.z)
            else:_slide=Vector3.ZERO
            if rest>=SETTLE:
                _support=_normal_at(contact,floor_at)
                _pose=Basis.looking_at(_heading,_support)*Basis(Vector3.BACK,.092*_side)*Basis(Vector3.RIGHT,-.041)
            body.basis=_impact.slerp(_pose,u).orthonormalized()
            body.position=contact+Vector3.UP*(.38-(_belly+.38)*u)
        return false
    # Retain the momentum at the kill. The wreck gradually noses over as
    # lift is lost; drag damps both forward motion and the rate of fall.
    motion*=exp(-dt*DRAG)
    motion.y-=DOWN*dt
    var prev:=body.position
    var next:=prev+motion*dt
    var height:float=floor_at.call(next)
    if next.y<=height:
        # Locate the first point on the sloping terrain, not the end of the step.
        var left:=0.
        var right:=1.
        for n in 5:
            var t:float=(left+right)*.5
            var point:=prev.lerp(next,t)
            var h:float=floor_at.call(point)
            if point.y>h:left=t
            else:
                right=t
                height=h
        body.position=prev.lerp(next,right)
        _land(body,height,floor_at)
        return true
    body.position=next
    _spin=move_toward(_spin,_side*.36,dt*.22)
    _roll=wrapf(_roll+dt*_spin,-PI,PI)
    if motion.length_squared()>4.:
        var direction:=motion.normalized()
        if absf(direction.y)<.999:
            _heading=direction
            var flight:=Basis.looking_at(direction,Vector3.UP)
            var dest:=flight*Basis(Vector3.BACK,_roll)*Basis(Vector3.RIGHT,-.15+.09*sin(elapsed*1.9))
            body.basis=body.basis.slerp(dest,1.-exp(-dt*3.1)).orthonormalized()
    return false
