extends "res://flight/hud.gd"
## Draw the real controls and use their real hitboxes, without sending
## inputs to the aircraft. Only Save commits the working copy.
signal closed

const CONTROL_NAMES:={"cycle":"Выбор цели","manual":"Режим ручки","watch":"Следить","pulse":"Пулемёт","status":"Состояние","stick":"Джойстик","left":"Влево","right":"Вправо","throttle":"Тяга","brake":"Тормоз","flare":"Ловушки","tag":"Пуск","gear":"Шасси","flap":"Закрылки","pause":"Пауза","camera":"Камера","chart":"Карта","acro":"Пилотаж","skip":"Пропустить"}
const TOOLS:={"flight":"Полёт","taxi":"Руление","mirror":"Для левши","reset":"Сброс","cancel":"Отмена","save":"Сохранить"}
const BLUE:=Color("8bd8ef")
const FAIL:=Color("ff836a")
const NONE:=-99
var _pointer:=NONE
var _dragging:=""
var _offset:=Vector2.ZERO
var _target:=Rect2()
var _possible:=true
var _draft:Dictionary={}
var _tools:Dictionary={}
var _taxi:=false
var _tip:=""
var _tip_time:=0.

func _label(key:String)->String:
    if game.has_method("vehicle_id") and game.vehicle_id() in [3,4]:
        return {"tag":"Ракеты","gear":"Набор","flap":"Снижение","acro":"Висение","throttle":"Шаг","brake":"Стоп"}.get(key,CONTROL_NAMES[key])
    return CONTROL_NAMES[key]

func _ready():
    _draft=game.layout.duplicate()
    super()
    mouse_filter=Control.MOUSE_FILTER_STOP

func _layout():
    _abort()
    _build_defaults()
    # This strip occupies space normally reserved for cockpit instruments.
    var a:=_area.position
    var w:=minf(_area.size.x-302.*_unit,1200.)
    var x:=a.x+w
    var shrink:=minf(1.,(w-157.*_unit-56.)/762.)
    _tools.clear()
    for pair in [["save",166.],["cancel",126.],["reset",100.],["mirror",150.],["taxi",116.],["flight",104.]]:
        x-=pair[1]*shrink
        _tools[pair[0]]=Rect2(x,a.y,pair[1]*shrink,48.)
        x-=8. if pair[0]!="mirror" else 24.
    _reserved[0]=_reserved[0].merge(_tools.flight).merge(_tools.save)
    _apply_layout(_draft)
    queue_redraw()

func _is_active(key:String) -> bool:
    if key=="pause":return true
    return (key=="skip")==_taxi

func _left_handed():
    for key in ["throttle","tag","flare","brake","stick","left","right","status","pulse"]:
        if not _defaults.has(key):continue
        var source:String="left" if key=="right" else ("right" if key=="left" else key)
        var r:Rect2=_defaults[source]
        r.position.x=_area.end.x-(r.end.x-_area.position.x)
        _draft[key]=_normal(key,r)
    # Leave the centre keys in their original positions.
    for key in ["flap","gear"]:_draft.erase(key)
    _apply_layout(_draft)
    _flash("Джойстик справа, тяга слева")

func _tool(key:String):
    match key:
        "save":
            game.layout=_draft.duplicate()
            game.save_state()
            if is_instance_valid(game.hud):game.hud._layout()
            _close()
        "cancel":back()
        "reset":
            _draft.clear()
            _apply_layout(_draft)
            _flash("Стандартная раскладка")
        "mirror":
            _taxi=false
            _left_handed()
        "flight","taxi":
            _taxi=key=="taxi"
            _tip_time=0.
    queue_redraw()

func _close():
    if is_queued_for_deletion():return
    queue_free()
    closed.emit()

func back():
    _close()

func _abort():
    _pointer=NONE
    _dragging=""
    _possible=true
    queue_redraw()

func _notification(what:int):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        _abort()

func _flash(s:String):
    _tip=s
    _tip_time=1.65

func _process(dt):
    if _tip_time>0.:
        _tip_time-=dt
        if _tip_time<=0.:queue_redraw()

func _locate(p:Vector2) -> String:
    for key in _tools:
        if _tools[key].has_point(p):return key
    for key in _buttons:
        if _is_active(key) and _buttons[key].has_point(p):return key
    return ""

func _move_to(p:Vector2):
    if not _buttons.has(_dragging):return
    _target=_fit(Rect2((p-_offset).snapped(Vector2.ONE*4.),_buttons[_dragging].size))
    _possible=_valid(_dragging,_target)
    queue_redraw()

func _input(e:InputEvent):
    if is_queued_for_deletion() or not is_visible_in_tree():return
    get_viewport().set_input_as_handled()
    if e is InputEventKey:
        if e.pressed and not e.echo:
            if e.keycode==KEY_ESCAPE:back()
            elif e.keycode==KEY_ENTER and _pointer==NONE:_tool("save")
        return
    var begin:=false
    var stop:=false
    var index:=-1
    if e is InputEventScreenTouch:
        index=e.index
        if e.canceled:
            if index==_pointer:_abort()
            return
        begin=e.pressed
        stop=not begin
    elif e is InputEventScreenDrag:
        index=e.index
    elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
        begin=e.pressed
        stop=not begin
    elif not e is InputEventMouseMotion:return
    var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    if begin and _pointer==NONE:
        _dragging=_locate(p)
        if _dragging.is_empty():return
        _pointer=index
        if _buttons.has(_dragging):
            _offset=p-_buttons[_dragging].position
            _target=_buttons[_dragging]
            _possible=true
        queue_redraw()
    elif index==_pointer:
        _move_to(p)
        if stop:
            var key:=_dragging
            if _buttons.has(key):
                if _possible:
                    if _target.position.distance_to(_buttons[key].position)>3.:
                        _draft[key]=_normal(key,_target)
                        _apply_layout(_draft)
                else:_flash("Место занято. Выбери свободный участок")
            _abort()
            if _tools.has(key) and _locate(p)==key:_tool(key)

func _draw():
    if _tools.is_empty():return
    var a:=_area.position
    var b:=_area.end
    var center:=_area.get_center()
    # Opaque backing keeps the menu and the pause screen out of the editor.
    var bottom:=Color("0c1420")
    var top:=Color("1a2939")
    draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),PackedColorArray([top,top,bottom,bottom]))
    for j in range(0,int(_area.size.x),40):
        draw_line(Vector2(a.x+j,a.y+66),Vector2(a.x+j,b.y),Color("89a6c413"),1.)
    for j in range(0,int(_area.size.y)-66,40):
        draw_line(Vector2(a.x,a.y+66+j),Vector2(b.x,a.y+66+j),Color("89a6c413"),1.)
    draw_rect(_area.grow(5.),Color("a7c7d52c"),false,1.3)
    for i in range(1,_reserved.size()):
        if i==3:continue
        var r:Rect2=_reserved[i].grow(-1)
        draw_rect(r,Color("07152269"))
        draw_rect(r,Color("8da5b424"),false,1.2)
    draw_texture_rect(plot.DIAL,_reserved[3],false,Color(1.,1.,1.,.66))
    _text("РАДАР",_reserved[3].get_center(),16,DIM)
    _text("КМ/Ч",_speed_center,16,DIM)
    _text("М",_height_center,16,DIM)
    _text("БОЕЗАПАС",_ammo_rect.get_center(),16,DIM)
    _text("УВЕДОМЛЕНИЯ",_reserved[4].get_center(),16,Color("7891a9"))
    _icon("camera",center+Vector2(0,-14),30,Color("7891a9"))
    _text("ОБЗОР",center+Vector2(0,20),16,Color("7891a9"))
    var prompt:="Перетащи кнопку в свободную область"
    var tint:=DIM
    if _tip_time>0.:prompt=_tip
    if _buttons.has(_dragging):
        prompt=_label(_dragging)+"   /   "+("Отпусти для установки" if _possible else "Место занято")
        tint=BLUE if _possible else FAIL
    _text(prompt,_reserved[1].get_center(),18,tint)
    _text("Серые зоны заняты интерфейсом",_reserved[2].get_center(),16,Color("94aabb"))
    var title_space:float=_tools.flight.position.x-a.x-12.
    if title_space>360.:
        _text("УПРАВЛЕНИЕ",Vector2(a.x+title_space*.5+71.*_unit,a.y+28),21,GOLD)
    for key in _tools:
        var r:Rect2=_tools[key]
        var active:bool=key=="save" or _dragging==key or key==("taxi" if _taxi else "flight")
        _plate(r,GOLD if active else EDGE,active)
        _text(TOOLS[key],r.get_center(),19,GOLD if active else WHITE)
    _key("pause")
    if _taxi:_skip()
    else:
        _key("camera")
        _joystick()
        _throttle(.72)
        _mechanisms(true)
        if _buttons.has("status"):
            game.condition.model(game.kind)
            _airframe(true)
        if _buttons.has("pulse"):_pulse_key(true)
        _game_tokens(true)
        _ability("flare","ЛОВУШКИ",0.,true)
    # Gold corner ticks distinguish draggable surfaces from fixed readouts.
    for key in _buttons:
        if not _is_active(key):continue
        var pos:Vector2=_buttons[key].position+Vector2(2,2)
        draw_polyline(PackedVector2Array([pos+Vector2(0,9),pos,pos+Vector2(9,0)]),GOLD,2.)
    if _buttons.has(_dragging):
        if not _possible:
            for other in _buttons:
                if other==_dragging or not _is_active(other):continue
                var collision:=_target.grow(PADDING).intersection(_buttons[other])
                if collision.has_area():
                    draw_rect(_buttons[other],FAIL,false,2.4)
                    draw_rect(collision,Color(FAIL,.65))
        var old:Rect2=_buttons[_dragging]
        draw_rect(old.grow(1.),Color("83cce864"),false,1.5)
        draw_line(old.get_center(),_target.get_center(),Color(tint,.6),1.6,true)
        draw_rect(_target,Color(tint,.19))
        draw_rect(_target,tint,false,2.4)
        if _dragging=="stick":
            draw_circle(_target.get_center(),_target.size.x*.47,tint,false,2.,true)
        _text(_label(_dragging),_target.get_center(),17,tint)
