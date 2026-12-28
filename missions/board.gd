extends Control
## Sortie selector. A draft stays local until a card is confirmed.
signal closed
const C:=preload("res://missions/catalog.gd")
const G:=preload("res://flight/graphics.gd")
const FONT:=preload("res://fonts/Onest.ttf")
const IMAGE:=preload("res://lobby/plate.png")
const AMBER:=Color("ffcc83")
const PALE:=Color("c0cee1")
const CYAN:=Color("8de2ef")
const PAPER:=Color("f4f7fb")
const ICONS:=[preload("res://lobby/icons/radio.svg"),preload("res://lobby/icons/compass.svg"),preload("res://lobby/icons/badge-check.svg"),preload("res://lobby/icons/users-round.svg"),preload("res://lobby/icons/gauge.svg"),preload("res://lobby/icons/plane.svg"),preload("res://lobby/icons/orbit.svg")]
var game
var selected:=0
var section:=0
var page:=0
var keys:Dictionary={}
var _pointer:=-50
var _key:=""
var _at:=Vector2.ZERO
var _font:=FontVariation.new()
var _heavy:=FontVariation.new()
var _day:=0

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    _font.base_font=FONT
    _font.variation_opentype={0x77676874:540.}
    _heavy.base_font=FONT
    _heavy.variation_opentype={0x77676874:710.}
    _day=C.day()
    var start:=0
    while start<9 and C.best(game.campaign,start)>0.:start+=1
    _select(game.mission if game.mission>=0 else start)
    resized.connect(queue_redraw)

func back():
    if is_queued_for_deletion():return
    queue_free()
    closed.emit()

func _desk():
    return game.up.get("story") if game.get("up")!=null else null

func _pinned()->Array:
    var desk=_desk()
    return desk.prefs.get("favorites",[]) if desk else []

func _order(category:int)->Array:
    var fav:=_pinned()
    var first:Array=[]
    var rest:Array=[]
    for i in range(C.OFFSETS[category],C.OFFSETS[category+1]):
        if i in fav:first.append(i)
        else:rest.append(i)
    return first+rest

func _shift(n:int):
    var listing:=_order(section)
    var pos:=listing.find(selected)+n
    if pos>=0 and pos<listing.size():_select(listing[pos])
    elif pos<0 and section>0:_select(_order(section-1)[-1])
    elif pos>=listing.size() and section<C.SECTIONS.size()-1:_select(_order(section+1)[0])

func _select(id:int):
    selected=clampi(id,0,C.MISSIONS.size()-1)
    section=C.group(selected)
    page=int(_order(section).find(selected)/5.)
    queue_redraw()

func _choose():
    if not C.unlocked(game.campaign,selected):return
    game.mission=selected
    game.free_flight=true
    game.range_mode=false
    game.slalom=false
    game.practice_start=0
    game.contract=-1
    game.region=C.MISSIONS[selected][2]
    game.weather=C.MISSIONS[selected][3]
    game.save_state()
    back()

func _pages()->int:
    return ceili((C.OFFSETS[section+1]-C.OFFSETS[section])/5.)

func _action(key:String):
    if is_queued_for_deletion():return
    game.sound.cue("click")
    if key.begins_with("pick"):_select(key.trim_prefix("pick").to_int())
    elif key.begins_with("tab"):_select(_order(key.right(1).to_int())[0])
    elif key=="prev" or key=="next":
        var n:=posmod(page+(1 if key=="next" else -1),_pages())
        _select(_order(section)[n*5])
    elif key=="pin" and _desk():
        var fav:=_pinned().duplicate()
        if selected in fav:fav.erase(selected)
        else:fav.append(selected)
        _desk().prefs.favorites=fav
        game.save_state()
        _select(selected)
    elif key=="desk" and _desk():
        var desk=_desk()
        desk._new=false
        desk._filter=""
        desk._selected=maxi(0,desk._visible().find(selected))
        game.plus.active="story"
        game.plus.index=2
        back()
        game.plus.present()
    elif key=="select":_choose()
    elif key=="daily":_select(C.daily(C.day()))
    elif key=="exit":back()

func _hit(p:Vector2)->String:
    for key in keys:
        if keys[key].has_point(p):return key
    return ""

func _input(e):
    if is_queued_for_deletion():return
    if e is InputEventKey and e.pressed:
        match e.keycode:
            KEY_ESCAPE:back()
            KEY_UP:_shift(-1)
            KEY_DOWN:_shift(1)
            KEY_LEFT:_select(_order(posmod(section-1,7))[0])
            KEY_RIGHT:_select(_order(posmod(section+1,7))[0])
            KEY_ENTER,KEY_KP_ENTER:_choose()
        get_viewport().set_input_as_handled()
        return
    var mouse:bool=e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT
    if not mouse and not e is InputEventScreenTouch:return
    var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
    p-=size*.5-Vector2(552,320)
    var id:int=-1 if mouse else e.index
    if e.pressed and _pointer==-50:
        _key=_hit(p)
        _pointer=id
        _at=p
    elif id==_pointer and not e.pressed:
        _pointer=-50
        if not mouse and e.canceled:return
        var delta:=p-_at
        if absf(delta.x)>90 and absf(delta.y)<45 and _pages()>1:
            _action("prev" if delta.x>0 else "next")
        elif delta.length()<55. and _key!="" and _hit(p)==_key:
            _action(_key)
        _key=""
    queue_redraw()
    get_viewport().set_input_as_handled()

func _notification(what):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        _pointer=-50
        _key=""
        queue_redraw()

func _box(r:Rect2,key:String="",hot:=false):
    var a:=r.position
    var b:=r.end
    if key!="":keys[key]=r
    var points:=PackedVector2Array([a+Vector2(12,0),Vector2(b.x,a.y),b-Vector2(0,12),b-Vector2(12,0),Vector2(a.x,b.y),a+Vector2(0,12)])
    var top:=Color("303948d8") if key!="" else Color("1e2c3adc")
    var bot:=Color("0c1421ec")
    var rim:=Color("64758b8e")
    if hot:
        top=Color("534331ed")
        bot=Color("261b13eb")
        rim=AMBER
    if key!="" and _key==key:
        top=top.lightened(.17)
        rim=PAPER
    draw_polygon(points,PackedColorArray([top,top,bot,bot,bot,top]))
    points.append(points[0])
    draw_polyline(points,rim,1.3,true)

func _text(x:float,y:float,s:String,pt:int=19,color:=PAPER,w:float=0.,align:=HORIZONTAL_ALIGNMENT_LEFT,heavy:=false):
    var f:=_heavy if heavy else _font
    if w>0.:
        while pt>12 and f.get_string_size(s,0,-1.,pt).x>w:pt-=1
    draw_string(f,Vector2(x,y),s,align,w if w>0. else -1,pt,color)

func _body(s:String):
    var row:=""
    var y:=301.
    for word in s.split(" "):
        var trial:=row+" "+word if row!="" else word
        if _font.get_string_size(trial,0,-1,20).x>573.:
            _text(455,y,row,20)
            y+=26.
            row=word
        else:row=trial
    _text(455,y,row,20)

func _draw():
    var dims:=Vector2(1280,720)*maxf(size.x/1280.,size.y/720.)
    draw_texture_rect(IMAGE,Rect2((size-dims)*.5,dims),false)
    draw_rect(Rect2(Vector2.ZERO,size),Color("070d18e8"))
    draw_set_transform(size*.5-Vector2(552,320))
    _day=C.day()
    keys.clear()
    var c:Dictionary=game.campaign
    var total:=0
    for i in C.MISSIONS.size():
        if C.best(c,i)>0:total+=1
    _text(24,41,"ЛЁТНЫЕ ЗАДАНИЯ",30,AMBER,276,0,true)
    _text(463,38,"ВЫПОЛНЕНО     %02d / 50"%total,16,PALE)
    draw_rect(Rect2(665,28,219,6),Color("343f4f"))
    draw_rect(Rect2(665,28,total*4.38,6),AMBER)
    if _desk():
        _box(Rect2(316,0,138,55),"desk")
        _text(316,35,"ПОИСК   ›",18,CYAN,138,1,true)
    _box(Rect2(928,0,152,55),"exit")
    _text(928,35,"‹   НАЗАД",19,PAPER,152,1,true)
    for i in 7:
        var x:=24.+i*152
        _box(Rect2(x,74,144,54),"tab"+str(i),section==i)
        _text(x,108,C.SECTIONS[i],19,AMBER if section==i else PALE,144,1,true)
    var order:=_order(section)
    var pinned:=_pinned()
    for n in 5:
        if page*5+n>=order.size():break
        var id:int=order[page*5+n]
        var y:=151.+n*73.
        _box(Rect2(24,y,379,64),"pick"+str(id),id==selected)
        if id in pinned:draw_rect(Rect2(29,y+11,3,41),AMBER)
        var open:=C.unlocked(c,id)
        _text(42,y+39,"%02d"%(id+1),17,AMBER if id==selected else PALE)
        _text(86,y+40,C.title(id),20,PAPER if open else Color("8c97ab"),255,0,id==selected)
        if C.best(c,id)>0.:
            draw_texture_rect(preload("res://lobby/icons/check.svg"),Rect2(355,y+20,24,24),false,CYAN)
        elif not open:
            draw_arc(Vector2(368,y+29),7.,PI,TAU,8,PALE,2.,true)
            draw_rect(Rect2(358,y+29,20,13),PALE,false,2.)
    if _pages()>1:
        _box(Rect2(24,521,89,50),"prev")
        _box(Rect2(314,521,89,50),"next")
        _text(24,555,"‹",30,PAPER,89,1)
        _text(314,555,"›",30,PAPER,89,1)
        _text(116,553,"Страница %d / %d"%[page+1,_pages()],18,PALE,194,1)
    _box(Rect2(427,151,653,420))
    var card:Array=C.MISSIONS[selected]
    draw_texture_rect(ICONS[section],Rect2(455,177,38,38),false,AMBER)
    _text(512,206,card[0],28,PAPER,396,0,true)
    if _desk():
        _box(Rect2(922,168,132,52),"pin",selected in pinned)
        _text(922,201,"Открепить" if selected in pinned else "Закрепить",18,AMBER,132,1,true)
    _text(455,250,"%s   /   %s    •    %s    •    Этапов  %d"%[C.REGIONS[card[2]],C.WEATHER[card[3]],C.STARTS[card[4]],card[7].size()],18,CYAN,585)
    draw_line(Vector2(455,267),Vector2(1050,267),Color("52678091"))
    _body(card[1])
    var best_time:=C.best(c,selected)
    if best_time>0.:
        var craft:int=clampi(c.get("plane"+str(selected),0),0,2)
        _text(455,416,"Лучшее время    %s   /   %s    •    Побед   %d"%[G.format_time(best_time),game.NAMES[craft],c.get("wins"+str(selected),0)],18,PALE,576)
    else:
        _text(455,416,"Сначала пройди главу «"+C.title(selected-1)+"»" if not C.unlocked(c,selected) else "Первое прохождение   /   полная награда",18,PALE,580)
    draw_line(Vector2(455,438),Vector2(1050,438),Color("52678091"))
    var prize:=C.reward(c,selected,_day)
    _text(455,475,"НАГРАДА ЗА ВЫЛЕТ",15,PALE)
    _text(455,517,"%d XP     +%d G"%[prize.x,prize.y],25,AMBER,270,0,true)
    var open:=C.unlocked(c,selected)
    _box(Rect2(760,465,286,69),"select" if open else "",open)
    _text(760,507,"ВЫБРАТЬ   ›" if open else "ЗАКРЫТО",23,AMBER if open else PALE,286,1,true)
    var daily:=C.daily(_day)
    _box(Rect2(24,590,641,50),"daily")
    var paid:bool=c.get("today",-1)==_day
    _text(41,622,"Сегодня   /   "+C.title(daily),18,CYAN,442)
    _text(490,622,"Выполнено" if paid else "+80 G   ›",18,PALE if paid else AMBER,149,2,true)
    var nr:=C.weekly_total(c,_day)
    _text(696,622,"За неделю   %d / 4    •    "%mini(4,nr)+("Получено 200 G" if nr>=4 else "Бонус 200 G"),18,PALE,380,2)
    draw_set_transform(Vector2.ZERO)
