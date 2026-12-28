extends MeshInstance2D
## A small, per-sortie effect below the HUD. The view and game simulation
## keep their own clocks, so changing the screen refresh rate never adds speed.
const MOTION=preload("res://scenery/velocity/shutter.gdshader")
const GLINTS=preload("res://scenery/velocity/air.gdshader")
const STRANDS:=76
var _g
var _lens:ShaderMaterial
var _air:ShaderMaterial
var _last_speed:=-1.
var _surge:=0.
var _motion:=0.
var _drag:=0.
var _skim:=0.
var _phase:=0.
var _rotor:=false
var _prop:=false

func setup(game):
    _g=game
    _rotor=game.vehicle_id() in [3,4]
    _prop=game.kind==2
    _lens=ShaderMaterial.new()
    _lens.shader=MOTION
    _air=ShaderMaterial.new()
    _air.shader=GLINTS
    material=_air
    mesh=_strips()
    hide()

func _soft()->bool:
    return _g.up.has("mobile") and _g.up.mobile.prefs.get("reduced",false)

func _low()->float:
    var height:=maxf(0.,_g.altitude)
    return 1.-smoothstep(8.,95. if _prop or _rotor else 340.,height)

# Keep the approach leg stable. Fast cruise should still feel different
# from top speed, even when both exceed the old lens limit of 307 m/s.
func chase(dt:float):
    if dt<=0.:return
    var speed:=maxf(0.,_g.player.speed)
    var burst:=0.
    if _last_speed>=0. and dt<.15 and absf(speed-_last_speed)<9.:
        burst=smoothstep(.5,5. if _prop or _rotor else 17.,(speed-_last_speed)/dt)
    _last_speed=speed
    _surge=lerpf(_surge,burst,1.-exp(-dt*(5. if burst>_surge else 2.5)))
    var base:=float(_g.controls.profile[7])
    var near:=_low()
    # An early, distinct pull at takeoff, then a second, slower expansion.
    # Preserve the centre of the frame and make the transition reversible.
    var sub:=smoothstep(25.,238.,speed)
    var high:=smoothstep(185.,735.,speed)
    var expand:=11.8*sub+14.2*high
    expand+=near*5.8*smoothstep(48.,265.,speed)
    var cinematic:=not _prop and not _rotor and not _soft()
    _drag=lerpf(_drag,(.75*sub+1.55*high+2.25*_surge) if cinematic else 0.,1.-exp(-dt*3.8))
    _skim=lerpf(_skim,near*sub if cinematic else 0.,1.-exp(-dt*2.7))
    if _prop:expand=(7.8+near*2.9)*smoothstep(12.,77.,speed)
    if _rotor:expand=(8.6+near*2.4)*smoothstep(14.,106.,speed)
    expand+=_surge*smoothstep(10.,45.,speed)*(2.1 if _prop or _rotor else 3.6)
    if _soft():expand*=.23
    var cam:Camera3D=_g.camera
    cam.fov=lerpf(cam.fov,minf(89.,base+expand),1.-exp(-dt*3.4))

func _stop(clear:=true):
    hide()
    if is_instance_valid(_g.flight_view) and _g.flight_view.material==_lens:
        _g.flight_view.material=null
    if clear:_motion=0.

func _process(dt:float):
    if not is_instance_valid(_g) or is_queued_for_deletion():return
    if _g.paused or _g.live_preview or _g.phase not in ["flight","runway"] or _g.starting or \
        _g.distance_mode>2 or not is_instance_valid(_g.player) or _soft():
        _stop()
        return
    var speed:=maxf(0.,_g.player.speed)
    var close:=_low()
    var target:=.55*smoothstep(34.,232.,speed)+.45*smoothstep(172.,725.,speed)
    if _prop or _rotor:
        target=(.29+close*.22)*smoothstep(20.,95. if _rotor else 70.,speed)
    else:
        target+=close*.40*smoothstep(55.,265.,speed)
    target=clampf(target*(1.+_surge*.20),0.,1.)
    var slow:bool=_g.up.has("aero") and _g.up.aero.slow
    if slow:target*=.45
    _motion=lerpf(_motion,target,1.-exp(-dt*6.))
    if _motion<.018 or speed<5.:
        _stop(false)
        return
    var view:TextureRect=_g.flight_view
    var dims:=view.size
    var camera:Camera3D=_g.camera
    if dims.x<1. or dims.y<1.:
        _stop()
        return
    # Perspective velocity field. Translate in a side view, expand from the
    # travel vector in chase view, contract when looking towards the tail.
    var basis3:=camera.basis
    var v:Vector3=basis3.transposed()*_g.player.velocity.normalized()
    var slope:=tan(deg_to_rad(camera.fov)*.5)
    var sx:=maxf(.02,slope*dims.x/dims.y)
    var flow:=Vector4(-v.x/(2.*sx),v.y/(2.*slope),-v.z,_motion)
    if _g.effective_quality>0 and _g.distance_mode!=2:
        if view.material!=_lens:view.material=_lens
        _lens.set_shader_parameter("down",Vector4(-basis3.x.y*sx,basis3.y.y*slope,basis3.z.y,close))
        _lens.set_shader_parameter("flow",flow)
    elif view.material==_lens:view.material=null
    # The strips share one fixed mesh. Position is a function of distance
    # travelled, not the global shader clock. Nothing advances in pause.
    var rate:=.35+minf(speed,740.)*(.018 if _rotor or _prop else .0061+close*.0011)
    _phase=fposmod(_phase+dt*rate*(.45 if slow else 1.),1024.)
    var strength:=_motion*(.3 if _g.distance_mode==2 else .76 if _prop or _rotor else 1.)
    if _g.weather==3:strength*=.43
    elif _g.weather in [6,7,8]:strength*=.56
    _air.set_shader_parameter("phase",_phase)
    _air.set_shader_parameter("dimensions",dims)
    _air.set_shader_parameter("flow",Vector4(flow.x,flow.y,flow.z,strength))
    visible=strength>.08

func _strips()->ArrayMesh:
    var points:=PackedVector2Array()
    var uvs:=PackedVector2Array()
    var colors:=PackedColorArray()
    var ix:=PackedInt32Array()
    var rng:=RandomNumberGenerator.new()
    rng.seed=1693
    for i in STRANDS:
        var start:=points.size()
        var angle:=TAU*(float(i)+rng.randf())/STRANDS
        var dir:=Vector2.from_angle(angle)
        var tip:=dir/maxf(absf(dir.x),absf(dir.y))
        var sample:=Color(tip.x*.5+.5,tip.y*.5+.5,rng.randf(),rng.randf())
        for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
            points.append(corner)
            uvs.append(corner)
            colors.append(sample)
        ix.append_array(PackedInt32Array([start,start+1,start+2,start+2,start+3,start]))
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=points
    arrays[Mesh.ARRAY_TEX_UV]=uvs
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_INDEX]=ix
    var data:=ArrayMesh.new()
    data.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return data
