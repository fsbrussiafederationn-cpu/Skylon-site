extends Node3D
## Entirely visual. All meshes and state belong to this sortie. No physics
## bodies, game camera manipulation, shadow maps or expensive screen copies.
const WAY:=preload("res://scenery/artery.gd")
const WAKE:=preload("res://scenery/wake.gd")
const SCREEN:=preload("res://scenery/within.gdshader")
const GLASS:=preload("res://scenery/rain_glass.gdshader")
const RAYS:=preload("res://scenery/light.gdshader")
const LIGHTNING:=preload("res://scenery/arc.gdshader")
const AURORA:=preload("res://scenery/curtain.gdshader")
const RAINBOW:=preload("res://scenery/bow.gdshader")
const GRAIN:=preload("res://terrain/grain.png")
const AIR:=AABB(Vector3(-32000.,-32000.,-32000.),Vector3(64000.,64000.,64000.))
var _g
var _sun:DirectionalLight3D
var _cloud
var _way
var _rapids
var _ribbon
var _tips:=preload("res://scenery/wing_vortices.gd").new()
var _curtain:MeshInstance3D
var _rays:MeshInstance3D
var _arc:MeshInstance3D
var _bow:MeshInstance3D
var _glass:MultiMeshInstance3D
var _fog:MeshInstance3D
var _depth:=.0
var _clock:=.0
var _rain:=.0
var _spectrum:=.0
var _charge:=.0
var flash_origin:=Vector3.ZERO
var _rng:=RandomNumberGenerator.new()
var _camera:Camera3D
var _thermal:=0

func setup(g):
    _g=g
    _sun=g.world.get_node("Sun")
    _camera=g.camera
    _cloud=g.world.get_node("Clouds")
    _rng.seed=583522
    if not g.get("escort"):
        _way=WAY.new()
        add_child(_way)
        _way.setup(g.ground_map)
    if _way and g.region==0:
        _rapids=preload("res://scenery/rapids.gd").new()
        add_child(_rapids)
        _rapids.setup(g.ground_map)
    _ribbon=WAKE.new()
    add_child(_ribbon)
    _tips.name="WingVortices"
    g.player.add_child(_tips)
    _rays=_mesh(QuadMesh.new(),RAYS,-55)
    tick(.01)

func _mesh(data:Mesh,shader:Shader,priority:int)->MeshInstance3D:
    var node:=MeshInstance3D.new()
    node.mesh=data
    _frame(node,shader,priority)
    add_child(node)
    return node

func _frame(node:GeometryInstance3D,shader:Shader,priority:int):
    node.material_override=ShaderMaterial.new()
    node.material_override.shader=shader
    node.material_override.render_priority=priority
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.custom_aabb=AIR
    node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED

func _veil()->MeshInstance3D:
    var quad:=QuadMesh.new()
    quad.size=Vector2(2.,2.)
    var screen:=_mesh(quad,SCREEN,104)
    screen.material_override.set_shader_parameter("flecks",GRAIN)
    return screen

func _curtains()->MeshInstance3D:
    var mesh:=SurfaceTool.new()
    mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
    for layer in 2:
        for i in 128:
            for pair in [[0,0],[1,1],[0,1],[0,0],[1,0],[1,1]]:
                var u:float=(float(i)+pair[0])/128.
                var angle:float=(u-.56)*3.95+layer*.61
                var radius:=19900.+1900.*sin(u*24.3+layer)+layer*3100.
                var y:float=4700.+pair[1]*8750.+layer*3100.+sin(12.1*u+layer*.726)*1650.
                mesh.set_color(Color(1.0-layer,1,1))
                mesh.set_uv(Vector2(u,pair[1]))
                mesh.add_vertex(Vector3(sin(angle)*radius,y,-cos(angle)*radius))
    mesh.index()
    return _mesh(mesh.commit(),AURORA,-52)

func _sparks(mesh:SurfaceTool,start:Vector3,finish:Vector3,slices:int,span:float,dir:Vector3):
    var last:=start
    var prev:=dir*span
    for i in slices:
        var w:=float(i+1)/slices
        var mid:=start.lerp(finish,w)
        if i<slices-1:mid+=dir*_rng.randf_range(-139.,139.)+Vector3.UP*_rng.randf_range(-28.,28.)
        var width:=dir*span*(1.-w*.6)
        var v:=float(i)/slices
        for row in [[last-prev,0.,v],[last+prev,1.,v],[mid-width,0.,w],[mid-width,0.,w],[last+prev,1.,v],[mid+width,1.,w]]:
            mesh.set_uv(Vector2(row[1],row[2]))
            mesh.add_vertex(row[0])
        if slices>8 and i%7==3:
            _sparks(mesh,mid,mid+dir*_rng.randf_range(-690.,640.)+Vector3.DOWN*_rng.randf_range(500.,990.),7,span*.48,dir)
        last=mid
        prev=width

func _thunderbolt():
    var here:=_camera.global_position
    var heading:Vector3=-_camera.global_basis.z
    heading.y=0.
    if heading.length_squared()<.001:heading=Vector3.FORWARD
    heading=heading.normalized().rotated(Vector3.UP,_rng.randf_range(-.62,.62))
    var at:=here+heading*_rng.randf_range(3200.,6900.)
    at.y=maxf(-12.,_g.ground_map.ground_height(at.x,at.z))
    flash_origin=at
    var dir:=heading.cross(Vector3.UP)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    _sparks(st,Vector3(at.x,4300.,at.z)+dir*_rng.randf_range(-640.,640.),at-Vector3.UP*250.,28,35.,dir)
    if _arc:_arc.mesh=st.commit()
    else:_arc=_mesh(st.commit(),LIGHTNING,7)

func _droplets()->MultiMeshInstance3D:
    var node:=MultiMeshInstance3D.new()
    var instance:=MultiMesh.new()
    instance.transform_format=MultiMesh.TRANSFORM_3D
    instance.use_custom_data=true
    var shape:=QuadMesh.new()
    shape.size=Vector2(2.,2.)
    instance.mesh=shape
    instance.instance_count=164
    for i in instance.instance_count:
        instance.set_instance_transform(i,Transform3D.IDENTITY)
        instance.set_instance_custom_data(i,Color(_rng.randf(),_rng.randf(),_rng.randf(),_rng.randf()))
    node.multimesh=instance
    _frame(node,GLASS,118)
    add_child(node)
    return node

func _optics(dt:float,w:PackedFloat32Array,q:int,axis:Vector3):
    var p:=_camera.position
    var facing:float=-_camera.global_basis.z.dot(axis)
    var light:=w[0]+w[1]+w[2]
    var white:=Vector3(.986,.94,.851)
    var gold:=Vector3(1.,.527,.269)
    var damp:float=(w[6]+w[7])*float(_g.climate.get("rain_factor") if _g.climate.get("rain_factor")!=null else 1.)
    var night:=w[3]
    _rays.visible=light>.02 and q>0 and facing>.055
    if _rays.visible:
        var arm:=_rays.material_override as ShaderMaterial
        arm.set_shader_parameter("axis",axis)
        arm.set_shader_parameter("tint",white.lerp(gold,w[2]+w[1]*.54))
        arm.set_shader_parameter("clock",_clock)
        arm.set_shader_parameter("strength",light*(.67-.52*_depth)*smoothstep(.055,.54,facing))
        arm.set_shader_parameter("altitude",smoothstep(3250.,5300.,p.y))
    var glow:=night*(1. if _g.region==1 else .36 if _g.region==0 else .0)
    if _g.region==1:
        # Brightest above the north coast. Deliberate slow surge with
        # a long quiet interval between ribbons. Low detail uses one layer.
        glow*=(.59+.41*smoothstep(1200.,11400.,-p.z))*(.9+.3*sin(_clock*.093))
    if glow>.025 and (q>0 or _g.region==1):
        if not _curtain:_curtain=_curtains()
        _curtain.visible=true
        _curtain.material_override.set_shader_parameter("clock",_clock)
        _curtain.material_override.set_shader_parameter("strength",glow)
        _curtain.material_override.set_shader_parameter("polar",1. if _g.region==1 else 0.)
        _curtain.material_override.set_shader_parameter("reduced",1. if q==0 else .0)
    elif _curtain:_curtain.visible=false
    # The rainbow follows a rain-to-sun transition, on the anti-solar side.
    _spectrum=maxf(damp,_spectrum-dt/28.)
    if _spectrum*light>.03 and facing<.05 and q>0:
        if not _bow:_bow=_mesh(QuadMesh.new(),RAINBOW,-56)
        _bow.visible=true
        _bow.material_override.set_shader_parameter("axis",-axis)
        _bow.material_override.set_shader_parameter("strength",_spectrum*light)
    elif _bow:_bow.visible=false
    var flash:float=_g.climate._charge*w[7]
    if flash>.64 and _charge<.35:_thunderbolt()
    _charge=flash
    if _arc:
        _arc.visible=flash>.01
        if _arc.visible:_arc.material_override.set_shader_parameter("pulse",flash*flash*.92)
    var pos_cam:Vector3=_camera.position
    var local:=pos_cam-Vector3(220.5,0.,1380.)
    var shelter:=absf(local.x)<36. and absf(local.z)<24. and local.y<19.75-.22*absf(local.z)
    var wet:=0. if shelter else damp*(1.-smoothstep(2900.,4080.,p.y))
    _rain=lerpf(_rain,wet,1.-exp(-dt*(.85 if wet>_rain else .34)))
    if _rain>.023 and _g.distance_mode!=2 and q>0:
        if not _glass:_glass=_droplets()
        _glass.visible=true
        var gmat:=_glass.material_override as ShaderMaterial
        gmat.set_shader_parameter("clock",_clock)
        gmat.set_shader_parameter("speed",smoothstep(23.,192.,_g.player.speed))
        gmat.set_shader_parameter("tint",Vector3(.87,.914,1.))
        gmat.set_shader_parameter("down",Vector2(-_camera.basis.x.y,-_camera.basis.y.y))
        gmat.set_shader_parameter("strength",_rain*.79)
        _glass.multimesh.visible_instance_count=[0,43,98,164][q]
    elif _glass:_glass.visible=false

func _process(_dt):
    if not is_instance_valid(_g):return
    if _g.paused or _g.phase=="end":
        if _glass:_glass.visible=false
        if _fog:_fog.visible=false

func tick(dt:float):
    _clock+=dt
    var q:int=_g.effective_quality
    if _g.performance!=null:
        _thermal=_g.performance.level
        if _thermal>=2:q=0
    var clouds:int=q if _g.detail_clouds<0 else mini(_g.detail_clouds,3)
    if _thermal>=1:clouds=mini(clouds,q)
    var weights:PackedFloat32Array=_g.climate._current
    var humid:=weights[4]+weights[5]+weights[6]+weights[7]+weights[8]
    var light:=_sun.global_basis.z.normalized()
    var eye:=_camera.position
    _cloud.drift(dt,clouds,humid,light)
    var desired:float=_cloud.extinction(eye)
    _depth=lerpf(_depth,desired,1.-exp(-dt*11.))
    if _depth>.014:
        if not _fog:_fog=_veil()
        _fog.visible=true
        var fogmat:=_fog.material_override as ShaderMaterial
        var tone:=Vector3(.868,.912,.963).lerp(Vector3(.121,.174,.26),weights[3])
        tone= tone.lerp(Vector3(1.,.654,.481),weights[2]*.74+weights[1]*.37)
        tone*=1.-humid*.237
        fogmat.set_shader_parameter("tint",tone)
        fogmat.set_shader_parameter("clock",_clock)
        fogmat.set_shader_parameter("motion",Vector2(_g.player.velocity.x,_g.player.velocity.z)*.01)
        fogmat.set_shader_parameter("strength",_depth*(.72 if _g.distance_mode!=2 else .56))
    elif _fog:_fog.visible=false
    _optics(dt,weights,q,light)
    if _way and _g.get("up")!=null and _g.up.has("mobile"):
        var amount:int=_g.up.mobile.prefs.get("cars",1)
        if amount!=_way.density:
            _way.density=amount
            _way._quality=-1
    if _way:_way.advance(dt,eye,q,weights[3]+.28*weights[7]+.14*weights[2])
    if _rapids:_rapids.advance(_clock,weights[3],q)
    if _thermal>=2:
        _ribbon.visible=false
        _tips.reset()
    else:
        _ribbon.visible=true
        _ribbon.advance(_g,dt,q,weights[3],humid)
        var moisture:float=humid-_g.climate.weather_fx.sand-(weights[6]+weights[7])*(1.-_g.climate.rain_factor)
        if _g.has_method("vehicle_id") and _g.vehicle_id()>=3 and _g.vehicle_id()<=10:_tips.reset()
        else:_tips.advance(_g.player,_g.kind,dt,clampf(moisture,0.,1.),weights[3])

func shift_origin(delta:Vector3):
    _cloud.shift_origin(delta)
    for trail in _ribbon._history.values():
        for i in trail.points.size():
            trail.points[i]+=delta
    _tips.reset()
