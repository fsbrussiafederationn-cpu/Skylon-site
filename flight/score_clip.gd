extends RefCounted
## A short arcade animation in world space. A moving actor is the end
## keyframe of a tween. No simulation of a seeker or real flight dynamics.
const Rules=preload("res://systems/match_rules.gd")
var age:=0.
var rate:=0.
var start_rate:=0.
var top_rate:=0.
var active:=false
var complete:=false
var point:=Vector3.ZERO
var facing:=Vector3.FORWARD
var _span:=1.
var _fraction:=0.
var _first:=Vector3.ZERO
var _straight:=Vector3.FORWARD

func begin(p,actor:Node3D,local:Vector3):
    active=true
    complete=false
    age=0.
    start_rate=maxf(0.,p.speed)
    rate=start_rate
    top_rate=maxf(rate*Rules.CLIP_MULTIPLIER,Rules.CLIP_HOVER_FLOOR)
    point=p.transform*local
    _first=point
    _straight=-p.basis.z
    facing=_straight
    _fraction=0.
    _span=maxf(1.,point.distance_to(actor.position)) if actor else 1.

func advance(dt:float,actor:Node3D):
    if not active:return
    var prev:=rate
    age=minf(Rules.CLIP_MAX_AGE,age+dt)
    rate=lerpf(start_rate,top_rate,smoothstep(0.,Rules.CLIP_RAMP,age))
    var step:=(rate+prev)*.5*dt
    if not actor:
        point+=facing*step
    else:
        _fraction=minf(1.,_fraction+step/_span)
        # Tween along the original stage line, blending into the final pose.
        var key:=_first+_straight*(_span*_fraction)
        var frame:=key.lerp(actor.position,_fraction*_fraction)
        var change:=frame-point
        if change.length_squared()>.0001:
            var turn:=facing.angle_to(change)
            if turn>.0001:
                facing=facing.slerp(change.normalized(),minf(1.,Rules.CLIP_TURN*dt/turn)).normalized()
        point=frame
        complete=_fraction>=1.
    active=not complete and age<Rules.CLIP_MAX_AGE-.00001
