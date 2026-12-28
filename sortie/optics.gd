extends RefCounted
## The two eyes share the world, light maps, materials and flight simulation.
## A second render target exists only when the pilot selects stereo.
const LENS=preload("res://sortie/optics.gdshader")
var g
var twin:=false
var strict:=false
var glasses:=0
var right_view:SubViewport
var second:Camera3D
var layer:TextureRect
var mat:ShaderMaterial
var head:=Vector2.ZERO
var _ipd:=.032
var _saved_camera:=0
var _last_frame:=-1
var _has_gyro:=false

func setup(game):
    g=game
    var style:int=g.sortie.active.view
    _saved_camera=g.distance_mode
    twin=style==2
    strict=style>0
    if strict:g.distance_mode=2
    _ipd=g.sortie.data.ipd*.0005
    _has_gyro=OS.has_feature("mobile") and DisplayServer.get_name()!="headless"
    if twin:
        right_view=SubViewport.new()
        right_view.name="RightEye"
        right_view.world_3d=g.surface.world_3d
        right_view.audio_listener_enable_3d=false
        right_view.gui_disable_input=true
        right_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        g.add_child(right_view)
        second=Camera3D.new()
        right_view.add_child(second)
        second.make_current()
        second.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        resize()
    if strict:g._follow(.11)
    if twin:apply()

func resize():
    if not twin or not right_view:return
    var v:Vector2=g.get_viewport().get_visible_rect().size
    var height:=mini(roundi(v.y),704 if g.effective_quality>=2 else 510)
    var dims:=Vector2i(roundi(height*v.x/v.y*.5),height)
    g.surface.size=dims
    right_view.size=dims

func look(dt:float,v:Vector2)->Vector2:
    if not twin:return v
    if _has_gyro and g.sortie.data.motion!=0:
        var gyro:=Input.get_gyroscope()
        var gain:float=1. if g.sortie.data.motion==1 else 1.45
        if gyro.length_squared()>.0004:
            head=(head+Vector2(gyro.y,-gyro.x)*gain*dt).clamp(Vector2(-2.51,-1.34),Vector2(2.51,1.34))
    return v+head

func step():
    if not twin or not is_instance_valid(second):return
    if g.surface.size!=right_view.size:resize()
    var cam:Camera3D=g.camera
    cam.h_offset=-_ipd
    second.transform=cam.global_transform
    second.h_offset=_ipd
    second.fov=cam.fov
    second.near=cam.near
    second.far=cam.far
    second.cull_mask=cam.cull_mask
    second.environment=cam.environment

func cycle():
    var thermal:bool=g.vehicle_id() in [0,3,4,12,13]
    glasses=(glasses+1)%(3 if thermal else 2)
    apply()

func apply():
    if not mat:
        layer=TextureRect.new()
        layer.name="PilotOptics"
        layer.texture=g.surface.get_texture()
        layer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
        layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
        g.flight_view.add_child(layer)
        layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        mat=ShaderMaterial.new()
        mat.shader=LENS
        layer.material=mat
        mat.set_shader_parameter("twin",twin)
        if twin:mat.set_shader_parameter("other_eye",right_view.get_texture())
    layer.visible=twin or glasses!=0
    mat.set_shader_parameter("optics",glasses)

func finish():
    if strict:g.distance_mode=_saved_camera
    if right_view:right_view.queue_free()
    if layer:layer.queue_free()
    second=null
    right_view=null
