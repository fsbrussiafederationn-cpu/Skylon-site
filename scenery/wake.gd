extends MeshInstance3D
## Short twin trails near our aircraft and one far-field ribbon per visible
## jet. Sampled once per 0.115s, all ribbons share an ImmediateMesh surface.
const GRAIN=preload("res://terrain/grain.png")
const ENDPOINTS:=[Vector3(.657,2.4112,8.042),Vector3(1.477,2.3405,8.48)]
const PERIOD:=.115
var _history:Dictionary={}
var _material:ShaderMaterial
var _ribbon:ImmediateMesh
var _phase:=0.
var _age:=0.
var tracks:=0

class Stream:
    var points:=PackedVector3Array()
    var ages:=PackedFloat32Array()
    var strength:=PackedFloat32Array()
    var last:=-1.

    func advance(at:Vector3,time_s:float,charge:float):
        if not points.is_empty() and points[points.size()-1].distance_squared_to(at)>250.*250.:
            points.clear()
            ages.clear()
            strength.clear()
        if charge>0. or time_s-last<7.:
            points.append(at)
            ages.append(time_s)
            strength.append(charge)
        if charge>0.:last=time_s
        while points.size()>0 and time_s-ages[0]>7.:
            points.remove_at(0)
            ages.remove_at(0)
            strength.remove_at(0)

func _ready():
    _ribbon=ImmediateMesh.new()
    mesh=_ribbon
    _material=ShaderMaterial.new()
    _material.shader=preload("res://scenery/trail.gdshader")
    _material.set_shader_parameter("grain",GRAIN)
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    custom_aabb=AABB(Vector3(-24000.,-100.,-24000.),Vector3(48000.,18000.,48000.))

func _take(id:int,at:Vector3,weight:float):
    if weight<=.0 and not _history.has(id):return
    if not _history.has(id):_history[id]=Stream.new()
    var track:Stream=_history[id]
    track.advance(at,_age,weight)
    if track.last+7.<_age:_history.erase(id)

func advance(g,dt:float,tier:int,night:float,humidity:float):
    _age+=dt
    _phase+=dt
    if _phase<PERIOD:return
    _phase=fmod(_phase,PERIOD)
    tracks=0
    var ambient:=Vector3(.95,.974,1.).lerp(Vector3(.24,.35,.47),night)
    _material.set_shader_parameter("tint",ambient)
    var lower:=1500.-880.*humidity
    var eye:Vector3=g.camera.position
    if g.kind<2:
        var anchor:Vector3=ENDPOINTS[g.kind]
        var power:=smoothstep(72.,198.,g.player.speed)*smoothstep(lower,lower+1400.,g.player.position.y)
        if not g.player.airborne:power=0.
        for s in 2:
            var offset:=Vector3(anchor.x*(2.*s-1.),anchor.y,anchor.z+1.)
            _take(s,g.player.transform*offset,power*.49)
    if is_instance_valid(g.traffic):
        for i in g.traffic.bots.size():
            var bot=g.traffic.bots[i]
            var dist:=eye.distance_to(bot.position)
            var weight:=0.
            if tier>0 and bot.visible and bot.get_meta("round_hp",3)>0 and int(bot.get_meta("kind",2))<2:
                weight=(1.-smoothstep(3200.+tier*1700.,4300.+tier*2400.,dist))*smoothstep(lower,lower+1200.,bot.position.y)
            _take(i+2,bot.position,weight*.58)
    _ribbon.clear_surfaces()
    var stream_on:=false
    for id in _history:
        var s:Stream=_history[id]
        var count:=s.points.size()
        if count<=1:continue
        if not stream_on:
            _ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_material)
            stream_on=true
        tracks+=1
        var prev:Vector3=s.points[0]
        var span:=Vector3.ZERO
        var alpha:=0.
        var ux:=0.
        for i in count:
            var age:=_age-s.ages[i]
            var p:=s.points[i]+Vector3(2.6,.41,-.92)*age
            var tangent:=p-prev if i else s.points[1]-p
            var side:=tangent.cross(eye-p).normalized()
            var d:=age/7.
            var half:=(.47+age*1.62)*(1. if id<2 else 1.94)
            var width:=side*half
            var fade:=s.strength[i]*(1.-smoothstep(.10,.99,d))*smoothstep(.008,.22,age)
            var v:=s.ages[i]*9.
            if i>0 and (fade>0. or alpha>0.):
                _v(prev-span,alpha,0.,ux); _v(prev+span,alpha,1.,ux); _v(p-width,fade,0.,v)
                _v(p-width,fade,0.,v); _v(prev+span,alpha,1.,ux); _v(p+width,fade,1.,v)
            prev=p
            span=width
            ux=v
            alpha=fade
    if stream_on:
        # Keep a degenerate triangle for an all-zero stream on its first sample.
        _v(eye,.0,.0,.0); _v(eye,.0,.0,.0); _v(eye,.0,.0,.0)
        _ribbon.surface_end()

func _v(p:Vector3,a:float,u:float,v:float):
    _ribbon.surface_set_color(Color(1.,1.,1.,a))
    _ribbon.surface_set_uv(Vector2(u,v))
    _ribbon.surface_add_vertex(p)
