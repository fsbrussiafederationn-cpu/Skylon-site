extends RefCounted
## Dynamic front linked to the low-level cloud banks. All effects use a
## constant number of draw calls. No CPU particle animation or extra lights.
const BANDS=preload("res://weather/curtain_front.gdshader")
const DRIFT=preload("res://weather/snowdrift.gdshader")
const AIRPORTS=preload("res://maps/registry.gd")
const GRAIN=preload("res://terrain/grain.png")
const BOUNDS=AABB(Vector3(-24000.,-200.,-24000.),Vector3(48000.,6000.,48000.))
var clock:=0.
var front:=2400.
var sand_front:=-4100.
var sand:=0.
var dawn:=0.
var local:=true
var sand_enabled:=true
var speed:=1.
var _bands:MultiMeshInstance3D
var _drift:MultiMeshInstance3D
var _clouds:MultiMeshInstance3D
var _region:=0
var _drift_dir:=Vector2(.42,.91)
var _positions:=PackedVector3Array()
var _time_to_move:=0.
var _front_active:=false
var _dusk_age:=0.
var _wet_on_taxi:=0.
var _wet_on_start:=0.
var _initialized:=false

func setup(context):
    _region=context._root.get_node("Terrain").region
    _clouds=context._root.get_node("Clouds")
    _positions.resize(8)
    _track_banks()
    _front_active=false

# The advancing curtain leaves local showers under the lower cloud layer.
# Ground grip, cockpit, external camera and sound receive the same mask.
func rainfall(at:Vector3)->float:
    if not local or not _front_active:return 1.
    var side:=at.x-.21*at.z-front
    if side<=-580.:return 1.
    var amount:=1.-smoothstep(-580.,290.,side)
    for position in _positions:
        if at.y>position.y or absf(position.x-at.x)>1700.:continue
        var px:=(at.x-position.x+140.)/1260.
        var pz:=(at.z-position.z)/760.
        var cloud:float=(1.-smoothstep(.02,1.,px*px+pz*pz))*smoothstep(-24.,344.,position.y-at.y)
        amount=maxf(amount,cloud*.94)
    return amount

func _track_banks():
    for i in _positions.size():
        _positions[i]=_clouds.center_at(5*i)
        if _bands:
            _bands.multimesh.set_instance_transform(i+3,Transform3D(Basis.IDENTITY,_positions[i]))

func tick(s,dt:float):
    var w:PackedFloat32Array=s._current
    var g=s._game
    var eye:Vector3=g.camera.position
    var q:int=g.effective_quality if "effective_quality" in g else g.quality
    clock+=dt
    var rain:=w[6]+w[7]
    var dust:float=w[4] if _region==2 and sand_enabled else .0
    front=2400.+10600.*sin(clock*.013)
    sand_front=11000.*sin(clock*.015-.38)
    _front_active=rain>.01 and local
    if dust>.01:
        var cut:=eye.x-.21*eye.z-sand_front
        sand=(1.-smoothstep(-700.,360.,cut))*dust*(1.-smoothstep(84.,1030.,eye.y))
    else:sand=0.
    if w[1]<.04:_dusk_age=0.
    else:_dusk_age+=dt
    dawn=w[1]*(1.-smoothstep(0.,68.,_dusk_age))
    if _front_active or dust>.01:
        if not _bands:
            var points:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
            var colors:=PackedColorArray([Color(1.,0.,0.),Color(1.,.5,0.),Color(1.,1.,0.)])
            points.append_array(_positions)
            for i in _positions.size():colors.append(Color(.0,.0,.0,1.))
            _bands=s._batch(BANDS,points,colors,BOUNDS)
            _bands.name="ShowerBands"
            _bands.material_override.set_shader_parameter("grain",GRAIN)
        _time_to_move-=dt
        if _time_to_move<=0.:
            _track_banks()
            _time_to_move=.2
        _bands.visible=true
        _bands.multimesh.visible_instance_count=3 if dust>.01 else 11
        _bands.material_override.set_shader_parameter("strength",Vector2(rain if local else .0,dust))
        _bands.material_override.set_shader_parameter("clock",clock)
        _bands.material_override.set_shader_parameter("edge_x",sand_front if dust>.01 else front)
    elif _bands:_bands.visible=false
    s.rain_factor=rainfall(eye)
    _snow(s,q,dt)
    var apron:=rainfall(Vector3(185.,0.,1380.))*rain
    var runway:=rainfall(Vector3.ZERO)*rain
    if not _initialized:
        _initialized=true
        _wet_on_taxi=apron
        _wet_on_start=runway
    _wet_on_taxi=move_toward(_wet_on_taxi,apron,dt*(.40 if apron>_wet_on_taxi else .027))
    _wet_on_start=move_toward(_wet_on_start,runway,dt*(.52 if runway>_wet_on_start else .048))
    if s._taxi:
        s._taxi.set_shader_parameter("air_cover",Vector2(_wet_on_taxi,w[8]))
        s._strip.set_shader_parameter("air_cover",Vector2(_wet_on_start,w[8]))
    if s._ground:
        s._ground.set_shader_parameter("front",Vector3(front,rain if local else .0,dawn))

func _snow(s,q:int,dt:float):
    var eye:Vector3=s._game.camera.position
    var w:float=s._current[8]
    if w<.04 or eye.y>125.:
        if _drift:_drift.visible=false
        return
    var strip:=Vector2.ZERO
    var horizontal:=Vector2(eye.x,eye.z)
    for other in AIRPORTS.EXTRA:
        if other.distance_squared_to(horizontal)<strip.distance_squared_to(horizontal):strip=other
    if absf(eye.x-strip.x)>126. or absf(eye.z-strip.y)>1650.:
        if _drift:_drift.visible=false
        return
    if not _drift:
        var colors:=PackedColorArray()
        var rng:=RandomNumberGenerator.new()
        rng.seed=427564
        for i in 560:colors.append(Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
        _drift=s._batch(DRIFT,PackedVector3Array(),colors,BOUNDS)
        _drift.name="Spindrift"
    var vector=s._game.player.get("wind")
    if vector is Vector3 and vector.length_squared()>1.:
        var heading:=Vector2(vector.x,vector.z)
        if heading.length_squared()>.1:
            _drift_dir=_drift_dir.rotated(wrapf(heading.angle()-_drift_dir.angle(),-PI,PI)*(1.-exp(-dt*1.35)))
    _drift.multimesh.visible_instance_count=[216,330,460,560][q]
    _drift.visible=true
    _drift.material_override.set_shader_parameter("clock",clock)
    _drift.material_override.set_shader_parameter("runway",strip)
    _drift.material_override.set_shader_parameter("density",w*(1.-smoothstep(23.,125.,eye.y)))
    _drift.material_override.set_shader_parameter("breeze",_drift_dir.normalized())

func damp()->bool:return maxf(_wet_on_start,_wet_on_taxi)>.001

func hide():
    if _bands:_bands.visible=false
    if _drift:_drift.visible=false
