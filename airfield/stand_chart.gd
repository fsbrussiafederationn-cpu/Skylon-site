extends Control
## A modal apron diagram. Keep the existing menu as the owner so changing
## screens always releases the input capture and any open selection.
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const INK:=Color("0f1a26")
const BLUE:=Color("93ddeb")
const GOLD:=Color("ffcc81")
const PALE:=Color("e3e7ea")
const RULE:=Color("41505f")
const BOARD:=Vector2(1030,560)
const CLOSE:=Rect2(865,18,139,56)
const STOPS:=[Vector2(920,302),Vector2(720,302),Vector2(477,302)]
var module
var pos:Vector2
var factor:float
var buttons:Array[Rect2]=[]
var pressed:=-1
var finger:=-2
var hint:="Коснись стоянки для ручного руления"
var _lock:=false

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    for p in STOPS:buttons.append(Rect2(p-Vector2(73,35),Vector2(146,70)))
    for i in 2:buttons.append(Rect2(41+i*476,407,461,73))
    buttons.append(CLOSE)
    module.g.screen.set_process_input(false)
    _lock=true
    _layout()
    resized.connect(_layout)

func _layout():
    factor=minf((size.x-50.)/BOARD.x,(size.y-30.)/BOARD.y)
    pos=(size-BOARD*factor)*.5
    queue_redraw()

func _process(_dt):
    if not module.g.plus.opened:close()

func close():
    if _lock and is_instance_valid(get_parent()):get_parent().set_process_input(true)
    _lock=false
    queue_free()

func _hit(at:Vector2)->int:
    for i in buttons.size():
        if buttons[i].has_point(at):return i
    return -1

func _input(e):
    if not _lock or is_queued_for_deletion():return
    if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
        get_viewport().set_input_as_handled()
        close()
        return
    if not (e is InputEventScreenTouch or e is InputEventMouseButton):return
    get_viewport().set_input_as_handled()
    var touch:int=e.index if e is InputEventScreenTouch else -1
    var where:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    var hit:=_hit((where-pos)/factor)
    if e.pressed:
        if finger!=-2:return
        finger=touch
        pressed=hit
    elif finger==touch:
        finger=-2
        if hit==pressed and hit>=0 and not (e is InputEventScreenTouch and e.canceled):
            if hit==5:close()
            elif module.unlocked(hit):
                module.select_stand(hit)
                close()
            else:hint="Сначала приземлись здесь в свободном полёте"
        pressed=-1
    queue_redraw()

func _txt(x:float,y:float,s:String,px:=20,c:=PALE,center:=false):
    var dx:=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5 if center else 0.
    draw_string(FONT,Vector2(x-dx,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)

func _draw():
    draw_rect(Rect2(Vector2.ZERO,size),Color("050910dd"))
    draw_set_transform(pos,0.,Vector2.ONE*factor)
    draw_rect(Rect2(Vector2.ZERO,BOARD),INK)
    draw_rect(Rect2(Vector2.ZERO,BOARD),RULE,false,2.)
    _txt(36,55,"СТОЯНКИ    /    "+module.g.Registry.NAMES[module.g.region].to_upper(),30,GOLD)
    _txt(524,54,"Север   ←",21,BLUE)
    draw_rect(CLOSE,RULE)
    _txt(CLOSE.get_center().x,54,"НАЗАД",19,PALE,true)
    draw_line(Vector2(41,104),Vector2(991,104),RULE,1.)
    draw_rect(Rect2(41,148,950,39),Color("526071"))
    draw_dashed_line(Vector2(83,168),Vector2(950,168),PALE,2.4,22.)
    _txt(50,175,"18")
    _txt(950,175,"36")
    draw_line(Vector2(121,225),Vector2(920,225),TAXI,12.)
    for i in 3:
        var p:Vector2=STOPS[i]
        var active:bool=module.stand()==i
        draw_line(p-Vector2(0,115),p,GOLD if active else TAXI,6.)
        draw_rect(buttons[i],Color("593f2c") if pressed==i or active else RULE)
        draw_rect(buttons[i],GOLD if active else BLUE,false,1.5)
        _txt(p.x,p.y+6,module.title(i),19,GOLD if active else PALE,true)
    _txt(48,308,"БАЗОВЫЙ АЭРОДРОМ",22,BLUE)
    _txt(41,390,"ГОСТЕВЫЕ АЭРОДРОМЫ",18,BLUE)
    for i in [3,4]:
        var pt:=buttons[i].get_center()
        var active:bool=module.stand()==i
        draw_rect(buttons[i],Color("593f2c") if active else RULE)
        _txt(pt.x,pt.y+7,module.title(i)+("   ·   открыта" if module.unlocked(i) else "   ·   закрыта"),21,GOLD if active else PALE,true)
    _txt(41,526,hint,20)
    draw_set_transform(Vector2.ZERO)

const TAXI:=Color("6c7684")
