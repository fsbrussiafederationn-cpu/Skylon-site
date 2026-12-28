extends Node
## Per-flight visual weather. Only instance overrides change. No extra light
## nodes or fullscreen passes. Original scene remains untouched on clear days.
const NAMES:=["Ясно","Рассвет","Закат","Ночь","Туман","Пасмурно","Ливень","Гроза","Снег","Сутки"]
const CYCLE_SECONDS:=240.
const SMOOTH_SECONDS:=2.8
const SKY=preload("res://weather/synoptic.gdshader")
const LAMPS=preload("res://weather/runway_lights.gdshader")
const DROPS=preload("res://weather/precipitation.gdshader")
# Dawn, twilight, moonlight and cloud blanket. Soil grades are calibrated
# separately because the topographic relief is baked for midday.
const PHASE:=[Vector4.ZERO,Vector4(1,0,0,0),Vector4(0,1,0,0),Vector4(0,0,1,0),Vector4(0,0,0,.32),Vector4(0,0,0,.93),Vector4(0,0,0,.98),Vector4(0,0,0,1),Vector4(0,0,0,.91)]
const TINT:=[Vector3.ONE,Vector3(.92,.762,.69),Vector3(.91,.573,.497),Vector3(.192,.287,.432),Vector3(.91,.934,.957),Vector3(.81,.848,.87),Vector3(.62,.705,.766),Vector3(.476,.539,.639),Vector3(.91,.978,1.)]
const HAZE:=[Vector3(.61,.735,.87),Vector3(.963,.758,.648),Vector3(.797,.458,.391),Vector3(.102,.161,.261),Vector3(.764,.809,.848),Vector3(.648,.699,.751),Vector3(.502,.576,.647),Vector3(.375,.413,.493),Vector3(.753,.815,.885)]
const SUN:=[Color(1,.914,.81),Color(1,.747,.501),Color(1,.592,.322),Color(.483,.613,.886),Color(.901,.938,.977),Color(.932,.963,1),Color(.901,.925,.966),Color(.748,.814,.905),Color(.858,.899,.973)]
const ENERGY:=[1.37,1.14,1.12,.286,.87,.69,.544,.451,.922]
const AMBIENT:=[.58,.565,.461,.283,.67,.68,.611,.510,.724]
const FOG:=[0.,.00005,.000035,.000037,.0011,.000078,.00026,.00042,.00043]
const ILLUM:=[0.,.601,.737,1.,.844,.231,.777,.932,.678]
var weather_fx=preload("res://weather/events.gd").new()
var rain_factor:=1.
var _drying:=false
var _game
var _root:Node3D
var _sun:DirectionalLight3D
var _day:WorldEnvironment
var _light_basis:Basis
var _original:Environment
var _env:Environment
var _sky:ShaderMaterial
var _ground:ShaderMaterial
var _lake:ShaderMaterial
var _cloud:ShaderMaterial
var _strip:ShaderMaterial
var _taxi:ShaderMaterial
var _saved:Dictionary={}
var _lights:MultiMeshInstance3D
var _rain:MultiMeshInstance3D
var _current:PackedFloat32Array
var _start:PackedFloat32Array
var _index:=-1
var _progress:=1.
var _time:=0.
var _cycle:=0.
var _next_flash:=0.
var _charge:=0.
var _sample:=0.
var _quality:=-1

func setup(game):
    _game=game
    _root=game.world
    weather_fx.setup(self)
    _day=_root.get_node("Day")
    _sun=_root.get_node("Sun")
    _original=_day.environment
    _light_basis=_sun.basis
    _current=_weights(0)
    _start=_current.duplicate()
    _index=clampi(game.weather,0,NAMES.size()-1)
    if _index==0:
        set_process(false)
        return
    _prepare()
    _current=_weights(_index)
    _next_flash=3.8
    weather_fx.tick(self,.0)
    _apply()
    _effects()

func select(idx:int):
    idx=clampi(idx,0,NAMES.size()-1)
    if idx==_index:return
    _index=idx
    _drying=false
    _prepare()
    _start=_current.duplicate()
    _progress=0.
    _next_flash=_time+4.37
    if _index==9:_cycle=0.
    set_process(true)

func _weights(idx:int)->PackedFloat32Array:
    var values:=PackedFloat32Array()
    values.resize(9)
    if idx==9:
        # Four minutes from dawn to dawn. Night and midday have longer holds.
        var seq:=[1,0,0,2,3,3,1]
        var phase:=fposmod(_cycle, CYCLE_SECONDS)*6./CYCLE_SECONDS
        var band:=mini(5,int(phase))
        var d:=smoothstep(.0,1.,phase-band)
        values[seq[band]]=1.-d
        values[seq[band+1]]+=d
    else:values[idx]=1.
    return values

func _local(mesh:GeometryInstance3D,source:ShaderMaterial)->ShaderMaterial:
    _saved[mesh]=mesh.material_override
    var instance:=source.duplicate() as ShaderMaterial
    mesh.material_override=instance
    return instance

func _prepare():
    if _env:
        if _day.environment==_env:return
        _day.environment=_env
        for mesh in _saved:
            if mesh.name=="Lake":mesh.material_override=_lake
            elif mesh.name=="Clouds":mesh.material_override=_cloud
            elif mesh.name=="Runway":mesh.material_override=_strip
            elif mesh.name=="Apron":mesh.material_override=_taxi
            else:mesh.material_override=_ground
        return
    _env=_original.duplicate()
    _env.sky=_original.sky.duplicate()
    _env.sky.radiance_size=Sky.RADIANCE_SIZE_64
    _sky=ShaderMaterial.new()
    _sky.shader=SKY
    _sky.set_shader_parameter("summit",_original.sky.sky_material.get_shader_parameter("summit"))
    _env.sky.sky_material=_sky
    _day.environment=_env
    var hills=_root.get_node("Terrain")
    _ground=hills.land.duplicate()
    var pieces=hills.get_children(true)
    var outcrops=hills.get_node_or_null("Outcrops")
    if outcrops:pieces.append_array(outcrops.get_children(true))
    for mesh in pieces:
        if mesh is GeometryInstance3D and mesh.material_override==hills.land:
            _saved[mesh]=mesh.material_override
            mesh.material_override=_ground
    var water:MeshInstance3D=hills.get_node("Lake")
    _lake=_local(water,water.mesh.material)
    var clouds:MultiMeshInstance3D=_root.get_node("Clouds")
    _cloud=_local(clouds,clouds.material_override)
    var strip:MeshInstance3D=_root.get_node("Airfield/Runway")
    _strip=_local(strip,strip.material_override)
    var apron:MeshInstance3D=_root.get_node("Airfield/Apron")
    _taxi=_local(apron,apron.material_override)
    _lights=_make_lamps()

func _restore(retain:=false):
    for mesh in _saved:
        if is_instance_valid(mesh):mesh.material_override=_saved[mesh]
    if is_instance_valid(_day):_day.environment=_original
    if is_instance_valid(_sun):
        _sun.basis=_light_basis
        _sun.light_color=SUN[0]
        _sun.light_energy=ENERGY[0]
    if is_instance_valid(_lights):_lights.visible=false
    if is_instance_valid(_rain):_rain.visible=false
    weather_fx.hide()
    _drying=retain and weather_fx.damp()
    if _drying:
        _root.get_node("Airfield/Apron").material_override=_taxi
        _root.get_node("Airfield/Runway").material_override=_strip
    set_process(_drying)

func rain_at(pos:Vector3)->float:
    return weather_fx.rainfall(pos)

func _exit_tree():
    if _env and is_instance_valid(_root) and _root.is_inside_tree() and not _root.is_queued_for_deletion():_restore()

func _process(dt):
    if _game.paused or _game.phase in ["menu","end"]:return
    _time+=dt
    if _drying:
        weather_fx.tick(self,dt)
        if not weather_fx.damp():_restore()
        return
    if _index==9:_cycle+=dt*weather_fx.speed
    _sample-=dt
    if _time>=_next_flash and _index==7:
        _charge=.15 if _game.get("up")!=null and _game.up.has("mobile") and _game.up.mobile.prefs.get("reduced",false) else 1.
        _next_flash=_time+8.1+3.*sin(_time*.32)
    if _charge>.0:_charge=maxf(0.,_charge-dt*1.86)
    var transition:=_progress<1.
    if transition or _index==9:
        _progress=minf(1.,_progress+dt/SMOOTH_SECONDS)
        var goal:=_weights(_index)
        for i in goal.size():
            _current[i]=lerpf(_start[i],goal[i],smoothstep(.0,1.,_progress))
    weather_fx.tick(self,dt)
    if _index==0 and _progress>=1.:
        _restore(true)
        return
    # Limit sky cubemap rebakes during transitions.
    if (transition and _progress>=1.) or (_sample<=0. and (transition or _index in [1,4,6,7,9])):
        _apply()
        _sample=.085 if transition or _index==7 else .28
    _effects()

func _apply():
    var tint:=Vector3.ZERO
    var hue:=Vector3.ZERO
    var energy:=0.
    var ambient:=0.
    var color:=Color(0,0,0,0)
    var phase:=Vector4.ZERO
    var fog:=0.
    var illum:=0.
    var bank:=1.-smoothstep(230.,1750.,_game.camera.position.y)
    for i in _current.size():
        var w:=_current[i]
        tint+=TINT[i]*w
        hue+=HAZE[i]*w
        energy+=ENERGY[i]*w
        ambient+=AMBIENT[i]*w
        color+=SUN[i]*w
        phase+=PHASE[i]*w
        illum+=ILLUM[i]*w
        fog+=FOG[i]*w*(.08+.92*bank if i==4 else 1.)
    # Local mist follows camera altitude while low-lying terrain receives
    # a second elevation mask in the ground material.
    fog+=weather_fx.dawn*.000185*(1.-smoothstep(80.,660.,_game.camera.position.y))
    if _game.world.get_node("Terrain").region==2 and weather_fx.sand_enabled and _current[4]>.0:
        var dust:float=weather_fx.sand
        hue=hue.lerp(Vector3(.73,.532,.332),minf(dust*1.35+.3*_current[4],1.))
        fog=fog*(1.-.94*_current[4])+dust*.00265
        energy*=1.-dust*.57
        tint=tint.lerp(Vector3(.84,.59,.36),dust)
    var intensity:float=(_current[6]+_current[7])*(1.-rain_factor)
    fog*=1.-.79*intensity
    tint=tint.lerp(TINT[5],.72*intensity)
    var flash:=_charge*_charge*_current[7]
    hue+=Vector3(.18,.203,.24)*flash
    tint+=Vector3(.29,.354,.41)*flash
    var direction:=_light_basis.z*(1.-phase.x-phase.y-phase.z)
    direction+=phase.x*Vector3(.966,.124,.234).normalized()
    direction+=phase.y*Vector3(-.962,.121,-.24).normalized()
    direction+=phase.z*Vector3(.44,.55,-.77).normalized()
    _sun.basis=Basis.looking_at(-direction.normalized(),Vector3.UP)
    _sun.light_color=color
    _sun.light_energy=energy+flash*.76
    _env.ambient_light_energy=ambient+flash*.24
    _env.fog_light_color=Color(hue.x,hue.y,hue.z)
    _env.fog_density=.000036+fog
    _env.fog_sun_scatter=.22*_current[0]
    _env.fog_aerial_perspective=.2*_current[0]
    _sky.set_shader_parameter("phases",phase)
    _sky.set_shader_parameter("horizon",hue)
    _sky.set_shader_parameter("charge",flash)
    _sky.set_shader_parameter("fog_bank",clampf(.66*(1.-_current[0])+.32*bank*_current[4]+.22*(_current[7]+_current[8]),0.,1.))
    var cover:=Vector2(_current[6]+_current[7],_current[8])
    for m in [_ground,_cloud,_lake]:
        m.set_shader_parameter("air_tint",tint)
        m.set_shader_parameter("air_veil",Vector4(hue.x,hue.y,hue.z,fog))
    if _game.get("escort"):
        var corridor:ShaderMaterial=_game.escort.land.ground
        corridor.set_shader_parameter("sunlight",direction.normalized())
        corridor.set_shader_parameter("air_tint",tint)
        corridor.set_shader_parameter("air_veil",Vector4(hue.x,hue.y,hue.z,fog))
        corridor.set_shader_parameter("air_cover",cover)
    _ground.set_shader_parameter("air_cover",cover)
    _ground.set_shader_parameter("sunlight",direction.normalized())
    _lake.set_shader_parameter("air_cover",Vector2(cover.x*rain_factor,cover.y))
    _lake.set_shader_parameter("polar",phase.z if weather_fx._region==1 else 0.)
    _lights.visible=illum>.01
    _lights.material_override.set_shader_parameter("mist",fog+.000036)
    _lights.material_override.set_shader_parameter("brightness",illum)

func _effects():
    if _lights.visible:_lights.material_override.set_shader_parameter("time_s",_time)
    var density:=((_current[6]*.67+_current[7])*rain_factor+_current[8]*.88)*(1.-smoothstep(2800.,4130.,_game.camera.position.y))
    if density<.01:
        if _rain:_rain.visible=false
        return
    if not _rain:
        var seeds:=PackedColorArray()
        var rng:=RandomNumberGenerator.new()
        rng.seed=95380
        for i in 4096:seeds.append(Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
        _rain=_batch(DROPS,PackedVector3Array(),seeds,AABB(Vector3(-32000.,-32000.,-32000.),Vector3.ONE*64000.))
    _rain.visible=true
    var tier:int=_game.effective_quality if "effective_quality" in _game else _game.quality
    if _quality!=tier:
        _quality=tier
        _rain.multimesh.visible_instance_count=[1024,1760,2860,4096][_quality]
    var material:=_rain.material_override as ShaderMaterial
    material.set_shader_parameter("time_s",_time)
    material.set_shader_parameter("travel",_game.player.velocity)
    material.set_shader_parameter("amount",density)
    material.set_shader_parameter("snow",_current[8])

func _batch(shader:Shader, points:PackedVector3Array, values:PackedColorArray, bounds:AABB)->MultiMeshInstance3D:
    var group:=MultiMeshInstance3D.new()
    var multimesh:=MultiMesh.new()
    multimesh.transform_format=MultiMesh.TRANSFORM_3D
    multimesh.use_custom_data=true
    multimesh.instance_count=values.size()
    for i in values.size():
        multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3.ZERO if points.is_empty() else points[i]))
        multimesh.set_instance_custom_data(i,values[i])
    multimesh.mesh=QuadMesh.new()
    multimesh.custom_aabb=bounds
    group.multimesh=multimesh
    group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    group.material_override=ShaderMaterial.new()
    group.material_override.shader=shader
    add_child(group)
    return group

func _make_lamps()->MultiMeshInstance3D:
    var points:=PackedVector3Array()
    var values:=PackedColorArray()
    for s in [-1,1]:
        for z in range(-1485,1486,45):
            points.append(Vector3(29.*s,.31,z))
            values.append(Color(1.,.91,.73,1.))
        for z in range(-1360,1361,40):
            points.append(Vector3(140.+s*14.,.31,z))
            values.append(Color(.23,.56,1.,.81))
        for x in range(40,222,16):
            points.append(Vector3(x,.3,1380.+s*13.))
            values.append(Color(.23,.56,1.,.74))
        for x in range(-24,25,4):
            points.append(Vector3(x,.32,s*1499.))
            values.append(Color(.34,1.,.54,.79))
        for z in range(1530,1970,30):
            points.append(Vector3(0.,.9,z*s))
            values.append(Color(1.,.96,.79,1.54))
    for z in range(-1350,1351,30):
        points.append(Vector3(.88,.16,z))
        values.append(Color(1.,.92,.74,.57))
    points.append(Vector3(280.,46.5,878.))
    values.append(Color(1.,.16,.102,2.1))
    return _batch(LAMPS,points,values,AABB(Vector3(-50.,-.6,-2022.),Vector3(372.,52.,4044.)))
