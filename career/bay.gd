extends SubViewport
## Workshop showroom. Geometry is merged into a static batch, one unlit
## batch and a crew batch. Sleep the whole viewport when not interacting.
const Aircraft=preload("res://planes/aircraft.gd")
const SLATE:=Color("22303c")
const DARK:=Color("101c28")
const STEEL:=Color("596b7c")
const LIGHT:=Color("cae5fc")
const AMBER:=Color("f1a344")
const WHITE:=Color("b1c6d6")
const RED:=Color("b3372b")
const BLACK:=Color("101215")
const PRESETS:=["Общий план","Профиль","Крыло","Сверху","Рули","Бригада"]
var aircraft=Aircraft.new()
var crew:=Node3D.new()
var kind:=-1
var light:=0
var preset:=0
var orbit:=false
var moving:=false
var yaw:=-.86
var tilt:=.32
var distance:=1.
var focus:=Vector3.ZERO
var _tool:SurfaceTool
var _camera:=Camera3D.new()
var _key:=DirectionalLight3D.new()
var _rim:=DirectionalLight3D.new()
var _env:=Environment.new()
var _tier:=1
var _t:=0.
var _box:=BoxMesh.new().surface_get_arrays(0)
var _sphere:Array
var _wheel:Array
var _p:=Transform3D.IDENTITY

func setup(tier:int,k:int):
    _tier=tier
    size=Vector2i(1050,680) if tier>0 else Vector2i(720,466)
    msaa_3d=Viewport.MSAA_2X if tier>0 else Viewport.MSAA_DISABLED
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    world_3d=World3D.new()
    world_3d.environment=_env
    _env.background_mode=Environment.BG_COLOR
    _env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    _env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
    add_child(_key)
    _key.rotation_degrees=Vector3(-55.,-65.,0.)
    _key.shadow_enabled=preload("res://systems/governor.gd").can_shadow()
    _key.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    _key.directional_shadow_max_distance=58.
    _key.shadow_normal_bias=.34
    add_child(_rim)
    _rim.rotation_degrees=Vector3(-27.,136.,0.)
    add_child(_camera)
    add_child(crew)
    _camera.fov=34.
    _camera.near=.1
    _camera.far=104.
    var ball:=SphereMesh.new()
    ball.radial_segments=12
    ball.rings=5
    _sphere=ball.surface_get_arrays(0)
    var tyre:=CylinderMesh.new()
    tyre.height=1.
    tyre.radial_segments=12
    tyre.rings=0
    _wheel=tyre.surface_get_arrays(0)
    _environment()
    add_child(aircraft)
    set_model(k)
    cycle_light(0)

func cycle_light(index:int):
    light=index
    _env.background_color=[Color("90b8d5"),Color("e99157"),Color("111b2e")][index]
    _env.ambient_light_color=[Color("b4cbe9"),Color("b2c2e5"),Color("8da8e7")][index]
    _env.ambient_light_energy=[.50,.46,.27][index]
    _key.light_color=[Color("ffefdd"),Color("ffae66"),Color("809fff")][index]
    _key.light_energy=[1.14,1.39,.83][index]
    _rim.light_color=[Color("96c8ff"),Color("ffda9d"),Color("fdb25c")][index]
    _rim.light_energy=[.76,1.,1.34][index]
    refresh()

func set_model(index:int):
    if kind==index:return
    kind=index
    aircraft.setup(index)
    aircraft.set_quality(_tier)
    if preset==5:crew.visible=true
    set_view(preset)

func set_view(index:int):
    preset=index
    distance=1.
    orbit=false
    yaw=[-.86,-.06,.73,.01,.91,-.76][index]
    tilt=[.33,.08,.54,1.52,.11,.08][index]
    focus=Vector3(0,[2.32,2.1,1.85][kind],0)
    if index==2:focus=Vector3(3.1,2.52,2.8) if kind<2 else Vector3(2.,2.85,-1.7)
    if index==4:focus=Vector3(0,3.55,6.9) if kind<2 else Vector3(0,2.3,2.)
    if index==5:
        focus=Vector3(7.5,1.02,-4.82)
        crew.visible=true
    refresh()

func refresh():
    var d:float=[25.,24.,16.,31.,15.,7.7][preset]
    if kind==2 and preset!=5:d*=.69
    # Keep the camera inside the service bay, including the close shots.
    var dir:=Vector3(cos(yaw)*cos(tilt),sin(tilt),sin(yaw)*cos(tilt))
    _camera.position=focus+dir*distance*d
    _camera.look_at(focus)
    render_target_update_mode=SubViewport.UPDATE_ONCE

func rotate_by(delta:Vector2):
    orbit=false
    yaw+=delta.x*.007
    tilt=clampf(tilt+delta.y*.006,.015,1.56)
    refresh()

func zoom(factor:float):
    distance=clampf(distance*factor,.63,1.20)
    refresh()

func _process(dt):
    if moving or orbit:
        _t+=dt
        if moving:
            aircraft.controls(Vector2(sin(_t*2.35),cos(_t*1.7)),sin(_t*1.65),.5+.5*cos(_t),1.)
            aircraft.animate(dt,0.)
        if orbit:yaw+=dt*.32
        refresh()

func demo():
    moving=not moving
    if not moving:aircraft.controls(Vector2.ZERO,0.,0.,1.)
    refresh()

func _begin():
    _tool=SurfaceTool.new()
    _tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func _end(target:Node,unlit:=false):
    var material:=StandardMaterial3D.new()
    material.vertex_color_use_as_albedo=true
    material.vertex_color_is_srgb=true
    material.roughness=.69
    if unlit:material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _tool.set_material(material)
    _tool.index()
    var instance:=MeshInstance3D.new()
    instance.mesh=_tool.commit()
    instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if target==crew else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    target.add_child(instance)

func _shape(mesh:Array,center:Vector3,dims:Vector3,paint:Color,turn:=Basis.IDENTITY):
    var vertex:PackedVector3Array=mesh[Mesh.ARRAY_VERTEX]
    var norm:PackedVector3Array=mesh[Mesh.ARRAY_NORMAL]
    var basis:=_p.basis*turn
    var c:=_p*center
    _tool.set_color(paint)
    for i in mesh[Mesh.ARRAY_INDEX]:
        _tool.set_normal((basis*(norm[i]/dims)).normalized())
        _tool.add_vertex(c+basis*(vertex[i]*dims))

func _rect(c:Vector3,dims:Vector3,paint:Color,turn:=Basis.IDENTITY):
    _shape(_box,c,dims,paint,turn)

func _beam(a:Vector3,b:Vector3,width:float,paint:Color):
    var ab:=b-a
    _rect((a+b)*.5,Vector3(width,ab.length()+.01,width),paint,Basis(Quaternion(Vector3.UP,ab.normalized())))

func _human(position:Vector3,angle:float,coat:Color):
    _p=Transform3D(Basis(Vector3.UP,angle),position)
    _shape(_sphere,Vector3(0,1.19,0),Vector3(.51,.81,.3),SLATE)
    _shape(_sphere,Vector3(0,1.32,0),Vector3(.53,.54,.32),coat)
    _shape(_sphere,Vector3(0,1.645,.03),Vector3(.24,.305,.26),Color("b98561"))
    _shape(_sphere,Vector3(0,1.72,.016),Vector3(.30,.23,.32),AMBER)
    _shape(_sphere,Vector3(0,1.675,.04),Vector3(.34,.064,.39),AMBER)
    _shape(_sphere,Vector3(0,1.63,.118),Vector3(.22,.072,.126),BLACK)
    _rect(Vector3(0,1.13,.124),Vector3(.33,.041,.045),WHITE)
    _rect(Vector3(0,.944,0),Vector3(.408,.088,.29),BLACK)
    for side in [-1,1]:
        var foot:=Vector3(.21*side,.093,side*.08)
        var knee:=Vector3(.15*side,.48,.052+side*.065)
        var hip:=Vector3(.112*side,.899,0)
        _beam(hip,knee,.18,SLATE)
        _beam(knee,foot,.145,DARK)
        _shape(_sphere,knee,Vector3(.191,.20,.19),SLATE)
        _shape(_sphere,foot+Vector3.BACK*.043,Vector3(.17,.18,.31),BLACK)
        var shoulder:=Vector3(.21*side,1.45,0)
        var elbow:=Vector3(.29*side,1.15,.079)
        var hand:=Vector3(.157*side,1.27,.33)
        _beam(shoulder,elbow,.123,SLATE)
        _shape(_sphere,shoulder,Vector3(.155,.17,.159),SLATE)
        _beam(elbow,hand,.105,SLATE)
        _shape(_sphere,hand,Vector3(.115,.145,.12),BLACK)
        _rect(Vector3(.11*side,1.34,.132),Vector3(.041,.35,.038),WHITE)
        _shape(_sphere,Vector3(.131*side,1.636,.017),Vector3(.09,.15,.105),DARK)
    _rect(Vector3(0,1.3,.33),Vector3(.34,.028,.27),STEEL,Basis(Vector3.RIGHT,-.58))
    _p=Transform3D.IDENTITY

func _cart(at:Vector3):
    _p.origin=at
    _rect(Vector3(0,.589,0),Vector3(1.02,.84,.59),RED)
    for n in 5:
        _rect(Vector3(0,.33+.143*n,-.305),Vector3(.953,.118,.023),DARK)
        _rect(Vector3(0,.365+.143*n,-.323),Vector3(.612,.019,.036),WHITE)
    _rect(Vector3(0,1.031,0),Vector3(1.12,.06,.65),STEEL)
    for i in [-1,1]:
        for j in [-1,1]:
            _shape(_wheel,Vector3(.425*i,.106,.23*j),Vector3(.215,.087,.215),BLACK,Basis(Vector3.FORWARD,PI*.5))
    _p.origin=Vector3.ZERO

func _environment():
    _begin()
    _rect(Vector3(0,-.17,0),Vector3(92,.34,92),Color("273644"))
    for n in range(-9,10):
        _rect(Vector3(0,.003,4*n),Vector3(79,.003,.026),SLATE)
        _rect(Vector3(4*n,.003,0),Vector3(.026,.003,79),SLATE)
    for side in [-1,1]:
        for x in [9.5,10.05]:
            _rect(Vector3(side*x,.01,0),Vector3(.094,.012,70),AMBER)
        _rect(Vector3(0,.01,side*11),Vector3(20,.012,.14),AMBER)
        for z in range(-10,11):
            _rect(Vector3(side*9.78,.01,z),Vector3(.78,.011,.25),AMBER,Basis(Vector3.UP,-.74))
        for index in 2:
            _p=Transform3D(Basis(Vector3.UP,side*(PI if index==0 else .5)) if side<0 else Basis(Vector3.UP,index*PI*.5),Vector3.ZERO)
            _rect(Vector3(0,17,40),Vector3(80,34,.5),DARK)
            _rect(Vector3(0,3,39.6),Vector3(80,6,.45),SLATE)
            _rect(Vector3(0,3.75,39),Vector3(80,.42,.3),AMBER)
            for x in range(-38,39,4):
                _rect(Vector3(x,11.,38.9),Vector3(.39,22,.55),STEEL)
                _rect(Vector3(x+2,4.75,38.988),Vector3(3.38,.55,.44),WHITE)
                _beam(Vector3(x,10.,38.),Vector3(x,16.,31.),.45,STEEL)
                _rect(Vector3(x,16.,35.),Vector3(.4,.36,9),SLATE)
            for x in range(-32,33,16):
                _rect(Vector3(x,1.67,39),Vector3(4.5,3.34,.4),DARK)
                for i in 12:_rect(Vector3(x,.26*i+.2,38.65),Vector3(4.12,.19,.3),STEEL)
    _p=Transform3D.IDENTITY
    for i in [-1,1]:
        for j in [-1,1]:
            _cart(Vector3(i*11.81,0,j*6.))
    _end(self)
    _begin()
    for i in 4:
        _p=Transform3D(Basis(Vector3.UP,i*PI*.5),Vector3.ZERO)
        for x in range(-39,40,4):
            for y in range(7,11,2):
                _rect(Vector3(x+1.94,y,39.),Vector3(3.71,1.7,.78),LIGHT.darkened(.13 if (x+y)%3==0 else 0.))
            _rect(Vector3(x+1.93,5.53,38.5),Vector3(2.23,.135,.34),Color.WHITE)
    _p=Transform3D.IDENTITY
    _end(self,true)
    _begin()
    _human(Vector3(7.17,0,-4.54),1.37,AMBER)
    _human(Vector3(8.43,0,-4.6),-1.42,RED)
    _cart(Vector3(6.91,0,-5.43))
    _end(crew)
