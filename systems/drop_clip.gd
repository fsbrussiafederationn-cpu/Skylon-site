extends RefCounted
## Non-physical animation curves authored for the arcade maps.  The same
## immutable clip drives the hanging prop, its HUD circle and the end event.
const BANDS:=[0.,65.,320.,1000.,2500.,4500.]
const TIME:=[2.5,3.55,5.85,9.1,13.2,17.4]
const TRACK:=[2.1,3.1,5.0,7.9,10.8,13.5]
const DOWN:=[0.,.018,.076,.18,.33,.52,.744,1.]
const ALONG:=[0.,.155,.307,.455,.598,.737,.871,1.]
var origin:Transform3D
var end:Vector3
var _key:Vector3
var _cut:=1.
var duration:float
var cursor:=0.
var piece:MeshInstance3D
var dimensions:=Vector3.ONE

func copy_keys(other):
    cursor=0.
    origin=other.origin
    _key=other._key
    _cut=other._cut
    duration=other.duration
    end=other.end

static func _curve(keys:Array,u:float)->float:
    var t:=clampf(u,0.,1.)*(keys.size()-1)
    var i:=mini(int(t),keys.size()-2)
    var a:float=keys[i]
    var b:float=keys[i+1]
    var left:float=keys[i-1] if i>0 else 2.*a-b
    var right:float=keys[i+2] if i+2<keys.size() else 2.*b-a
    return cubic_interpolate(a,b,left,right,t-i)

func _sample(u:float)->Vector3:
    var p:=origin.origin.lerp(_key,_curve(ALONG,u))
    p.y=lerpf(origin.origin.y,_key.y,_curve(DOWN,u))
    return p

func prepare(g,t:Transform3D):
    origin=t
    cursor=0.
    _cut=1.
    var a=g.player
    var band:=0
    var h:=maxf(0.,t.origin.y-g._ground(t.origin))
    while band<BANDS.size()-2 and h>BANDS[band+1]:band+=1
    var f:=clampf(inverse_lerp(BANDS[band],BANDS[band+1],h),0.,1.)
    duration=lerpf(TIME[band],TIME[band+1],f)
    var span:=lerpf(TRACK[band],TRACK[band+1],f)
    # Keep the direction of the game character's movement at the instant
    # of detachment, even if its model turns or the camera orbits later.
    var heading:Vector3=a.velocity.normalized()
    if heading.length_squared()<.01:heading=-a.basis.z
    heading.y=0.
    _key=t.origin+heading*clampf(a.speed,0.,780.)*span
    _key.y=maxf(-11.,g._ground(_key))
    end=_key
    # Trim a clip on uphill terrain rather than sliding the prop along it.
    var samples:=clampi(ceili(t.origin.distance_to(_key)/65.),5,56)
    for j in range(1,samples):
        var u:=j/float(samples)
        var q:=_sample(u)
        if q.y>maxf(-11.,g._ground(q)):continue
        var lo:float=(j-1)/float(samples)
        for step in 8:
            var mid:float=(lo+u)*.5
            q=_sample(mid)
            if q.y<=maxf(-11.,g._ground(q)):u=mid
            else:lo=mid
        _cut=u
        duration*=_cut
        end=_sample(_cut)
        end.y=maxf(-11.,g._ground(end))
        break

func advance(dt:float)->bool:
    cursor=minf(duration,cursor+maxf(0.,dt))
    if cursor>=duration:
        piece.position=end
        return true
    var u:=_cut*cursor/duration
    var p:=_sample(u)
    var tangent:=_sample(minf(u+.006,1.))-p
    var facing:=origin.basis
    if tangent.length_squared()>.00001:
        var up:=Vector3.UP if absf(tangent.normalized().y)<.998 else origin.basis.x
        var target:=Basis.looking_at(tangent,up)
        facing=facing.slerp(target,smoothstep(0.,.3,u))
    piece.transform=Transform3D(facing.scaled_local(dimensions),p)
    return false
