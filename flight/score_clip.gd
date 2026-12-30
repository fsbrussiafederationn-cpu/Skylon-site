extends RefCounted
## A pooled arcade token, animated in world space. Capture the selected
## variant and the target's life at launch, never the next item on the rack.
const Rules=preload("res://systems/match_rules.gd")
const Stores=preload("res://systems/air_stores.gd")
var tail=preload("res://flight/exhaust.gd").PathSample.new()
var smoke:=1.
var age:=0.
var rate:=0.
var start_rate:=0.
var top_rate:=0.
var active:=false
var complete:=false
var point:=Vector3.ZERO
var facing:=Vector3.FORWARD
var round_id:=0
var life:=-1
var ramp:=Rules.CLIP_RAMP
var turn:=Rules.CLIP_TURN
var coasting:=false
var in_beam:=false
var _axes:=Basis.IDENTITY
var _drift:=Vector3.ZERO
var _last:=Vector3.ZERO

func begin(p,actor:Node3D,local:Vector3,key:=0):
    tail.reset()
    active=true
    complete=false
    age=0.
    round_id=key
    var tier:=Stores.grade(key)
    start_rate=maxf(0.,p.speed)
    rate=start_rate
    top_rate=maxf(rate*Stores.PACE[tier],Rules.CLIP_HOVER_FLOOR)
    # Propeller aircraft kept the original score action. At their low
    # airspeeds a matching bot could otherwise outlast every valid shot.
    var craft=p.get("airframe")
    if craft is int and Stores.Fleet.prop(craft):top_rate=maxf(top_rate,Rules.PROP_CLIP_FLOOR)
    if key in [1002,1003,1004]:top_rate=maxf(top_rate,285.)
    if Stores.mode(key)==Stores.SALVO:top_rate=maxf(top_rate,150.)
    ramp=Stores.ACCEL[tier]
    turn=Stores.TURN[tier]
    smoke=Stores.haze(key)
    point=p.transform*local
    _axes=p.basis.orthonormalized()
    facing=-_axes.z
    _drift=Vector3.ZERO
    _last=actor.position if actor else point
    life=int(actor.get_meta("life",0)) if actor else -1
    coasting=false
    in_beam=Stores.mode(key)==Stores.BEAM

func _turn_to(dir:Vector3,limit:float):
    if dir.length_squared()<.0001:return
    var angle:=facing.angle_to(dir)
    if angle<.00001:return
    facing=facing.slerp(dir.normalized(),minf(1.,limit/angle)).normalized()

func steer(dt:float,p,drag:Vector2):
    if not active:return
    if round_id==2101 and drag!=Vector2.ZERO:
        _turn_to(facing+(_axes.x*drag.x-_axes.y*drag.y)*dt*1.3,turn*dt)
    elif in_beam:
        if facing.dot(-p.basis.z)<.84:in_beam=false
        else:_turn_to(-p.basis.z,turn*dt)

func advance(dt:float,actor:Node3D):
    if not active:return
    var prev:=rate
    age=minf(Rules.CLIP_MAX_AGE,age+dt)
    rate=lerpf(start_rate,top_rate,smoothstep(0.,ramp,age))
    var step:=(rate+prev)*.5*dt
    if actor:
        # A broken link can only coast on a cached animation pose. Never
        # animate toward an invisible actor, or award points on that pose.
        if coasting:
            _last+=_drift*dt
        else:
            if dt>0.:_drift=_drift.lerp(((actor.position-_last)/dt).limit_length(620.),.32)
            _last=actor.position
        var offset:=_last-point
        _turn_to(offset,turn*dt)
        # Test the travelled portion of this frame. Checking only the start
        # can skip an entire close pass when the actor moves next frame.
        var window:=Rules.CLIP_TOUCH+step
        if not coasting and offset.length_squared()<=window*window:
            var closest:=Geometry3D.get_closest_point_to_segment(actor.position,point,point+facing*step) if step>.0001 else point
            complete=closest.distance_squared_to(actor.position)<=Rules.CLIP_TOUCH*Rules.CLIP_TOUCH
    if complete:point=actor.position
    else:point+=facing*step
    active=not complete and age<Rules.CLIP_MAX_AGE-.00001
