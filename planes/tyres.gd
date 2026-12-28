extends RefCounted
## Purely visual rotation. A wheel must not jump more than a fraction of a
## turn between simulation frames, especially on the small tail wheels.
const MAX_SPEED:=250./3.6
const SPINDOWN:=1.15
const MAX_RATE:=24.
var speed:=0.
var _coast:=0.
var _time:=0.
var _coasting:=false

func reset():
    speed=0.
    _time=0.
    _coast=0.
    _coasting=false

func step(dt:float,motion:float,flying:bool,travel:float)->float:
    if travel<.995:
        reset()
    elif not flying:
        speed=clampf(motion,-MAX_SPEED,MAX_SPEED)
        _coasting=false
    else:
        if not _coasting:
            _time=0.
            _coast=speed
            _coasting=true
        _time=minf(SPINDOWN,_time+dt)
        speed=_coast*(1.-smoothstep(0.,SPINDOWN,_time))
    return speed*dt

static func angle(distance:float,radius:float,dt:float)->float:
    var change:=distance/radius
    if dt<=0.:return change
    var rpm:=absf(change)/dt
    if rpm>12.:
        change=signf(change)*(12.+(MAX_RATE-12.)*(1.-exp(-(rpm-12.)/(MAX_RATE-12.))))*dt
    return clampf(change,-.62,.62)
