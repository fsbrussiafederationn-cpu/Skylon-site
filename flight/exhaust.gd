extends MultiMeshInstance3D
## World-space vapour. One ring shared by the player, the whole salvo and
## incoming aircraft. Only the leading wisp moves. The shader does the drift,
## billboarding, expansion and fade, even after the flight token is hidden.
const MAX_PARTS:=512
const SMALL_POOL:=208
const LIFETIME:=4.35
const PERIOD:=16.
const PLUME=preload("res://flight/exhaust.gdshader")
const RELIEF=preload("res://systems/smoke_relief.res")
var _ink:=ShaderMaterial.new()
var _index:=0
var _live:=0
var _birth:=PackedFloat32Array()
var _now:=0.
var _size:=MAX_PARTS
var _light:=false
var _wind:=Vector3.ZERO
var written:=0

class PathSample extends RefCounted:
    var last:=Vector3.ZERO
    var started:=-1.
    var ticket:=-1
    var slot:=-1
    func reset():
        started=-1.
        ticket=-1
        slot=-1

func setup(light:bool,night:bool):
    _light=light
    _size=SMALL_POOL if light else MAX_PARTS
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    _birth.resize(_size)
    _ink.shader=PLUME
    _ink.set_shader_parameter("relief",RELIEF)
    _ink.set_shader_parameter("night",night)
    material_override=_ink
    custom_aabb=AABB(Vector3(-42000.,-1200.,-42000.),Vector3(84000.,56000.,84000.))
    var batch:=MultiMesh.new()
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.use_custom_data=true
    batch.mesh=QuadMesh.new()
    batch.instance_count=_size
    batch.visible_instance_count=0
    multimesh=batch

func advance(dt:float,wind:Vector3,reduced:=false):
    _light=reduced or _size==SMALL_POOL
    _now+=dt
    if multimesh.visible_instance_count==0:return
    # Retire once rather than visiting the whole ring every frame. This
    # also prevents old segments coming back when the shader clock wraps.
    while _live>0:
        var oldest:=posmod(_index-_live,_size)
        if _now-_birth[oldest]<LIFETIME:break
        multimesh.set_instance_custom_data(oldest,Color(0,0,0,0))
        _live-=1
    if _live==0:
        multimesh.visible_instance_count=0
        _index=0
        return
    _ink.set_shader_parameter("age_clock",fposmod(_now,PERIOD))
    if not _wind.is_equal_approx(wind):
        _wind=wind
        _ink.set_shader_parameter("breeze",_wind.limit_length(12.)*.46)

func trace(tail:PathSample,at:Vector3,density:float,salvo:=false):
    if density<=.01:return
    var elapsed:=_now-tail.started
    var diff:=at-tail.last
    var length:=diff.length()
    # Do not draw across a teleport or a reused vehicle.
    if tail.started<0. or elapsed>.36 or length>=340.:
        tail.reset()
        tail.started=_now
        tail.last=at
        return
    if length<.08:return
    # Keep one end attached to the nozzle between samples. A repeat burst
    # can wrap the ring before the next update, so check the ticket too.
    if tail.ticket<0 or written-tail.ticket>_size:
        tail.slot=_index
        tail.ticket=written
        if _live==0:_ink.set_shader_parameter("age_clock",fposmod(_now,PERIOD))
        _birth[_index]=_now
        _live=mini(_live+1,_size)
        _index=(_index+1)%_size
        written+=1
        if multimesh.visible_instance_count<_size:
            multimesh.visible_instance_count+=1
    var axis:=diff/length
    var across:=axis.cross(Vector3.UP if absf(axis.y)<.98 else Vector3.RIGHT).normalized()
    var transform3:=Transform3D(Basis(diff,across,axis.cross(across)),(at+tail.last)*.5)
    multimesh.set_instance_transform(tail.slot,transform3)
    var birth:=fposmod(_now-elapsed*.5,PERIOD)/PERIOD
    var seed:=fposmod(tail.ticket*.61803399,1.)
    multimesh.set_instance_custom_data(tail.slot,Color(birth,seed,density,.52 if salvo else 1.))
    var interval:float=(.224 if _light else .094) if salvo else (.061 if _light else .028)
    if elapsed+.00001>=interval:
        tail.started=_now
        tail.last=at
        tail.ticket=-1
