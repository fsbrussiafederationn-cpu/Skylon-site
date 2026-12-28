extends Node
## A small, purely cinematic side angle for the arcade animation. The
## observer receives the visible mesh only, never its future positions.
## It cannot steer the scene and never changes the pilot's camera.
var game
var camera:Camera3D
var feed:SubViewport
var focus:MeshInstance3D
var _side:=Vector3.RIGHT
var _last:=Vector3.ZERO
var _age:=0.
var _tail:=0.
var _timer:=0.
var _ready_frame:=-1
var _cut:=false

func setup(context):
    game=context
    game.hud.draw.connect(_hud)

func toggle():
    game.side_camera=not game.side_camera
    game._persist_in=.5
    if not game.side_camera:clear()

func clear():
    focus=null
    _ready_frame=-1
    if feed:feed.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _create():
    feed=SubViewport.new()
    feed.name="SideAngle"
    feed.world_3d=game.surface.world_3d
    feed.size=Vector2i(320,180)
    feed.gui_disable_input=true
    feed.audio_listener_enable_3d=false
    feed.render_target_update_mode=SubViewport.UPDATE_DISABLED
    feed.positional_shadow_atlas_size=0
    add_child(feed)
    camera=Camera3D.new()
    camera.fov=39.
    camera.far=3500.
    camera.near=.20
    camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    feed.add_child(camera)
    camera.make_current()

func follow(item:MeshInstance3D):
    if not game.side_camera or not game.hud._monitor_rect.has_area():return
    if not feed:_create()
    focus=item
    _age=0.
    _tail=0.
    _timer=0.
    _cut=false
    _last=item.global_position
    var right:=item.global_basis.x
    right.y=0.
    _side=right.normalized() if right.length_squared()>.04 else Vector3.RIGHT

func _process(dt:float):
    if not is_instance_valid(focus) or not is_instance_valid(game) or game.paused:return
    if not is_instance_valid(game.hud) or game.phase!="flight" or not game.side_camera:
        clear()
        return
    _age+=dt
    var aim:=focus.global_position
    if not focus.visible:
        if not _cut:
            _last=aim
            _timer=0.
            _cut=true
        _tail+=dt
        if _tail>(5.4 if game.arena and game.arena.fab==2 else 2.65):
            clear()
            return
    if game.hidden_ui or game.live_preview or not game.hud._monitor_rect.has_area():return
    _timer-=dt
    if _timer>0.:return
    var cheap:bool=game.effective_quality==0 or game.performance.thermal>=2
    _timer=1./(14. if cheap else 24.)
    var dims:=Vector2i(224,126) if cheap else Vector2i(320,180)
    if feed.size!=dims:
        feed.size=dims
        _ready_frame=-1
    var rear:=_side.cross(Vector3.UP)
    var eye:=aim+_side*(5.6+smoothstep(.0,.68,_age)*1.8)+rear*1.72+Vector3.UP*1.67
    if _cut:
        var open:=smoothstep(0.,2.6,_tail)
        aim=_last+Vector3.UP*lerpf(12.,34.,open)
        var zoom:float=[1.,1.75,4.8][game.arena.fab] if game.arena else 1.
        aim.y+=open*74.*(zoom-1.)
        eye=aim+((_side+rear*.44)*lerpf(134.,248.,open)+Vector3.UP*31.)*zoom
        camera.far=1950.
    else:
        _last=aim
        camera.far=3500.
    eye.y=maxf(eye.y,game._ground(eye)+1.)
    camera.position=eye
    camera.look_at(aim,Vector3.UP)
    feed.render_target_update_mode=SubViewport.UPDATE_ONCE
    if _ready_frame<0:_ready_frame=Engine.get_process_frames()+1

func _hud():
    var h=game.hud
    if not is_instance_valid(h) or game.paused or game.phase!="flight" or not h.visible:return
    if not game.side_camera or not is_instance_valid(focus) or _ready_frame<0 or Engine.get_process_frames()<_ready_frame:return
    var box:Rect2=h._monitor_rect
    if not box.has_area():return
    var inner:=box.grow(-3.)
    h.draw_rect(box,Color("07101aec"))
    h.draw_texture_rect(feed.get_texture(),inner,false)
    h.draw_rect(box,Color("d4e5f2a6"),false,1.,true)
    h.draw_rect(Rect2(inner.position,Vector2(98.,23.)),Color("030914cd"))
    h.draw_circle(inner.position+Vector2(12.,11.5),3.7,Color("ff5846"))
    h._text("КАМЕРА 02",inner.position+Vector2(56.,11.),13,h.WHITE)
