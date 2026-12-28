extends RefCounted
## Aircraft-specific response. All trim values in percent of full throw.
const LABELS:=["Центральная зона","Отклик по крену","Отклик по тангажу","Отклик педалей","Сглаживание ручки","Триммер тангажа","Задержка камеры","Поле зрения","Автошасси","Автозакрылки"]
const DEFAULT:=[0,100,100,100,0,0,100,56,0,0]
const MINIMUM:=[0,50,50,50,0,-15,25,42,0,0]
const MAXIMUM:=[30,150,150,150,100,15,200,76,1,1]
const STEP:=[5,10,10,10,10,1,25,2,1,1]
var profile:Array=[]
var _last:=Vector2.ZERO
var _up:=false
var _approach:=false

func reset(values:Array):
    profile=values
    _last=Vector2.ZERO
    _up=false
    _approach=false

func stick(input:Vector2,base:float,dt:float)->Vector2:
    var dead:float=profile[0]*.01
    for axis in 2:
        var value:=input[axis]
        var power:=1./(base*float(profile[axis+1])*.01)
        input[axis]=signf(value)*pow(clampf((absf(value)-dead)/(1.-dead),0.,1.),power)
    input.y=clampf(input.y+float(profile[5])*.01,-1.,1.)
    if profile[4]>0:
        input=_last.lerp(input,1.-exp(-dt*500./profile[4]))
    _last=input
    return input

func pedals(request:float)->float:
    return signf(request)*pow(clampf(absf(request),0.,1.),100./profile[3])

func assist(g):
    if g.kind==2 or g.phase=="taxi":return
    if not g.player.airborne:
        if _up or _approach:
            _up=false
            _approach=false
            if profile[9] and g.player.speed<40:g.flap_down=false
        if profile[9] and g.player.speed<8. and g.throttle>.55:g.flap_down=true
        return
    # Change on crossing a boundary only, so a manual override always sticks.
    if g.altitude>85. and not _up and (not _approach or g.altitude>210. or g.player.velocity.y>3.):
        _up=true
        _approach=false
        if profile[8]:g.gear_down=false
        if profile[9]:g.flap_down=false
    var at:Vector3=g.player.position
    var near:=absf(at.x)<270. and absf(at.z)<3500.
    if not near and g.player is Object and g.player.has_method("near_runway"):near=g.player.near_runway(at)
    if not _approach and near and g.altitude<175. and g.player.velocity.y< -1. and g.player.speed<g.player.takeoff_speed*1.85:
        _approach=true
        _up=false
        if profile[8]:g.gear_down=true
        if profile[9]:g.flap_down=true
