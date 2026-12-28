extends Control
## Photo diary and search debrief. Screenshots are locally archived JPEGs.
const FONT=preload("res://fonts/Onest.ttf")
const REG=preload("res://maps/registry.gd")
const GOLD=Color("f9ba6c")
const ICE=Color("a7dce9")
const INK=Color("09101cf1")
const PALE=Color("d4e4eb")
const TITLES=["Перегон","Ледовая разведка","Северный ветер","Смена","Пустой причал","На рассвете","Дорога к станции","Лодка на льду","Сигнал в темноте"]
const CREWS=["Патрульная машина","Спасательный катер","Поисковый вертолёт"]
const CLOSE=Rect2(902,12,175,60)
const LEFT=Rect2(702,548,166,61)
const RIGHT=Rect2(882,548,192,61)
const GRID:=10
const SIDE:=4200.
var index:=0
var report:=false
var prefs:Dictionary
var image:Texture2D
var chart:Texture2D

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    if report:chart=REG.card(1)
    else:_load_photo(-1)

func _load_photo(slot:int):
    var album:Array=prefs.get("album",[])
    if album.is_empty():return
    index=posmod(slot,album.size())
    image=null
    var path:String=album[index][0]
    if path.begins_with("user://polar/") and FileAccess.file_exists(path):
        var img:=Image.load_from_file(path)
        if img and not img.is_empty():image=ImageTexture.create_from_image(img)
    queue_redraw()

func _input(e):
    if is_queued_for_deletion():return
    if e is InputEventKey and e.pressed:
        match e.keycode:
            KEY_ESCAPE,KEY_ENTER:queue_free()
            KEY_LEFT:_load_photo(index-1)
            KEY_RIGHT:_load_photo(index+1)
    if (e is InputEventScreenTouch or e is InputEventMouseButton) and not e.pressed:
        var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position-size*.5+Vector2(552,320)
        if CLOSE.has_point(p):queue_free()
        elif not report and LEFT.has_point(p):_load_photo(index-1)
        elif not report and RIGHT.has_point(p):_load_photo(index+1)
    # This modal consumes touches even when a finger crosses the edge.
    if e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventKey:
        get_viewport().set_input_as_handled()

func _txt(x:float,y:float,s:String,sz:=21,col:=PALE):
    draw_string(FONT,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func _btn(r:Rect2,s:String):
    draw_rect(r,Color("263b4b"))
    draw_rect(r,Color("5f8ca6"),false,1.3)
    draw_string(FONT,Vector2(r.position.x,r.get_center().y+7),s,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,21,GOLD)

static func grid(h:Control,r:Rect2,data:Dictionary,relief:Texture2D):
    var center:Vector2=data.center
    var width:=r.size.x
    var pitch:=width/GRID
    var small:=width<240.
    var dim:=Color("8daec657")
    if relief:
        var origin:Vector2=(center-Vector2.ONE*(SIDE*.5)+Vector2.ONE*REG.HALF)/REG.WIDTH*relief.get_size()
        h.draw_texture_rect_region(relief,r,Rect2(origin,relief.get_size()*SIDE/REG.WIDTH))
        h.draw_rect(r,Color("06142285"))
    else:h.draw_rect(r,INK)
    for i in GRID+1:
        var a:=r.position+Vector2.RIGHT*pitch*i
        h.draw_line(a,a+Vector2.DOWN*width,dim,1.)
        a=r.position+Vector2.DOWN*pitch*i
        h.draw_line(a,a+Vector2.RIGHT*width,dim,1.)
    for cell in data.visited:
        var p:Vector2=r.position+Vector2(cell)*pitch
        h.draw_rect(Rect2(p,Vector2.ONE*pitch),Color("68ffd635"))
        h.draw_line(p+Vector2.RIGHT*pitch,p+Vector2.DOWN*pitch,Color("9efdd2a5"),1.1,true)
    var scale_factor:=width/SIDE
    var focus:Vector2=r.get_center()+scale_factor*(data.focus-center)
    h.draw_arc(focus,data.radius*scale_factor,0,TAU,48,GOLD,1.7,true)
    for idx in data.flags.size():
        var pt:Vector2=r.get_center()+scale_factor*(data.flags[idx]-center)
        if idx==2:
            for d in [1,-1]:h.draw_line(pt-Vector2(4,4*d),pt+Vector2(4,4*d),GOLD,1.6,true)
        else:h.draw_circle(pt,2.7 if small else 6.,ICE)
    if data.found:
        var tgt:Vector2=r.get_center()+scale_factor*(data.target-center)
        h.draw_circle(tgt,4. if small else 7.,GOLD)
        h.draw_circle(tgt,6. if small else 12.,Color.WHITE,false,1.6,true)
    var here:Vector2=r.get_center()+scale_factor*(data.current-center)
    var nose:=Vector2.UP.rotated(data.heading)
    var pos:Vector2=here.clamp(r.position+Vector2(7,7),r.end-Vector2(7,7))
    var tip:=nose*6. if small else nose*10.
    var side:=tip.orthogonal()*.76
    h.draw_colored_polygon(PackedVector2Array([pos+tip,pos-tip+side,pos-tip-side]),Color.WHITE)
    h.draw_rect(r,ICE,false,1.5)

func _draw():
    draw_rect(Rect2(Vector2.ZERO,size),INK)
    draw_set_transform(size*.5-Vector2(552,320))
    _txt(18,53,"ОТЧЁТ   /   ПОИСК И СПАСЕНИЕ" if report else "ПОЛЯРНАЯ ПОЧТА   /   ДНЕВНИК",30,GOLD)
    _btn(CLOSE,"‹   НАЗАД")
    draw_line(Vector2(18,90),Vector2(1077,90),Color("39526c"),1.4)
    if report:
        var d:Dictionary=prefs.result
        grid(self,Rect2(20,114,490,490),d,chart)
        _txt(560,164,TITLES[d.id],30,GOLD)
        _txt(560,204,CREWS[d.id-6],23,ICE)
        _txt(560,260,"Человек спасён" if d.complete else "Поиск прерван",26)
        _txt(560,311,"Время поиска    %d с"%d.time)
        if d.response>0.:_txt(560,353,"От вызова до помощи    %.1f с"%d.response)
        _txt(560,395,"Осмотрено    %d из %d секторов"%[d.visited.size(),GRID*GRID])
        _txt(560,474,"Штриховка   /   обследованный район",18,ICE)
        _txt(560,505,"Голубые точки   /   улики",18,ICE)
        _txt(560,536,"Крест   /   ложный сигнал",18,ICE)
        _txt(560,567,"Оранжевая точка   /   место находки",18,ICE)
        return
    var album:Array=prefs.get("album",[])
    var done:Array=prefs.get("done",[])
    if album:
        _txt(19,148,"%02d / %02d    •    "%[index+1,album.size()]+TITLES[album[index][1]],24)
        if image:
            var region:=Rect2(20,174,640,390)
            var half:=image.get_size()*minf(region.size.x/image.get_width(),region.size.y/image.get_height())*.5
            draw_texture_rect(image,Rect2(region.get_center()-half,half*2.),false)
        else:_txt(30,344,"Файл снимка недоступен",22)
        _btn(LEFT,"‹   РАНЬШЕ")
        _btn(RIGHT,"ПОЗЖЕ   ›")
    else:
        _txt(20,291,"Ни одного снимка",29,GOLD)
        _txt(20,336,"Вылети в Арктику и нажми «Фото» в полёте.",21)
    _txt(709,145,"ГЛАВЫ ЭКСПЕДИЦИИ",19,ICE)
    for i in 6:_txt(708,190+i*37,("%02d    "%(i+1))+TITLES[i],22,GOLD if i in done else Color("96a7bf"))
    _txt(708,430,"Борт   /   Cornhusker",20,ICE)
    if prefs.has("ending"):
        _txt(708,474,"Финал   /   "+("Маяк на мысе" if prefs.ending==0 else "Ангары Зари"),21,GOLD)
        _txt(708,504,"Ищи на карте Арктики",18)
    elif prefs.has("first"):_txt(708,474,"Первая доставка   /   "+["Мыс","Заря"][prefs.first],20)
