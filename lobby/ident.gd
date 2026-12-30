extends Control
## Cold start only. Returning to the hangar reloads main.tscn directly.
const Aircraft=preload("res://planes/aircraft.gd")
const Profiles=preload("res://career/profiles.gd")
const MAIN:="res://main.tscn"
const DURATION:=7.
const RATE:=60
const TITLE:="ПОЗЫВНОЙ"
const STUDIO:="SKYLON"
const ENGINE=preload("res://sound/overflight.ogg")
var plane=Aircraft.new()
var camera:=Camera3D.new()
var stage:=SubViewport.new()
var sky:=ShaderMaterial.new()
var engine:=AudioStreamPlayer.new()
var _title:=FontVariation.new()
var _label:=FontVariation.new()
var _image:=TextureRect.new()
var _sun:=DirectionalLight3D.new()
var _age:=0.
var _skip:=-1.
var _playing:=false
var _ready_frame:=false
var _finished:=false
var _requested:=false
var _loader:=Thread.new()
var _waiting:=0.
var _level:=.0
var _suspended:=false
var _overlay:=Control.new()
var _old_fps:=0
var preview:=false

func _ready():
    _old_fps=Engine.max_fps
    if not preview:Engine.max_fps=RATE
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    var cfg:=ConfigFile.new()
    Profiles.read(cfg)
    var mix=cfg.get_value("pilot","mix_values",[])
    var gain:=clampf(float(cfg.get_value("pilot","volume",.8)),0.,1.)
    if mix is Array and mix.size()==8:gain*=clampf(float(mix[0]),0.,1.)
    _level=.76*gain
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color(0,0,0,0)
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("adbad4")
    env.ambient_light_energy=.75
    stage.world_3d=World3D.new()
    stage.world_3d.environment=env
    stage.transparent_bg=true
    stage.handle_input_locally=false
    stage.gui_disable_input=true
    stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    stage.msaa_3d=Viewport.MSAA_2X
    stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    add_child(stage)
    var background:=ColorRect.new()
    background.mouse_filter=Control.MOUSE_FILTER_IGNORE
    sky.shader=preload("res://lobby/dawn.gdshader")
    sky.set_shader_parameter("field",preload("res://lobby/dawn.webp"))
    background.material=sky
    add_child(background)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _image.texture=stage.get_texture()
    _image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    _image.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(_image)
    _image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(_overlay)
    _overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _overlay.draw.connect(_letters)
    _title.base_font=preload("res://fonts/NotoSansDisplay-Italic.ttf")
    _title.variation_opentype={0x77676874:895.,0x77647468:100.}
    _label.base_font=preload("res://fonts/Onest.ttf")
    _label.variation_opentype={0x77676874:650.}
    resized.connect(_resize)
    _resize()
    stage.add_child(camera)
    camera.keep_aspect=Camera3D.KEEP_WIDTH
    camera.fov=38.
    camera.near=.6
    camera.far=130.
    camera.current=true
    stage.add_child(plane)
    plane.setup(1)
    plane.set_flying(true)
    plane.set_quality(2)
    if plane._glass:plane._glass.set_shader_parameter("glass_tint",Color("d89448"))
    stage.add_child(_sun)
    _sun.rotation_degrees=Vector3(-19.,76.,0.)
    _sun.light_color=Color("ffb473")
    _sun.light_energy=2.42
    _sun.light_specular=.28
    var fill:=DirectionalLight3D.new()
    stage.add_child(fill)
    fill.rotation_degrees=Vector3(-33.,-65.,0.)
    fill.light_color=Color("ffdbc9")
    fill.light_energy=1.28
    fill.light_specular=.4
    engine.stream=ENGINE
    engine.volume_linear=_level
    add_child(engine)
    # Draw once behind black so the whole aircraft is in the first frustum.
    seek(2.4)
    _age=0.
    if preview:
        set_process(false)
        return
    # One owner for the PackedScene while the splash is on screen.
    # Only the main thread touches live nodes and swaps scenes.
    _requested=_loader.start(_fetch_menu)==OK

func _resize():
    if size.x<1. or size.y<1.:return
    var bounds:=Vector2(get_viewport().get_window().size)
    var w:=minf(bounds.x,1440.)
    stage.size=Vector2i(maxi(64,roundi(w)),maxi(48,roundi(w*size.y/size.x)))

func seek(time:float):
    _age=clampf(time,0.,DURATION)
    var t:=_age/DURATION
    # Roll through a single tracking move: rear quarter, wing level, bow.
    var angle:=lerpf(1.165,-1.15,t)-.040*sin(t*PI)
    var height:=lerpf(.33,.077,smoothstep(.08,.57,t))+.143*smoothstep(.6,.985,t)
    var side:=Vector3(-cos(angle),0,sin(angle))
    var radius:=39.5-6.3*smoothstep(.11,.55,t)+1.55*smoothstep(.69,1.,t)
    var pivot:=Vector3(0.,2.44,-.45)
    var offset:=(side*cos(height)+Vector3.UP*sin(height))*radius
    camera.position=pivot+offset
    camera.look_at(pivot)
    var basis_:Basis=camera.basis
    var entry:=1.-smoothstep(-.505,1.94,_age)
    var aspect:=size.y/maxf(1.,size.x)
    var length:=tan(deg_to_rad(camera.fov*.5))
    # Keep the titles clear on ultra-wide phones.
    var half:=radius*length*aspect
    plane.position=basis_.x*(entry*22.2-.58*sin(t*PI*1.3))-basis_.y*(entry*half*1.03+half*(.025+.23*smoothstep(.42,.85,t)))
    plane.rotation=Vector3(.026+.026*sin(t*PI),.025*sin(t*PI),-.035+.075*sin(t*PI*1.4))
    plane.controls(Vector2(.11*cos(t*PI),.06*sin(t*PI*2.)),.03*sin(t*TAU),0.,0.)
    plane.animate(1./RATE,.92-.09*smoothstep(4.,6.9,_age))
    var aperture:=Aircraft.GLOW_ANCHORS[1]
    var ratio:=Vector2(stage.size)
    for i in 2:
        var exit_port:Vector3=plane.to_global(aperture if i==0 else aperture*Vector3(-1,1,1))
        var tip:Vector2=camera.unproject_position(exit_port)/ratio
        var end:Vector2=camera.unproject_position(exit_port+plane.basis.z*4.86)/ratio
        sky.set_shader_parameter(&"left" if i==0 else &"right",Vector4(tip.x,tip.y,end.x-tip.x,end.y-tip.y))
    sky.set_shader_parameter("inv_aspect",aspect)
    sky.set_shader_parameter("sight",-basis_.z)
    sky.set_shader_parameter("across",basis_.x*length)
    sky.set_shader_parameter("above",basis_.y*length*aspect)
    sky.set_shader_parameter("time_s",_age)
    _overlay.queue_redraw()

func _tracked(word:String,font:Font,size_px:int,spacing:float,y:float,tone:Color):
    var advance:=spacing*float(word.length()-1)
    for ch in word:advance+=font.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x
    var x:float=(size.x-advance)*.5
    for ch in word:
        var pt:=Vector2(roundf(x),roundf(y))
        _overlay.draw_string(font,pt+Vector2(1.,3.),ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,Color(.12,.06,.065,tone.a*.59))
        _overlay.draw_string(font,pt,ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,tone)
        x+=font.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x+spacing

func _letters():
    var u:=minf(size.x/1280.,size.y/570.)
    var bar:=maxf(0.,(size.y-size.x/2.12)*.5)
    var y:=bar+(size.y-2.*bar)*.194
    var v:=smoothstep(3.06,3.98,_age)
    if v>0.:
        _tracked(TITLE,_title,roundi(82.*u),(13.+8.*(1.-v))*u,y+(5.-8.*v)*u,Color(Color("fff7e6"),v))
    var w:=smoothstep(3.55,4.35,_age)
    if w>0.:
        _tracked(STUDIO,_label,roundi(24.*u),10.*u,y+38.*u,Color(Color("ffede0"),w))
        for sign_ in [-1.,1.]:
            var a:=Vector2(size.x*.5+sign_*104.*u,y+29.*u)
            _overlay.draw_line(a,a+Vector2.RIGHT*sign_*75.*w*u,Color(1.,.84,.64,.85*w),1.25*u,true)
    if bar>.0:
        _overlay.draw_rect(Rect2(0.,0.,size.x,bar),Color.BLACK)
        _overlay.draw_rect(Rect2(0.,size.y-bar,size.x,bar),Color.BLACK)
    var fade:=1.-smoothstep(.04,.48,_age)+smoothstep(6.51,7.,_age)
    if _skip>=.0:fade=maxf(fade,smoothstep(.0,.15,_skip))
    if fade>.0:_overlay.draw_rect(Rect2(Vector2.ZERO,size),Color(0.,0.,0.,fade))
    if _waiting>.22:
        var alpha:=smoothstep(.22,.48,_waiting)
        var at:=Vector2(size.x*.5,size.y*.5)
        _overlay.draw_arc(at-Vector2(0.,26.*u),14.*u,_waiting*4.,_waiting*4.+4.4,32,Color(1.,.77,.45,alpha),2.6*u,true)
        _overlay.draw_string(_label,Vector2(.0,at.y+28.*u),"Загрузка ангара",HORIZONTAL_ALIGNMENT_CENTER,size.x,roundi(19.*u),Color(.82,.86,.92,alpha))

func skip():
    if _skip<0. and not _finished:_skip=0.

func _input(e):
    if (e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed
        or e is InputEventKey and e.pressed or e is InputEventJoypadButton and e.pressed):
        get_viewport().set_input_as_handled()
        skip()

func _notification(what:int):
    if what==NOTIFICATION_WM_GO_BACK_REQUEST:skip()
    elif what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_RESUMED:
        _suspended=what==NOTIFICATION_APPLICATION_PAUSED
        if engine:engine.stream_paused=_suspended

func _process(dt):
    if _suspended or _finished:return
    # Do not start the fly-by until the first black frame has also warmed
    # the shaders. A slow device still hears the roar at the right moment.
    if not _ready_frame:
        _ready_frame=true
        return
    if not _playing:
        _playing=true
        if _level>.001 and _skip<.0:engine.play()
        dt=0.
    if _skip>=0.:
        _skip+=dt
        engine.volume_linear=_level*(1.-smoothstep(.0,.13,_skip))
    seek(_age+dt)
    if _age<DURATION and _skip<.15:return
    if _requested and _loader.is_alive():
        _waiting+=dt
        stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
        return
    _finished=true
    engine.stop()
    Engine.max_fps=_old_fps
    var scene=_loader.wait_to_finish() if _requested else load(MAIN)
    if scene:
        get_tree().change_scene_to_packed(scene)
    else:
        get_tree().change_scene_to_file(MAIN)

static func _fetch_menu():
    return load(MAIN)

func _exit_tree():
    if _loader.is_started():_loader.wait_to_finish()
