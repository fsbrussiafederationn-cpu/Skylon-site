extends Control
## Causal flight report. Timeline and inspection share one selection.
signal closed

const Fleet=preload("res://fleet/catalog.gd")
const Panels=preload("res://sortie/spars.gd")
const Ledger=preload("res://sortie/black_box.gd")
const View=preload("res://sortie/inspection.gd")
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const BG:=Color("08111b")
const CARD:=Color("101c29")
const MID:=Color("1c3143")
const LINE:=Color("2a4252")
const COOL:=Color("94c5d6")
const WHITE:=Color("edf3f7")
const SILVER:=Color("a7bbc6")
const AMBER:=Color("ffbf70")
const RUST:=Color("f29775")
const INK:=Color("16212e")
const N:=5
const KIND:=["ПОПАДАНИЕ","СИСТЕМЫ","ПОВРЕЖДЕНИЕ","ЭКИПАЖ","НАЗЕМНАЯ ЦЕЛЬ","БОЙ"]
const EFFECT:=[
    "Нагрузка на крыло выросла. Возможна потеря законцовки.",
    "Нагрузка на крыло выросла. Возможна потеря законцовки.",
    "Повреждение силовой части снижает подъёмную силу.",
    "Повреждение силовой части снижает подъёмную силу.",
    "Разные углы закрылков вызывают крен при посадке.",
    "Разные углы закрылков вызывают крен при посадке.",
    "Хвост отвечает за устойчивость и отклик на тангаж.",
    "Трещины на фонаре мешают обзору из кабины.",
    "Потеря тяги снижает разгон и скороподъёмность.",
    "Разная тяга двигателей уводит самолёт в сторону.",
    "Одна из стоек может не встать на замок.",
    "Уменьшаются дальность радара и число контактов.",
    "Через пробоину уходит топливо. Запас времени падает.",
    "Приводы реагируют медленнее. Возможен отказ стоек.",
    "Повреждения связи мешают вызову ведомого и вышки.",
    "Сбой питания затрагивает радар и нашлемный прицел."]
var game
var book
var events:Array[Dictionary]=[]
var index:=-1
var start:=0
var editor
var view:=View.new()
var zones:Dictionary={}
var font:=FontVariation.new()
var bold:=FontVariation.new()
var _off:=Vector2.ZERO
var _scale:=1.
var _width:=1160.
var _split:=458.
var _head:=Rect2()
var _view:=Rect2()
var _timeline:=Rect2()
var _finger:=-20
var _down:=""
var _last:=Vector2.ZERO
var _start:=Vector2.ZERO
var _ready_to_leave:=false
var _preview:=false
var _first:=0.
var _end:=0.
var _retry_allowed:=false
var _mark:Dictionary={}
var _why:Dictionary={}
var _dragging:=false

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    font.base_font=FONT
    bold.base_font=FONT
    font.variation_opentype={0x77676874:535.,0x77647468:94.}
    bold.variation_opentype={0x77676874:760.,0x77647468:91.}
    _preview=game.live_preview
    book=game.sortie.live.logbook
    events=book.events
    var buffer=game.recorder
    _end=buffer.now
    _first=0. if buffer.ring.is_empty() else buffer.ring[0 if buffer.ring.size()<buffer.LIMIT else buffer.cursor].t
    _retry_allowed=game.phase=="end" and game.get("recovery")==null and game.sortie.live.samples.select(_end)!=null
    if events.is_empty():book.add("Конец вылета",book.BATTLE)
    add_child(view)
    resized.connect(_layout)
    _layout()
    var last:=events.size()-1
    # Open on the physical incident, not its generic result caption.
    for j in range(last,-1,-1):
        if events[j].section>=0 and events[j].category!=Ledger.RESCUE:
            last=j
            break
    select(last)
    _ready_to_leave=true

func _layout():
    if not is_inside_tree() or not game:return
    var safe:=Rect2(Vector2.ZERO,size)
    if is_instance_valid(game.hud) and game.hud._area.has_area():safe=safe.intersection(game.hud._area)
    _scale=maxf(.1,minf((safe.size.y-16.)/538.,(safe.size.x-22.)/1012.))
    _width=clampf((safe.size.x-22.)/_scale,1012.,1340.)
    _off=safe.get_center()-Vector2(_width,538.)*_scale*.5
    _split=clampf(_width*.382,386.,476.)
    _head=Rect2(_split+12.,62.,_width-_split-12.,333.)
    _view=Rect2(_head.position+Vector2(7.,32.),_head.size-Vector2(14.,106.))
    _timeline=Rect2(0.,404.,_width,54.)
    if view.is_inside_tree():view.resize_to(_view.size*_scale)
    _buttons()
    queue_redraw()

func _buttons():
    zones.clear()
    zones.close=Rect2(_width-154.,4.,154.,47.)
    zones.prev=Rect2(_split-114.,68.,51.,44.)
    zones.next=Rect2(_split-57.,68.,51.,44.)
    zones.glass=_view
    zones.track=_timeline
    if _why:zones.cause=Rect2(0.,470.,_split,62.)
    if _mark and _mark.t>=_first-.05 and _end-_first>.04:
        zones.play=Rect2(_split+12.,470.,_head.size.x*(.47 if _retry_allowed else 1.),62.)
    if _retry_allowed:zones.practice=Rect2(_head.end.x-_head.size.x*.513,470.,_head.size.x*.513,62.)
    for j in N:
        if start+j<events.size():zones["e"+str(start+j)]=Rect2(0.,119.+54.*j,_split,54.)

func select(which:int):
    index=clampi(which,0,events.size()-1)
    start=clampi(index-N/2,0,maxi(0,events.size()-N))
    _mark=events[index]
    _why=book.find(_mark.cause)
    if _mark.section<0 and _why and _mark.airframe==_why.airframe:view.show_event(_why)
    else:view.show_event(_mark)
    _buttons()
    queue_redraw()

func _font(s:String,pt:float,tone:Color,at:Vector2,width:float,strong:=false,align:=HORIZONTAL_ALIGNMENT_LEFT):
    var face:=bold if strong else font
    var px:=roundi(pt)
    if face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
        px=maxi(13,floori(px*width/face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x))
        if face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:
            while s.length()>1 and face.get_string_size(s+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width:s=s.left(-1)
            s+="…"
    draw_string(face,at,s,align,width,px,tone)

func _key(k:String,text:String,sub:String="",warm:=false):
    if not zones.has(k):return
    var r:Rect2=zones[k]
    var c:=r.get_center()
    var edge:=AMBER if warm else LINE
    var col:=AMBER if warm else MID if _down==k else CARD
    if _down==k:col=col.darkened(.17)
    var poly:=PackedVector2Array([r.position+Vector2.RIGHT*10.,Vector2(r.end.x,r.position.y),r.end-Vector2.DOWN*10.,r.end-Vector2.RIGHT*10.,Vector2(r.position.x,r.end.y),r.position+Vector2.DOWN*10.,r.position+Vector2.RIGHT*10.])
    draw_colored_polygon(poly,col)
    draw_polyline(poly,edge,1.,true)
    var pos:=Vector2(r.position.x+9.,c.y)
    _font(text,18.,INK if warm else WHITE,pos+Vector2(0.,6. if not sub else -3.),r.size.x-18.,true,HORIZONTAL_ALIGNMENT_CENTER)
    if sub:_font(sub,14.,Color("3c3431") if warm else COOL,pos+Vector2(0.,17.),r.size.x-18.,false,HORIZONTAL_ALIGNMENT_CENTER)

func _time(t:float)->String:
    var centi:=roundi(maxf(0.,t)*100.)
    return "%02d:%02d.%02d"%[centi/6000,centi/100%60,centi%100]

func _ink(e:Dictionary)->Color:
    return RUST if e.category==Ledger.LOSS else AMBER if e.category==Ledger.HIT else COOL

func _effect()->String:
    if _mark.section<0:
        if _mark.actor==-2:return "Задача пары — остановиться на одной полосе."
        return "%s   /   %s"%[_mark.who,_mark.title]
    if _mark.category==Ledger.LOSS and _mark.section<4:
        return "Тяга и подъёмная сила несимметричны. Триммера может не хватить."
    if _mark.category==Ledger.LOSS and _mark.section==6:return "Без хвостового оперения самолёт плохо держит тангаж и курс."
    if _mark.category==Ledger.BATTLE:return "После последнего попадания борт вышел из боя."
    if "элерон" in _mark.title:return "Один элерон застрял. Отклик на крен уменьшился."
    if _mark.section<EFFECT.size():return EFFECT[_mark.section]
    return _mark.title

func _list():
    draw_rect(Rect2(0.,62.,_split,333.),CARD)
    _font("СОБЫТИЯ",18.,WHITE,Vector2(19.,96.),137.,true)
    _font("%02d / %02d"%[index+1,events.size()],16.,SILVER,Vector2(158.,96.),102.)
    for n in ["prev","next"]:
        var box:Rect2=zones[n]
        var d:=1. if n=="next" else -1.
        var c:=box.get_center()
        draw_rect(box,MID if _down==n else BG)
        draw_polyline(PackedVector2Array([c+Vector2(4.,-7.)*d,c-Vector2(3.*d,0.),c+Vector2(4.,7.)*d]),WHITE,2.,true)
    draw_line(Vector2(24.,143.),Vector2(24.,146.+54.*(mini(N,events.size())-1)),LINE,1.3,true)
    for n in mini(events.size(),N):
        var i:=start+n
        var item:=events[i]
        var r:Rect2=zones["e"+str(i)]
        var y:=r.get_center().y
        if index==i:
            draw_rect(r,MID)
            draw_rect(Rect2(0.,r.position.y+2.,3.,r.size.y-4.),AMBER)
        var hue:=_ink(item)
        draw_circle(Vector2(24.,y),5. if index==i else 3.6,hue,true,-1,true)
        _font(_time(item.t),16.,AMBER if index==i else SILVER,Vector2(42.,y+6.),82.,true)
        _font(item.title,17.,WHITE if index==i else Color("c2d1db"),Vector2(135.,y+6.),r.size.x-148.,index==i)
    if events.size()<N:
        _font("События записываются в полёте",15.,SILVER,Vector2(19.,376.),_split-36.)

func _study():
    draw_rect(_head,CARD)
    var x:=_head.position.x+17.
    var width:=_head.size.x-34.
    for i in range(1,8):
        var px:float=_head.position.x+_head.size.x*i/8.
        draw_line(Vector2(px,_view.position.y+11.),Vector2(px,_view.end.y-7.),Color(LINE,.22),1.)
    for i in range(1,5):
        var y:float=_view.position.y+_view.size.y*i/5.
        draw_line(Vector2(x,y),Vector2(x+width,y),Color(LINE,.22),1.)
    _font("РЕНТГЕН   /   "+Fleet.NAMES[_mark.airframe],18.,COOL,Vector2(x,91.),240.,true)
    _font(_mark.who,17.,WHITE,Vector2(x+244.,91.),width-244.,true,HORIZONTAL_ALIGNMENT_RIGHT)
    draw_texture_rect(view.get_texture(),_view,false)
    var at:Vector2=_view.position+view.spot()*_view.size
    if view.highlight>=0 and _view.has_point(at):
        draw_circle(at,10.,Color(AMBER,.20),true,-1,true)
        draw_arc(at,10.,0.,TAU,32,AMBER,1.9,true)
        draw_circle(at,2.4,WHITE,true,-1,true)
    _font("ПОВЕРНИ ПАЛЬЦЕМ",13.,SILVER,Vector2(x,312.),160.)
    _font("%d км/ч    /    %d м"%[_mark.speed,_mark.height],16.,WHITE,Vector2(x+180.,312.),width-180.,true,HORIZONTAL_ALIGNMENT_RIGHT)
    draw_line(Vector2(x,323.),Vector2(x+width,323.),LINE,1.)
    var subject:String=Panels.LABELS[view.highlight] if view.highlight>=0 else KIND[_mark.category]
    _font(subject.to_upper(),18.,AMBER,Vector2(x,350.),width,true)
    _font(_effect(),16.,WHITE,Vector2(x,377.),width)

func _plot():
    var x:=18.
    var y:=_timeline.get_center().y+1.
    var span:=_width-228.
    draw_rect(_timeline,CARD)
    draw_line(Vector2(x,y),Vector2(x+span,y),LINE,2.)
    for item in events:
        var where:float=x+span*item.t/maxf(.001,_end)
        var u:=Vector2(where,y)
        var selected:bool=item.id==_mark.id
        draw_line(u-Vector2(0.,15. if selected else 6.),u+Vector2(0.,15. if selected else 6.),WHITE if selected else _ink(item),3. if selected else 2.)
    var detail:String="  /  %+.1f G"%_mark.load if _mark.actor==-1 else "  /  "+KIND[_mark.category]
    _font(_time(_mark.t)+detail,17.,WHITE,Vector2(x+span+12.,y+5.),176.,true,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw():
    if is_instance_valid(editor) or not _mark:return
    draw_rect(Rect2(Vector2.ZERO,size),BG)
    draw_set_transform(_off,0.,Vector2.ONE*_scale)
    _font("ЧЁРНЫЙ ЯЩИК",27.,WHITE,Vector2(0.,37.),244.,true)
    _font("РАЗБОР ВЫЛЕТА    /    "+_time(_end),17.,COOL,Vector2(264.,34.),380.)
    _key("close","НАЗАД")
    _list()
    _study()
    _plot()
    if _why:_key("cause","К ПРИЧИНЕ    /    "+_time(_why.t),_why.title)
    else:
        _font("НАЧАЛО ЦЕПОЧКИ",16.,COOL,Vector2(10.,497.),_split-18.,true)
        _font("Выбери другое событие на шкале",15.,SILVER,Vector2(10.,519.),_split-18.)
    if zones.has("play"):_key("play","ПОВТОР    0,5×","С выбранного события")
    else:_font("За пределами записи",16.,SILVER,Vector2(_split+25.,505.),236.)
    _key("practice","ВТОРАЯ ПОПЫТКА","Тренировка без наград",true)
    draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)

func _pick(p:Vector2)->String:
    for key in zones:
        if zones[key].has_point(p):return key
    return ""

func _from_track(p:Vector2):
    var t:=clampf((p.x-18.)/(_width-228.),0.,1.)*_end
    var best:=INF
    var selected:=index
    for i in events.size():
        var delta:float=absf(events[i].t-t)
        if delta<best:
            selected=i
            best=delta
    if selected!=index:select(selected)

func back():
    if is_instance_valid(editor):
        editor.back()
        return
    if is_queued_for_deletion():return
    queue_free()
    closed.emit()

func _resume():
    editor=null
    if not _preview:game.activate_preview(false)
    queue_redraw()

func _action(k:String):
    if not _ready_to_leave:return
    if k=="close":back()
    elif k=="prev":select(index-1)
    elif k=="next":select(index+1)
    elif k=="cause" and _why:select(events.find(_why))
    elif k=="practice" and _retry_allowed:
        if game.sortie.live.samples.start(game):_ready_to_leave=false
    elif k=="play" and zones.has("play"):
        if not _preview:game.activate_preview(true)
        editor=load("res://flight/replay.gd").new()
        editor.game=game
        editor.closed.connect(_resume)
        add_child(editor)
        editor.event_view(_mark.t,0 if _mark.actor==-2 else _mark.actor)
        queue_redraw()
    elif k.begins_with("e"):select(int(k.substr(1)))

func _input(e):
    if not _ready_to_leave or not visible or is_instance_valid(editor):return
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_ESCAPE:back()
        elif e.keycode==KEY_LEFT:select(index-1)
        elif e.keycode==KEY_RIGHT:select(index+1)
        elif e.keycode==KEY_SPACE:_action("play")
        else:return
        get_viewport().set_input_as_handled()
        return
    var click:bool=e is InputEventScreenTouch or e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT
    if not click and not (e is InputEventScreenDrag or e is InputEventMouseMotion):return
    var id:int=e.index if e is InputEventScreenTouch or e is InputEventScreenDrag else -1
    var pos:Vector2=(get_global_transform_with_canvas().affine_inverse()*e.position-_off)/_scale
    if click and e.pressed and _finger==-20:
        _finger=id
        _last=pos
        _start=pos
        _down=_pick(pos)
        _dragging=false
    if _finger!=id:return
    get_viewport().set_input_as_handled()
    if not click:
        if _down=="glass":view.slide(pos-_last)
        if _down=="track":_from_track(pos)
        if _start.distance_to(pos)>17.:_dragging=true
        _last=pos
    if click and not e.pressed:
        var command:=_down
        _finger=-20
        _down=""
        if not e.canceled:
            if command=="track":_from_track(pos)
            elif not _dragging and _pick(pos)==command:_action(command)
    queue_redraw()
