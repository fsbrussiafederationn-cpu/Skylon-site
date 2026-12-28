extends Control
## Free survey controls, kept out of the reusable map scene.
@onready var cam = $"../../Camera"
var mobile := DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()
var move_id := -1
var look_id := -1
var lift_id := -1
var center := Vector2.ZERO
var hint_time := 6.0
var ink := Color(.95,.98,1.,.94)
var back := Color(.025,.069,.113,.67)
var rim := Color(.75,.87,1.,.53)
const RADIUS := 65.

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
        clear_touches()

func clear_touches() -> void:
    move_id=-1
    look_id=-1
    lift_id=-1
    cam.joystick=Vector2.ZERO
    cam.climb=0.
    queue_redraw()

func button(i: int) -> Vector2:
    return [Vector2(size.x-86.,size.y-92.),Vector2(size.x-86.,size.y-180.),Vector2(size.x-86.,68.),Vector2(size.x-176.,68.)][i]

func _input(e: InputEvent) -> void:
    if not get_parent().visible:return
    if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_H:
        hint_time = 0. if hint_time>0 else 8.
        queue_redraw()
    if e is InputEventScreenTouch:
        mobile=true
        var p: Vector2 = e.position
        if not e.pressed or e.canceled:
            if move_id==e.index:
                move_id=-1
                cam.joystick=Vector2.ZERO
            if look_id==e.index:look_id=-1
            if lift_id==e.index:
                lift_id=-1
                cam.climb=0.
        elif p.distance_to(button(2))<43:
            cam.preset(cam.slot+1)
        elif p.distance_to(button(3))<43:
            cam.boost=not cam.boost
        elif p.distance_to(button(0))<43 or p.distance_to(button(1))<43:
            lift_id=e.index
            cam.climb=1.0 if p.distance_to(button(1))<43 else -1.0
        elif p.x<size.x*.4 and move_id==-1:
            move_id=e.index
            center=p
        elif look_id==-1:look_id=e.index
        queue_redraw()
    if e is InputEventScreenDrag:
        if move_id==e.index:
            cam.joystick=((e.position-center)/RADIUS).limit_length()
            queue_redraw()
        if look_id==e.index:cam.turn(e.relative)

func _process(delta: float) -> void:
    if hint_time>0:
        hint_time-=delta
        if hint_time<=0:queue_redraw()

func _ring(c: Vector2,r: float,on: bool=false) -> void:
    draw_circle(c,r,Color(.11,.38,.54,.88) if on else back,true,-1,true)
    draw_arc(c,r,0.,TAU,64,rim,1.5,true)

func _draw() -> void:
    if mobile:
        var anchor := center if move_id>=0 else Vector2(130.,size.y-124.)
        _ring(anchor,RADIUS)
        draw_circle(anchor+cam.joystick*RADIUS,26.,Color(1.,1.,1.,.62),true,-1,true)
        for i in [0,1]:
            var a := button(i)
            var k := 1. if i==0 else -1.
            _ring(a,36.,cam.climb*k<0.)
            draw_polyline(PackedVector2Array([a+Vector2(-13,-6*k),a+Vector2(0,7*k),a+Vector2(13,-6*k)]),ink,3.,true)
        var v := button(2)
        _ring(v,36.)
        draw_rect(Rect2(v-Vector2(15,9),Vector2(30,21)),ink,false,2.,true)
        draw_line(v+Vector2(-6,-13),v+Vector2(6,-13),ink,3.,true)
        draw_arc(v+Vector2(0,1),6,0,TAU,32,ink,2.,true)
        var b := button(3)
        _ring(b,36.,cam.boost)
        for off in [-6,6]:
            var t := b+Vector2(off,0)
            draw_polyline(PackedVector2Array([t+Vector2(-5,-10),t+Vector2(4,0),t+Vector2(-5,10)]),ink,3.,true)
    if hint_time<=0:return
    var line := "WASD   Полёт     •     Q / E   Высота     •     Мышь с зажатием   Обзор     •     1 – 5   Ракурс     •     Shift   Быстрее"
    if mobile:line="Слева — полёт      •      Справа — обзор      •      Камера — смена ракурса"
    var font := ThemeDB.fallback_font
    var fs := 17
    var w := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
    var style := StyleBoxFlat.new()
    style.bg_color=back
    style.set_corner_radius_all(14)
    draw_style_box(style,Rect2((size.x-w)*.5-22,size.y-74,w+44,46))
    draw_string(font,Vector2((size.x-w)*.5,size.y-45),line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,ink)
