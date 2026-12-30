extends RefCounted
## A small fan of embers. Each starts in the pose at the time of the flash.
## The two layers use the existing pooled streak painter and no new lights.
const LIFE:=4.8
const PAIRS:=8
const SIDES:=[-1.,1.]
var age:=LIFE
var _source:=Transform3D.IDENTITY
var _speed:=0.
var _near:=true
var _silver:=false
var _fan:=PackedVector3Array()
var _angles:=PackedFloat32Array()

func _init():
    for k in PAIRS:
        _fan.append(Vector3(5.4+.9*(k%4),.6+sin(k*1.35)*5.45,3.8+cos(k*.83)*1.2))
        _angles.append(float(k)*2.87)

func open(actor:Node3D,local:bool,silver:=false):
    _silver=silver
    _source=actor.transform
    _near=local
    _speed=clampf(float(actor.speed),0.,750.) if local else 0.
    age=0.

func draw(frame,dt:float,player:Node3D,eye:Basis,compact:bool):
    if age>=LIFE:return
    var u:=age/LIFE
    var count:=(5 if compact else PAIRS) if _near else (3 if compact else 5)
    var width_scale:=maxf(1.,_source.origin.distance_to(player.position)*.003) if not _near else 1.
    var base:=_source.origin
    if _near:
        # Keep a bright fan in the chase view before leaving its layer
        # behind. Looking around never rotates the old trails with the eye.
        var lag:=4.6*smoothstep(0.,2.8,age)+minf(.86,_speed*.004)*age
        base=player.position+_source.basis.z*lag
    for i in count:
        var local:=age-.115*i
        if local<0.:break
        var fade:=(1.-smoothstep(.64,1.,u))*(1.-smoothstep(2.6,4.8-.13*(i%3),local))
        var life:=1.-exp(-local*1.26)
        var height:=2.+_fan[i].y*life-4.1*u*u
        var tail:=1.52+.33*cos(_angles[i]+local*2.85)
        var size:=.30*width_scale*(1.+.152*cos(17.*age+_angles[i]))*fade
        for sign_x in SIDES:
            var to:=base+_source.basis*Vector3(sign_x*(2.3+_fan[i].x*life+.31*sin(i*3.4+age)*sign_x*life),height,4.2+life*_fan[i].z)*width_scale
            var delta:=_source.basis*Vector3(sign_x*tail,.31*_fan[i].y-.91*u,.72)*width_scale
            var n:=delta.cross(eye.z).normalized()*size
            if _silver:
                var blink:=.5+.5*cos(_angles[i]*4.7+age*24.)
                frame.line(to,to-delta*.53,n*.25,Color(.7,.84,1.,fade*(.46+.47*blink)),4.)
                frame.star(to,size*.52,Color(.78,.93,1.,blink*fade),eye)
                continue
            frame.line(to,to-delta,n*.24,Color(1.,.51,.18,fade*.85),4.)
            frame.line(to,to-delta*1.7,n*.74,Color(1.,.36,.1,fade*.32),4.)
            frame.star(to,size,Color(1.,.83,.56,fade),eye)
    age=minf(LIFE,age+dt)
