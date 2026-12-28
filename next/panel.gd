extends RefCounted
## Shared flight tablet. Uses the same hit registry and safe-area coordinates
## as the hangar, so there is only one foreground screen consuming input.
const TITLES:={"aero":"Пилотаж","world":"Аэродромы","pilot":"Пилот и борт","races":"Чемпионат","story":"Экспедиции","sonic":"Атмосфера","mobile":"Управление"}
const ICONS:=["plane","compass","badge-check","trophy","calendar-days","radio","settings"]
const STEEL:=Color("8abdd0")
const RULE:=Color("49576785")
var g
var active:=""
var index:=0
var opened:=false
var note:=""
var _last:=""
var _until:=0
var _catalog:Dictionary={}
var _dialog:ConfirmationDialog
var _event:Dictionary={}
var _topics:Array=[]
var _sheet:Array=[]
var _row_start:=0

func init(game,stored:Dictionary):
    g=game
    for key in TITLES:
        var path:String="res://next/"+key+".gd"
        if not ResourceLoader.exists(path):continue
        var script=load(path)
        if not script or not script.can_instantiate():
            push_error("Нельзя подключить "+path)
            continue
        var m=script.new()
        m.g=g
        if not stored.get(key) is Dictionary:stored[key]={}
        m.prefs=stored[key]
        g.up[key]=m
        for hook in ["ready","start","before","step","view","ui","end","stop","draw","action","suspend","abort"]:
            if m.has_method(hook):
                if not _event.has(hook):_event[hook]=[]
                _event[hook].append(Callable(m,hook))

func emit(hook:String,arg=null):
    if not _event.has(hook):return
    for cb in _event[hook]:
        if arg==null:cb.call()
        else:cb.call(arg)

func present():
    if g.paused or g.phase=="menu":
        _last=g.screen.panel
        g.screen.panel="plus"
        opened=true
        note=""
        if not g.up.has(active):active=g.up.keys().front()
        refresh()

func close_panel():
    if not opened:return
    opened=false
    if is_instance_valid(_dialog):_dialog.queue_free()
    if is_instance_valid(g.screen):
        g.screen.panel=_last
        g.screen._paint_requested=true
        g.screen.queue_redraw()

func refresh():
    if not opened or not is_instance_valid(g.screen):return
    var m=g.up[active]
    _catalog=m.pages() if m.has_method("pages") else {}
    _topics=_catalog.keys()
    index=clampi(index,0,maxi(0,_topics.size()-1))
    _sheet=_catalog[_topics[index]] if _topics else []
    _row_start=clampi(_row_start,0,7*maxi(0,ceili(_sheet.size()/7.)-1))
    g.screen._paint_requested=true
    g.screen.queue_redraw()

func tick():
    if opened and note!="" and Time.get_ticks_msec()>_until:
        note=""
        refresh()

func message(text:String):
    note=text
    _until=Time.get_ticks_msec()+3800
    if is_instance_valid(g.screen):g.screen.queue_redraw()

func ask(title:String,initial:String,callback:Callable):
    if is_instance_valid(_dialog):_dialog.queue_free()
    var d:=ConfirmationDialog.new()
    _dialog=d
    d.title=title
    d.ok_button_text="Готово"
    d.cancel_button_text="Назад"
    var edit:=LineEdit.new()
    edit.text=initial
    edit.max_length=60
    edit.add_theme_font_override("font",preload("res://fonts/Onest.ttf"))
    edit.add_theme_font_size_override("font_size",25)
    edit.custom_minimum_size=Vector2(490,64)
    edit.clear_button_enabled=true
    d.add_child(edit)
    g.add_child(d)
    var finish:=func():
        if not is_instance_valid(d) or d.is_queued_for_deletion():return
        d.queue_free()
        callback.call(edit.text.strip_edges())
        g.save_state()
        refresh()
    d.confirmed.connect(finish)
    edit.text_submitted.connect(func(_value):finish.call())
    d.canceled.connect(d.queue_free)
    d.popup_centered(Vector2i(530,165))
    edit.grab_focus()
    edit.select_all()

func _fit(s,x,y,t:String,width:float,pt:int,tint:Color,right:=false):
    var font:Font=s._font(620)
    while pt>15 and font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>width:pt-=1
    s.txt(x,y,t,pt,tint,620,false,width,HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT)

func draw(s):
    var x:float=s.cx-557.
    var y:float=s.cy-317.
    s.plate(Rect2(x,y,1114,634),"",false,true)
    s.draw_rect(Rect2(x+23,y+23,4,34),s.GOLD)
    s.txt(x+42,y+48,"ВЫЛЕТЫ  +",26,s.WHITE,780,true)
    s.txt(x+287,y+47,(g.vehicle_name() if g.has_method("vehicle_name") else g.NAMES[g.kind]).to_upper()+"     /     "+g.Registry.NAMES[g.region].to_upper(),18,STEEL,620)
    s._btn(x+919,y+12,169,"back","ЗАКРЫТЬ")
    s.draw_line(Vector2(x+25,y+76),Vector2(x+1088,y+76),RULE)
    var i:=0
    for key in TITLES:
        if g.up.has(key):
            var top:=y+96+68*i
            var lit:bool=key==active
            s.plate(Rect2(x+25,top,244,60),"plus_"+key,lit,true)
            s.ico(ICONS[i],x+56,top+30,25,s.GOLD if lit else s.SILVER)
            s.txt(x+84,top+37,TITLES[key],20,s.GOLD if lit else s.WHITE,630)
        i+=1
    if _topics:
        var a:=x+288
        s._btn(a,y+97,56,"plus_prev","‹")
        s._btn(x+1032,y+97,56,"plus_next","›")
        _fit(s,a+78,y+132,str(_topics[index]).to_upper(),525,23,s.GOLD)
        s.txt(x+858,y+131,"%02d   /   %02d"%[index+1,_topics.size()],18,s.SILVER,600,false,152,HORIZONTAL_ALIGNMENT_RIGHT)
        for j in mini(7,_sheet.size()-_row_start):
            var r:Array=_sheet[j+_row_start]
            var yy:=y+167+j*57
            var enabled:bool=str(r[0])!=""
            var btn:="plus_row"+str(j)
            s.draw_rect(Rect2(a,yy,800,55),Color("2d4056b0") if s.down.begins_with(btn) else Color("25344570"))
            if enabled:
                s.zone(btn,Rect2(a,yy,672,55))
                s.zone(btn+"+",Rect2(a+736,yy,64,55))
                s.zone(btn+"-",Rect2(a+672,yy,64,55))
                s.txt(a+697,yy+36,"‹",28,STEEL)
                s.txt(a+760,yy+36,"›",28,s.GOLD)
            _fit(s,a+17,yy+35,str(r[1]),368,20,s.WHITE)
            _fit(s,a+393,yy+35,str(r[2]),275 if enabled else 388,19,s.GOLD if enabled else s.SILVER,true)
    _fit(s,x+34,y+605,note if note!="" else "Нажми строку для выбора. Стрелка слева от названия раздела вернёт предыдущую страницу.",847,17,STEEL)
    if _sheet.size()>7:s._btn(x+910,y+572,170,"plus_more","ДАЛЬШЕ")

func click(key:String):
    var k:=key.trim_prefix("plus_")
    note=""
    if k in TITLES:
        active=k
        _row_start=0
        index=0
    elif k in ["prev","next"] and _topics:
        index=posmod(index+(1 if k=="next" else -1),_topics.size())
        _row_start=0
    elif k=="more":_row_start=0 if _row_start+7>=_sheet.size() else _row_start+7
    elif k.begins_with("row"):
        var n:=int(k.substr(3,1))+_row_start
        if n>=_sheet.size():return
        var cmd:=str(_sheet[n][0])
        if cmd!="" and g.up[active].has_method("choose"):
            g.up[active].choose(cmd,-1 if k.ends_with("-") else 1)
            g.save_state()
    refresh()
