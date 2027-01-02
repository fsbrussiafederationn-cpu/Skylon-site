extends Control
## A live post-flight view. The sortie is settled exactly once before this
## screen is created. Only the traffic, wrecks, effects and camera advance.
const Fleet=preload("res://fleet/catalog.gd")
const HOME=preload("res://lobby/icons/warehouse.svg")
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const AMBER:=Color("ffcc7c")
const LIGHT:=Color("eef4fc")
var panel:="observer"
var game
var target:Node3D
var watch:=false
var home:=Rect2()
var view:=Rect2()
var pilot_view:=Rect2()
var breakdown:=Rect2()
var editor
var pilot_cam:=false
var _escape
var _stage:=-1
var _press:=-1
var _finger:=-2
var _clock:=0.
var _yaw:=0.
var _distance:=27.
var _pitch:=.21
var _drag:=Vector2.ZERO
var _origin:=Vector2.ZERO
var _floor_at:Callable
var _next_sample:=0.
var _heading:=Vector3.FORWARD
var _scale:=1.
var _font:=FontVariation.new()
var _subject:=""
var _leaving:=false

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    _font.base_font=FONT
    _font.variation_opentype={0x77676874:600.,0x77647468:95.}
    modulate.a=0.
    resized.connect(_layout)
    _layout()

func _layout():
    var area:=Rect2(Vector2.ZERO,size)
    if is_instance_valid(game.hud) and game.hud._area.has_area():
        area=game.hud._area
    _scale=minf(area.size.x/850.,area.size.y/510.)
    var h:=maxf(44.,56.*_scale)
    var pos:=Vector2(area.get_center().x-284.*_scale,area.end.y-h-22.*_scale)
    home=Rect2(pos,Vector2(184.*_scale,h))
    view=Rect2(pos+Vector2(196.*_scale,0.),Vector2(372.*_scale,h))
    pilot_view=Rect2(area.end.x-192.*_scale,area.position.y+9.*_scale,178.*_scale,h*.85)
    breakdown=Rect2(area.position+Vector2(12.,9.)*_scale,Vector2(162.*_scale,h*.85))
    _finger=-2
    _press=-1
    queue_redraw()

func _live(n:Node3D)->bool:
    return is_instance_valid(n) and n.visible and n.get_meta("team",1)!=0 and n.get_meta("round_hp",0)>0

func _find(after:Node3D=null)->Node3D:
    if not game.traffic:return null
    var list:Array=game.traffic.bots
    var best:Node3D
    var d:=INF
    var at:int=list.find(after)
    for i in list.size():
        var other:Node3D=list[(at+1+i)%list.size()]
        if not _live(other):continue
        if at>=0:return other
        var distance:=other.position.distance_squared_to(game.player.position)
        if distance<d:
            d=distance
            best=other
    return best

func begin(killer:Node3D):
    target=killer if _live(killer) else _find()
    _floor_at=game._ground
    game.activate_preview(true)
    game.cabin.active(false)
    game.camera.near=.48
    game.craft.show()
    game.craft.animate(0.,0.)
    game.craft.set_wear(Vector4(.94,.86,.9,.95))
    game.pulses.hide()
    game.sparks.hide()
    if game.comet_view:
        game.comet_view.cancel()
        game.comet_view.hide()
    game.pace.hide()
    game.flight_view.material=null
    if game.radio:game.radio.stop()
    game.warning=0.
    game.alert_time=0.
    var p=game.player
    _escape=game.sortie.live.escape
    if _escape.requested or game.lives<=0 and game.altitude>18.:_escape.start()
    var fall=game.air_effects.own_fall
    fall.start(p,p.velocity,-1. if p.roll<0. else 1.,game.vehicle_id(),p.gear>.9)
    if not _escape.requested:game.air_effects.burst(p.position+p.basis.y*1.65,p.velocity*.15,29)
    _set_view(false)
    pilot_cam=_escape.requested and _escape.stage>0

func _set_view(on:bool):
    pilot_cam=false
    watch=on and _live(target)
    _yaw=0.
    _pitch=.19
    _subject=""
    var actor:Node3D=target if watch else game.player
    if watch:
        _subject="%s    /    %s"%[actor.get_meta("callsign",""),Fleet.NAMES[actor.get_meta("vehicle_id",0)]]
    _distance=32. if watch else 27.
    _heading=(-actor.basis.z).slide(Vector3.UP).normalized()
    if _heading.length_squared()<.2:_heading=Vector3.FORWARD
    _move(0.,true)
    game.camera.reset_physics_interpolation()
    queue_redraw()

func _move(dt:float,snap:=false):
    if pilot_cam:
        _escape.follow(game.camera,_yaw,_pitch)
        return
    var actor:Node3D=target if watch else game.player
    var fall=game.air_effects.own_fall
    var axis:Vector3=-actor.basis.z if watch else fall.motion
    var resting:bool=not watch and fall.grounded
    var front:=axis.slide(Vector3.UP).normalized()
    if front.length_squared()>.3:
        _heading=_heading.lerp(front,1.-exp(-dt*5.5)).normalized()
    var h:=_pitch
    if resting:h+=.12*smoothstep(0.,2.2,fall.rest)
    var focus:Vector3=actor.position+Vector3.UP*1.8
    if not watch and not resting:
        # Keep the ground in frame during the descent.
        h+=clampf(-axis.normalized().y*.53,0.,.53)
    var dir:=_heading.rotated(Vector3.UP,_yaw)
    var offset:Vector3=(-dir*cos(h)+Vector3.UP*sin(h))*_distance
    var pos:=focus+offset
    pos.y=maxf(pos.y,game._ground(pos)+2.25)
    var cam:Camera3D=game.camera
    cam.position=pos if snap else cam.position.lerp(pos,1.-exp(-dt*22.))
    cam.position.y=maxf(cam.position.y,game._ground(cam.position)+1.5)
    cam.fov=52. if watch else 56.
    cam.look_at(focus+Vector3.UP*(.35 if watch else .75))
    if watch:game.sound.fly_by(target,cam)
    elif snap:game.sound.fly_by(null,null)

func tick(dt:float):
    if is_instance_valid(editor):return
    _clock+=dt
    modulate.a=smoothstep(.22,.51,_clock)
    var fx=game.air_effects
    _escape.tick(dt)
    game.sortie.live.sections.tick(dt)
    if _stage!=_escape.stage:
        _stage=_escape.stage
        queue_redraw()
    if fx.own_fall.step(game.player,dt,_floor_at):
        fx.impact(fx.own_fall.contact,game.traffic.bots.size() if game.traffic else 0)
    if game.traffic:game.traffic.tick(dt,game.camera.position,Vector3.ZERO)
    if game.traffic and not _live(target):
        target=_find()
        if watch:_set_view(target!=null)
        queue_redraw()
    _move(dt)
    fx.tick(dt)
    _next_sample-=dt
    if _next_sample<=0.:
        _next_sample=.22
        if game.sortie.field:game.sortie.field.stream(game.camera.position)

func back():
    if is_instance_valid(editor):
        editor.back()
        return
    if _leaving:return
    _leaving=true
    game.sound.cue("back")
    game.to_menu()
    if game.phase=="menu" and is_instance_valid(game.screen):
        game.screen.panel="hangar"
        game.screen.queue_redraw()

func _return_to_sky():
    editor=null
    queue_redraw()

func _activate(id:int):
    if id==3 and not is_instance_valid(editor):
        editor=load("res://sortie/debrief.gd").new()
        editor.game=game
        editor.closed.connect(_return_to_sky)
        add_child(editor)
        queue_redraw()
        return
    if id==0:
        back()
        return
    if (id==2 or id==1 and not game.traffic) and _escape.stage>0:
        var toggle:=not pilot_cam
        _set_view(false)
        pilot_cam=toggle
        _move(0.,true)
        game.camera.reset_physics_interpolation()
        return
    if id!=1 or not _live(target):return
    if watch:target=_find(target)
    game.sound.cue("click")
    _set_view(true)

func _key(point:Vector2)->int:
    if breakdown.has_point(point):return 3
    if _escape and _escape.stage>0 and game.traffic and pilot_view.has_point(point):return 2
    return 0 if home.has_point(point) else 1 if view.has_point(point) else -1

func _input(e):
    if _leaving or not visible or _clock<.27 or is_instance_valid(editor):return
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_ESCAPE:back()
        elif e.keycode in [KEY_ENTER,KEY_SPACE,KEY_RIGHT]:_activate(1)
        elif e.keycode==KEY_LEFT and watch:_set_view(false)
        else:return
        get_viewport().set_input_as_handled()
        return
    if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A,JOY_BUTTON_B]:
        _activate(0 if e.button_index==JOY_BUTTON_B else 1)
        get_viewport().set_input_as_handled()
        return
    var tap:bool=e is InputEventScreenTouch or e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT
    if not tap and not (e is InputEventScreenDrag or e is InputEventMouseMotion):return
    var id:int=e.index if e is InputEventScreenTouch or e is InputEventScreenDrag else -1
    var pos:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    if tap and e.pressed and not e.canceled and _finger==-2:
        _finger=id
        _press=_key(pos)
        _drag=pos
        _origin=pos
    if _finger!=id:return
    get_viewport().set_input_as_handled()
    if tap and (not e.pressed or e.canceled):
        var press:=_press
        _press=-1
        _finger=-2
        if not e.canceled:
            if press>=0 and _key(pos)==press:_activate(press)
            elif press<0 and watch and pos.distance_to(_origin)<5.:_set_view(false)
    elif not tap and _press<0:
        _yaw=wrapf(_yaw-(pos.x-_drag.x)*.006/_scale,-PI,PI)
        _pitch=clampf(_pitch+(pos.y-_drag.y)*.005/_scale,-.25,.84)
        _drag=pos
    queue_redraw()

func _button(box:Rect2,title:String,key:int,icon:Texture2D=null):
    var c:=box.get_center()
    var pad:=10.*_scale
    var pts:=PackedVector2Array([box.position+Vector2.RIGHT*pad,Vector2(box.end.x,box.position.y),box.end-Vector2.DOWN*pad,box.end-Vector2.RIGHT*pad,Vector2(box.position.x,box.end.y),box.position+Vector2.DOWN*pad])
    var bright:bool=key==1 and (_live(target) or not game.traffic)
    var tint:=AMBER if bright else LIGHT if key==0 else Color("96a1af")
    draw_colored_polygon(pts,Color("3e342bee") if _press==key else Color("101822e8"))
    pts.append(pts[0])
    draw_polyline(pts,Color(tint,.81 if bright else .54),1.25*_scale,true)
    var mark:=Vector2(box.position.x+30.*_scale,c.y)
    if icon:
        draw_texture_rect(icon,Rect2(mark-Vector2.ONE*11.*_scale,Vector2.ONE*22.*_scale),false,tint)
    else:
        draw_circle(mark,8.*_scale,tint,false,1.65*_scale,true)
        draw_circle(mark,3.*_scale,tint)
        draw_line(mark-Vector2.RIGHT*14.*_scale,mark-Vector2.RIGHT*8.*_scale,tint,1.5*_scale,true)
        draw_line(mark+Vector2.RIGHT*8.*_scale,mark+Vector2.RIGHT*14.*_scale,tint,1.5*_scale,true)
    var n:=maxi(13,roundi(20.*_scale))
    draw_string(_font,Vector2(box.position.x+48.*_scale,c.y+7.*_scale),title,HORIZONTAL_ALIGNMENT_CENTER,box.size.x-64.*_scale,n,tint)

func _draw():
    if is_instance_valid(editor):return
    _button(breakdown,"Разбор",3)
    _button(home,"В ангар",0,HOME)
    var mode:="Самолёт" if pilot_cam else "Пилот"
    if _escape and _escape.stage>0 and game.traffic:_button(pilot_view,mode,2)
    if game.traffic:_button(view,"Следующий противник" if watch else "Наблюдать за противником",1)
    else:_button(view,"Камера   /   "+mode,1)
    if pilot_cam:
        var p:=Vector2(home.position.x,home.position.y-14.*_scale)
        var span:=view.end.x-p.x
        var px:=roundi(18.*_scale)
        draw_string_outline(_font,p,_escape.STAGES[_escape.stage],HORIZONTAL_ALIGNMENT_CENTER,span,px,4,Color("001327"))
        draw_string(_font,p,_escape.STAGES[_escape.stage],HORIZONTAL_ALIGNMENT_CENTER,span,px,LIGHT)
    if watch:
        var pt:=Vector2(home.position.x,home.position.y-14.*_scale)
        var w:=view.end.x-pt.x
        var n:=roundi(18.*_scale)
        draw_string_outline(_font,pt,_subject,HORIZONTAL_ALIGNMENT_CENTER,w,n,4,Color("080b11c4"))
        draw_string(_font,pt,_subject,HORIZONTAL_ALIGNMENT_CENTER,w,n,LIGHT)
