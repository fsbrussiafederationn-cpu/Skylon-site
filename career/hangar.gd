extends Control
signal closed
const Metal=preload("res://lobby/metal.gd")
var _artwork:=preload("res://career/passport.gd").new()
var _award_slot:=-1
const FONT=preload("res://fonts/Onest.ttf")
const P=preload("res://career/pilot.gd")
const Bay=preload("res://career/bay.gd")
const GOLD:=Color("ffca83")
const LIT:=Color("83e0d1")
const SILVER:=Color("a7bbcd")
const INK:=Color("0b121d")
const BORDER:=Color("344454")
const CARD:=Color("151f2c")
const ALIGN:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
const TABS:=["Карьера","Мастерская","Задачи","Сезон 01","Сводка"]
const VIEW:=Rect2(53,150,740,479)
var game
var initial_page:=0
var page:=0
var bay
var _center:=Vector2.ZERO
var _hit:Dictionary={}
var _down:=""
var _finger:=-100
var _last:=Vector2.ZERO
var _note:=""
var _timer:=0.
var _d:Dictionary
var _service
var _plane:=0
var _skin:=0
var _number:=0
var _polish:=0
var _group:=1
var _offer:=0
var _archive:=0
var _airframe_page:=0
var _all:=false
var _confirm:=false
var _check_clock:=0.
var _bold:=FontVariation.new()
var _full:=false
const Profiles=preload("res://career/profiles.gd")
const Aircraft=preload("res://planes/aircraft.gd")
const Atlas=preload("res://maps/registry.gd")
var _studio:=false
var _preset:=0
var _art:Dictionary={}
var _compare:=0.
var _washing:=false
var _door:=false
var _canopy:=0.
var _explore:=false
var _district:=0
var _map:Texture2D
var _face:Texture2D
var _photo_index:=-1
var _shots:=PackedStringArray()
var _photo_path:=Profiles.dir()+"photos/"


func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    _bold.base_font=FONT
    _bold.variation_opentype={0x77676874:690.}
    _d=game.service
    _service=game.career
    _service.refresh()
    _offer=_d.banner
    _plane=game.kind
    _photos()
    _open(initial_page)

func _open(index:int):
    if is_instance_valid(bay):_stop_wash()
    _studio=false
    _award_slot=-1
    _explore=false
    page=index
    _confirm=false
    _timer=0.
    _archive=0
    _airframe_page=0
    if page==0:
        _group=1
        _offer=_d.banner
    if page==1 and not is_instance_valid(bay):
        bay=Bay.new()
        add_child(bay)
        bay.setup(game.quality,_plane)
        _reset_fit()
    elif page!=1 and is_instance_valid(bay):
        bay.queue_free()
        bay=null
    queue_redraw()

func _reset_fit():
    var slot:Dictionary=_d.fleet[_plane]
    _stop_wash()
    _preset=slot.preset
    _art=slot.looks.get(_preset,{}).duplicate(true)
    _canopy=0.
    _door=false
    _compare=0.
    _skin=slot.skin
    _number=slot.number
    _polish=slot.polish
    _all=false
    _sample()

func _sample():
    bay.set_model(_plane)
    _service.preview(bay.aircraft,_skin,_number,_polish)
    bay.aircraft.personalization(_art,game.callsign,_d.emblem,_d.fleet[_plane].dust)
    bay.aircraft.canopy(_canopy)
    bay.aircraft.split(_compare)
    bay.refresh()

func back():
    if is_queued_for_deletion():return
    if _award_slot>=0:
        _award_slot=-1
        queue_redraw()
        return
    if _confirm or _full:
        _confirm=false
        _full=false
        queue_redraw()
        return
    if _explore:
        _explore=false
        queue_redraw()
        return
    if _studio:
        _studio=false
        _compare=0.
        _sample()
        queue_redraw()
        return
    _stop_wash()
    queue_free()
    closed.emit()

func _process(dt):
    if _timer>0.:
        _timer-=dt
        if _timer<=0.:queue_redraw()
    if page==1 and is_instance_valid(bay):
        var next:=move_toward(_canopy,1. if _door else 0.,dt*.68)
        if next!=_canopy:
            _canopy=next
            bay.aircraft.canopy(next)
            bay.refresh()
        if _washing:
            var plane:Dictionary=_d.fleet[_plane]
            plane.dust=move_toward(plane.dust,0.,dt*.37)
            bay.aircraft.set_dirty(plane.dust)
            if plane.dust<=0.:
                _stop_wash()
                _say("Мойка завершена")
            bay.refresh()
            queue_redraw()
    if page==2:
        _check_clock-=dt
        if _check_clock<=0.:
            _check_clock=1.
            _service.refresh()
            queue_redraw()

func _say(text:String):
    _note=text
    _timer=2.25
    queue_redraw()

func _action(key:String):
    if key=="back":back();return
    if key.is_empty():return
    var parts:=key.split("/")
    var action:=parts[0]
    var i:=int(parts[1]) if parts.size()>1 else 0
    _timer=0.
    var confirmed:=_confirm
    _confirm=false
    if game.sound:
        match action:
            "canopy":game.sound.cue("cover%d"%_plane,.85,1. if not _door else .87)
            "plane":game.sound.cue("select")
            _:game.sound.cue("click")
    match action:
        "tab":_open(i)
        "category":
            _group=i
            _offer=_d.banner if i==1 else _d.emblem
        "select":_offer=i
        "plane":
            _stop_wash()
            _plane=posmod(_plane+i,3)
            _reset_fit()
        "paint":
            _skin=i
            _sample()
        "number":
            _number=posmod(_number+i,100)
            _sample()
        "finish":
            _polish=(_polish+1)%3
            _sample()
        "reset":_reset_fit()
        "batch":_all=not _all
        "save":
            var cat:=0 if page==1 else _group
            var id:=_skin if page==1 else _offer
            var cost:int=P.CATALOG[cat][id].back()
            if not _service.owns(cat,id) and cost<0:
                _open(3)
            elif not _service.owns(cat,id) and cost>game.gold:_say("Недостаточно G • Заработайте в задачах сезона")
            elif not confirmed and ((page==1 and _all) or not _service.owns(cat,id)):_confirm=true
            else:
                var ok:bool=_service.apply_fit(game,_plane,_skin,_number,_polish,_all,_preset,_art) if page==1 else _service.dress(game,cat,id)
                if ok:
                    _say("Сохранено")
        "camera":bay.set_view((bay.preset+1)%Bay.PRESETS.size())
        "zoom":bay.zoom(.86 if i>0 else 1.16)
        "crew":
            bay.crew.visible=not bay.crew.visible
            if bay.preset==5 and not bay.crew.visible:bay.set_view(0)
            bay.refresh()
        "spin":bay.orbit=not bay.orbit
        "demo":bay.demo()
        "light":bay.cycle_light((bay.light+1)%3)
        "full":_full=not _full
        "claim":
            if _service.claim(game,i):_say("+75 G    /    +30 очков сезона" if i<3 else "+200 G    /    +80 очков сезона")
        "season":
            if _service.season(game,i):_say("Получено    /    "+str(P.REWARDS[i][0]))
        "archive":_archive=i
        "airpage":_airframe_page=i
        "photo":_select_photo(i)
        "explore":
            _explore=not _explore
            if _explore:_map=Atlas.card(_district)
        "stamp":
            _district=i
            _explore=true
            _map=Atlas.card(i)
        "award":
            if i>=0 and i<_d.pins.size():_award_slot=i
        "pin":
            var awards:Array=game.records.medals()
            if _award_slot>=0 and (i==-1 or (i>=0 and i<awards.size() and awards[i].earned and (i not in _d.pins or _d.pins[_award_slot]==i))):
                _d.pins[_award_slot]=i
                game.save_state()
                _award_slot=-1
        "district":
            _district=i
            _map=Atlas.card(i)
        "studio":
            _studio=not _studio
            _compare=0.
            _sample()
        "compare":
            _compare=.5 if _compare==0. else 0.
            bay.aircraft.split(_compare)
            bay.refresh()
        "slide":pass
        "slot":
            _preset=i
            _art=_d.fleet[_plane].looks.get(i,{}).duplicate(true)
            _skin=_art.get("skin",0)
            if not _service.owns(0,_skin):_skin=0
            _number=clampi(_art.get("number",0),0,99)
            _polish=clampi(_art.get("polish",0),0,2)
            _sample()
        "body","wing","tail","helmet":
            var start:=int(action=="helmet")
            _art[action]=start+posmod(_art.get(action,start)-start+i,Aircraft.TONES.size()-start)
            _sample()
        "crest":
            _art.crest=posmod(_art.get("crest",0)+i,4)
            _sample()
        "label":
            _art.label=not _art.get("label",false)
            _sample()
        "wash":
            if _d.fleet[_plane].dust>0.:_washing=true
            else:_say("Борт чистый")
        "canopy":
            _door=not _door

    queue_redraw()

func _which(pos:Vector2)->String:
    for key in _hit:
        if _hit[key].has_point(pos-_center):return key
    return ""

func _input(e):
    if not visible or is_queued_for_deletion():return
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_ESCAPE:back()
        if e.keycode in [KEY_LEFT,KEY_RIGHT] and page==1:_action("plane/"+("1" if e.keycode==KEY_RIGHT else "-1"))
        get_viewport().set_input_as_handled()
        return
    var mouse:=e is InputEventMouseButton or e is InputEventMouseMotion
    if not mouse and not (e is InputEventScreenTouch or e is InputEventScreenDrag):return
    get_viewport().set_input_as_handled()
    var id:int=-1 if mouse else e.index
    if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
        if e.pressed and page==1:bay.zoom(.93 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.08)
        return
    if e is InputEventMouseMotion or e is InputEventScreenDrag:
        if id==_finger and _down=="slide":
            _drag_split(e.position)
            return
        if id==_finger and _down=="" and page==1:
            bay.rotate_by(e.position-_last)
            _last=e.position
            queue_redraw()
        return
    if e.pressed and _finger==-100:
        _finger=id
        _last=e.position
        _down=_which(_last)
        queue_redraw()
        if _down=="slide":_drag_split(e.position)
    elif not e.pressed and id==_finger:
        _finger=-100
        if _down==_which(e.position):_action(_down)
        _down=""
        queue_redraw()

func _text(x:float,y:float,s:String,pt:int=19,color:=Color.WHITE,w:float=-1,alignment:=HORIZONTAL_ALIGNMENT_LEFT,strong:=false):
    var font:Font=_bold if strong else FONT
    while w>0 and pt>13 and font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w:pt-=1
    draw_string(font,Vector2(x,y),s,alignment,w,pt,color)

func _line(x:float,y:float,x2:float,y2:float,tone:=BORDER,width:=1.):
    draw_line(Vector2(x,y),Vector2(x2,y2),tone,width,true)

func _tile(r:Rect2,fill:=CARD,edge:=BORDER):
    var p:=r.position
    var q:=r.end
    var a:=PackedVector2Array([p+Vector2(7,0),Vector2(q.x,p.y),q+Vector2(0,-7),q+Vector2(-7,0),Vector2(p.x,q.y),p+Vector2(0,7)])
    draw_colored_polygon(a,fill)
    a.append(a[0])
    draw_polyline(a,edge,1.,true)

func _btn(x:float,y:float,w:float,key:String,label:String,on:=false,h:=51.,pt:=19):
    var r:=Rect2(x,y,w,h)
    if not key.is_empty():_hit[key]=r
    _artwork.button(self,r,label,"",on,_down==key and not key.is_empty(),pt,not key.is_empty())

func _bar(x:float,y:float,w:float,pct:float,c:=GOLD):
    draw_rect(Rect2(x,y,w,5),BORDER)
    if pct>0.:draw_rect(Rect2(x,y,w*minf(1.,pct),5),c)

func _draw():
    _center=(size-Vector2(1280,720))*.5
    var career_w:=_career_width()
    var career_x:=640.-career_w*.5
    _hit.clear()
    draw_rect(Rect2(Vector2.ZERO,size),INK)
    draw_set_transform(_center)
    if _full:
        var w:=minf(size.x,size.y*1.544)
        var r:=Rect2(Vector2(640,360)-Vector2(w,w/1.544)*.5,Vector2(w,w/1.544))
        draw_texture_rect(bay.get_texture(),r,false)
        _btn(52,25,156,"back","‹  Назад",true)
        _btn(1042,25,176,"camera",Bay.PRESETS[bay.preset])
        _btn(1110,630,56,"zoom/-1","−")
        _btn(1174,630,56,"zoom/1","+")
        return
    _header(career_x,career_w)
    match page:
        0:
            if _explore:_map_page()
            else:_card(career_x,career_w)
        1:_workshop()
        2:_tasks()
        3:_season()
        4:_summary()
    if _timer>0. and page!=0:
        _tile(Rect2(386,70,508,41),Color("17323a"),LIT)
        _text(397,97,_note,19,LIT,486,ALIGN,true)
    if _award_slot>=0:_choose_award()
    if _confirm:
        _hit.clear()
        draw_rect(Rect2(-_center,size),Color("07101bdb"))
        _tile(Rect2(327,227,626,266))
        var cat:=0 if page==1 else _group
        var item:Array=P.CATALOG[cat][_skin if page==1 else _offer]
        var price:int=0 if _service.owns(cat,_skin if page==1 else _offer) else item.back()
        _text(348,288,"«"+str(item[0])+"»    /    "+str(price)+" G",30,GOLD,584,ALIGN,true)
        _text(355,340,"Заменить оформление всех трёх самолётов?" if page==1 and _all else "Открыть и применить? Останется %d G."%(game.gold-price),21,SILVER,570,ALIGN)
        _btn(362,395,267,"back","Отмена")
        _btn(651,395,267,"save","Подтвердить",true)

func _offer_text(cat:int,index:int)->String:
    if _service.owns(cat,index):return "Применить"
    var row:Array=P.CATALOG[cat][index]
    if row.back()<0:return "К сезону 01"
    return "Открыть    /    %d G"%row.back()

func _career_width()->float:
    var room:=size.x
    if OS.has_feature("mobile"):
        var safe:=DisplayServer.get_display_safe_area()
        var pixels:=DisplayServer.screen_get_size()
        if safe.has_area() and pixels.x>0:
            room=minf(room,safe.size.x*size.x/pixels.x)
            _center.x+=(safe.get_center().x-pixels.x*.5)*size.x/pixels.x
    return minf(1670.,room-50.)

func _key(r:Rect2,key:String,label:String,symbol:String,on:=false,pt:=20):
    if not key.is_empty():_hit[key]=r
    _artwork.button(self,r,label.to_upper(),symbol,on,_down==key and not key.is_empty(),pt,not key.is_empty())

func _header(x:float,w:float):
    _artwork.fade(self,Rect2(-_center.x,-_center.y,size.x,67+_center.y),Color("151e28"),Color("050910"))
    _line(-_center.x,67,size.x-_center.x,67,Color("586674"))
    var gap:=clampf(w*.010,9.,17.)
    var unit:=(w-6*gap)/6.43
    var back_w:=unit*.76
    _key(Rect2(x,9,back_w,48),"back","Назад","back",false,20)
    var symbols:=["wings","settings","tasks","calendar","chart"]
    var offset:=x+back_w+gap
    for i in TABS.size():
        var r:=Rect2(offset,9,unit,48)
        _key(r,"tab/"+str(i),TABS[i],symbols[i],page==i,21)
        offset+=unit+gap
        if page==i or i not in [2,3]:continue
        for n in (6 if i==2 else 10):
            if (_service.ready(n) if i==2 else n not in _d.collected and _d.stars>=(n+1)*100):
                var p:=r.position+Vector2(unit-10,7)
                draw_circle(p,6.,INK,true,-1,true)
                draw_circle(p,4.,GOLD,true,-1,true)
                break
    _text(offset,42,"%d G"%game.gold,25,GOLD,x+w-offset-5.,RIGHT,true)

func _card(x:float,w:float):
    var left:=roundf((w-23.)*.583)
    _pilot_card(Rect2(x,83,left,242))
    _collection(x,left)
    _achievements(Rect2(x+left+23,83,w-left-23.,615))

func _pilot_card(r:Rect2):
    var banner:int=_offer if _group==1 else _d.banner
    var rank:int=_service.rank_index(game.xp)
    var x:=r.position.x
    var w:=r.size.x
    var base:=r.end.y-48.
    Metal.landscape(self,r,banner)
    _artwork.fade(self,r,Color("050d1def"),Color("050d1d05"),false)
    _artwork.fade(self,Rect2(x,r.position.y,w,65.),Color("070e20b0"),Color("070e2000"))
    _artwork.fade(self,Rect2(x,base,w,48.),Color("141b25f8"),Color("060911ff"))
    _line(x+1,base,r.end.x-1,base,Color("afb7beaa"))
    _artwork.rim(self,r,false,true)
    _artwork.title(self,Vector2(x+26,117),"УДОСТОВЕРЕНИЕ ПИЛОТА    /    %02d"%(rank+1),20,Color.WHITE,w-270)
    _artwork.title(self,Vector2(r.end.x-245,117),"ID   "+str(_d.serial),20,Color.WHITE,217,RIGHT,660)
    var emblem_w:=minf(201.,w*.265)
    var pos:=Vector2(x+emblem_w*.5+22,200)
    if _group==2:
        _artwork.patch(self,pos,emblem_w,_offer)
    elif _face:
        var photo_size:=Vector2(_face.get_size())
        var dst:=Rect2(pos-Vector2(emblem_w,121)*.5,Vector2(emblem_w,121))
        var src:=dst.size*minf(photo_size.x/dst.size.x,photo_size.y/dst.size.y)
        draw_texture_rect_region(_face,dst,Rect2((photo_size-src)*.5,src))
        draw_rect(dst,Color("aec3db"),false,1.)
    else:
        var badge=game.get("badge")
        Metal.badge(self,Rect2(pos-Vector2(90,74),Vector2(180,148)),clampi(badge,0,5) if badge is int else 0)
    var name_x:=x+emblem_w+57.
    _line(name_x-21,143,name_x-33,255,Color("afbbc691"))
    var label_w:=r.end.x-name_x-22.
    _artwork.title(self,Vector2(name_x,199),game.callsign,54,Color.WHITE,label_w,HORIZONTAL_ALIGNMENT_LEFT,860)
    _artwork.title(self,Vector2(name_x+1,238),P.RANKS[rank][0].to_upper()+"     /     "+str(game.xp)+" XP",23,Color.WHITE,label_w,HORIZONTAL_ALIGNMENT_LEFT,640)
    var next:="Высшее звание"
    var ratio:=1.
    if rank+1<P.RANKS.size():
        var target:Array=P.RANKS[rank+1]
        next="До звания «%s»     %d XP"%[target[0],target[1]-game.xp]
        ratio=float(game.xp-P.RANKS[rank][1])/(target[1]-P.RANKS[rank][1])
    var progress:=Rect2(x+w*.49,base+19,w*.51-26,9)
    _text(x+25,base+31,next,19,Color.WHITE,w*.49-45.)
    draw_rect(progress,Color("3b4654"))
    if ratio>0.:
        progress.size.x*=ratio
        _artwork.fade(self,progress,Color("fff7d8"),Color("f3a02e"))

func _collection(x:float,w:float):
    var tile:=(w-20.)/3.
    _key(Rect2(x,341,tile,52),"category/1","Баннеры","gallery",_group==1)
    _key(Rect2(x+tile+10,341,tile,52),"category/2","Нашивки","wings",_group==2)
    var photo_x:=x+2*(tile+10)
    if _shots.is_empty():
        _key(Rect2(photo_x,341,tile,52),"photo/1","Фото из альбома","photo")
    else:
        _key(Rect2(photo_x,341,49,52),"photo/-1","","back")
        var label:="Фото %d / %d"%[_photo_index+1,_shots.size()] if _photo_index>=0 else "Альбом"
        _key(Rect2(photo_x+56,341,tile-56,52),"photo/1",label,"photo",_photo_index>=0)
    for i in 6:
        var r:=Rect2(x+(i%3)*(tile+10),410.+floori(i/3.)*114, tile,104)
        var row:Array=P.CATALOG[_group][i]
        var key:="select/"+str(i)
        _hit[key]=r
        if _group==1:
            Metal.landscape(self,r,i)
            _artwork.fade(self,Rect2(r.position+Vector2(0,39),Vector2(tile,65)),Color("04081500"),Color("040815ef"))
            _artwork.title(self,r.position+Vector2(17,89),row[0].to_upper(),23,Color.WHITE,tile-34)
        else:
            _artwork.panel(self,r)
            _artwork.patch(self,r.position+Vector2(tile*.25,52),tile*.44,i)
            _artwork.title(self,r.position+Vector2(tile*.50,60),row[0].to_upper(),21,Color.WHITE,tile*.5-12)
        if _down==key:draw_rect(r,Color("ffffff22"))
        _artwork.rim(self,r,_offer==i,true)
        if _offer==i:
            _artwork.seal(self,r.position+Vector2(tile-20.,19.),25.)
    var available:bool=_service.owns(_group,_offer)
    var status:="Доступно" if available else "Предпросмотр"
    if _timer>0.:status=_note
    _artwork.icon(self,"check" if available else "next",Vector2(x+22,671),24.,LIT if available else GOLD)
    _text(x+45,678,status,19,SILVER if _timer<=0. else GOLD,w*.59-55.)
    _key(Rect2(x+w*.59,644,w*.41,54),"save",_offer_text(_group,_offer),"check" if available else "next",true,24)

func _achievements(r:Rect2):
    _artwork.panel(self,r,Color("202a35"),Color("0c131d"))
    var x:=r.position.x+22.
    var w:=r.size.x-44.
    _artwork.title(self,Vector2(x,114),"ЛИЧНАЯ СЕРИЯ",26,GOLD,w)
    var stats:=[["Рейсы от 1 км",_d.sorties,"plane"],
        ["Дней подряд  /  рекорд",str(_d.streak if _d.day-_d.visit<=1 else 0)+"  /  "+str(_d.longest),"calendar"],
        ["Посадки подряд  /  рекорд",str(_d.chain)+"  /  "+str(_d.returns),"runway"]]
    for i in stats.size():
        var y:=137.+i*38.
        _artwork.icon(self,stats[i][2],Vector2(x+21,y+2),28.)
        _text(x+60,y+9,stats[i][0],19,Color.WHITE,w*.65)
        _text(x+w*.65+60,y+10,str(stats[i][1]),23,Color.WHITE,w*.35-70,RIGHT,true)
        _line(x+56 if i<2 else x,y+21,x+w,y+21,Color("98a5b350") if i<2 else SILVER)
    _artwork.title(self,Vector2(x,268),"ШТАМПЫ РЕГИОНОВ",25,GOLD,w-105)
    _artwork.title(self,Vector2(x+w-100,268),"%d из 5"%_d.atlas.size(),24,GOLD,95,RIGHT)
    var d:=minf(92.,w/5.-12.)
    for i in 5:
        var cx:=x+w*(i+.5)/5.
        var earned:bool=i in _d.atlas
        var rect:=Rect2(cx-d*.5,333-d*.5,d,d)
        _hit["stamp/"+str(i)]=Rect2(x+w*i/5.,278.,w/5.,130.)
        Metal.stamp(self,rect,i,earned)
        if earned:_artwork.seal(self,rect.get_center()+Vector2(.345,.34)*d,26.)
        _text(cx-w*.1,403,P.REGIONS[i],18,Color.WHITE,w*.2,ALIGN,true)
    _key(Rect2(x,422,w,51),"explore","Карта исследований","map",false,22)
    _line(x,486,x+w,486,SILVER)
    _artwork.title(self,Vector2(x,520),"ВИТРИНА НАГРАД",25,GOLD,w)
    var medals:Array=game.records.medals()
    var slot_w:=(w-26.)/3.
    for i in 3:
        var id:int=_d.pins[i]
        var key:="award/"+str(i)
        var slot:=Rect2(x+i*(slot_w+13),535,slot_w,136)
        _hit[key]=slot
        _artwork.panel(self,slot,Color("302e28") if id>=0 else Color("1b2633"))
        if _down==key:draw_rect(slot,Color("ffffff22"))
        _artwork.medal(self,slot.get_center()-Vector2(0,17),74.,id>=0)
        _artwork.title(self,slot.position+Vector2(5,119),medals[id].title if id>=0 else "Место %d"%(i+1),19,GOLD if id>=0 else Color.WHITE,slot_w-10,ALIGN,620)

func _choose_award():
    _hit.clear()
    draw_rect(Rect2(-_center,size),Color("040811e6"))
    _artwork.panel(self,Rect2(250,126,780,468))
    _artwork.title(self,Vector2(282,177),"ВИТРИНА НАГРАД     /     МЕСТО %d"%(_award_slot+1),26,GOLD,580)
    _key(Rect2(863,143,139,47),"back","Назад","back")
    var medals:Array=game.records.medals()
    for i in medals.size():
        var m:Dictionary=medals[i]
        var mine:bool=_d.pins[_award_slot]==i
        var pinned:bool=i in _d.pins
        var available:bool=m.earned and (mine or not pinned)
        var key:="pin/"+str(i) if available else ""
        var r:=Rect2(280.+(i%2)*366.,211.+floori(i/2.)*72.,352,61.)
        _key(r,key,m.title if not pinned or mine else m.title+"  •  Место "+str(_d.pins.find(i)+1),"award",mine,19)
    if _d.pins[_award_slot]>=0:
        _key(Rect2(280,512,290,54),"pin/-1","Убрать с витрины","")
    else:
        _text(280,547,"Здесь можно разместить награду за вылет",19,SILVER,713)

func _workshop():
    _text(55,128,"АНГАР    /    "+Bay.PRESETS[bay.preset].to_upper(),17,GOLD,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
    _text(369,128,"Проведите по модели, чтобы осмотреть",17,SILVER,421,RIGHT)
    draw_texture_rect(bay.get_texture(),VIEW,false)
    draw_rect(VIEW,BORDER,false,1.)
    _btn(66,163,116,"full","На весь экран",false,47,16)
    _btn(670,163,48,"zoom/-1","−",false,47,25)
    _btn(726,163,48,"zoom/1","+",false,47,25)
    _btn(194,163,197,"studio","К окраске" if _studio else "Студия борта",_studio,47,17)
    if _studio:
        _btn(403,163,174,"compare","Сравнить",_compare>0.,47,17)
        if _compare>0.:
            var sx:=VIEW.position.x+_compare*VIEW.size.x
            _line(sx,214,sx,549,GOLD,2.)
            draw_circle(Vector2(sx,393),22.,GOLD,true,-1,true)
            _text(sx-20,400,"‹ ›",20,INK,40,ALIGN,true)
            _hit["slide"]=Rect2(56,214,734,335)
        _btn(228,562,211,"wash","Мойка   •   %d%%"%int(_d.fleet[_plane].dust*100.),_washing)
        _btn(447,562,326,"canopy",("Закрыть" if _door else "Открыть")+" фонарь",_door)
    _btn(66,562,153,"light",["День","Закат","Ночь"][bay.light])
    _btn(52,643,175,"camera","Ракурс")
    _btn(236,643,176,"spin","Облёт",bay.orbit)
    _btn(421,643,178,"demo","Проверка рулей",bay.moving)
    _btn(608,643,185,"crew","Бригада",bay.crew.visible)
    _btn(821,102,62,"plane/-1","‹",false,52,30)
    _btn(1162,102,62,"plane/1","›",false,52,30)
    _text(892,138,P.NAMES[_plane],28,Color.WHITE,261,ALIGN,true)
    if _studio:
        _studio_page()
        return
    _text(822,191,"ОКРАСКА    /    "+P.PAINT[_skin][0].to_upper(),18,GOLD,400,HORIZONTAL_ALIGNMENT_LEFT,true)
    for i in 8:
        var item:Array=P.PAINT[i]
        var x:=821+102*(i%4)
        var y:=206+72*floori(i/4.)
        var r:=Rect2(x,y,95,64)
        _hit["paint/"+str(i)]=r
        _tile(r,Color(item[1]),GOLD if _skin==i else BORDER)
        var c:=Color(item[2])
        for j in 2:
            var x0:=x+57+j*12
            _line(x0,y+3,x0-26,y+61,c,7.)
        if not _service.owns(0,i):
            draw_rect(Rect2(x+5,y+32,85,27),Color("0a1221e6"))
            _text(x+7,y+52,("%d G"%item[4]) if item[4]>=0 else "Сезон",16,Color.WHITE,81,ALIGN)
        if _skin==i:draw_rect(r.grow(-3.),GOLD,false,2.)
    _text(822,380,"НОМЕР БОРТА",17,SILVER)
    _text(1031,380,"00   /   скрыть",16,SILVER,193,RIGHT)
    _btn(821,393,62,"number/-10","−10")
    _btn(890,393,53,"number/-1","−")
    _text(945,431,"%02d"%_number,35,GOLD,156,ALIGN,true)
    _btn(1101,393,54,"number/1","+")
    _btn(1162,393,62,"number/10","+10")
    _btn(821,463,403,"finish","Лак    /    "+["Стандарт","Матовый","Глянец"][_polish])
    _btn(821,526,193,"reset","Вернуть")
    _btn(1024,526,200,"batch","На все борта",_all)
    _btn(821,597,403,"save",_offer_text(0,_skin),true,65,21)
    _text(820,690,"Покупка открывает цвет для всех трёх бортов",16,SILVER,403,ALIGN)

func _tasks():
    var now:=int(Time.get_unix_time_from_system())
    for col in 2:
        var x:=53+597*col
        var left:=maxi(0,((_d.week+1)*7-3 if col else _d.day+1)*86400-now)
        _text(x,141,"НЕДЕЛЯ" if col else "СЕГОДНЯ",26,GOLD,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
        _text(x+177,140,"Обновление через %d ч %02d мин"%[floori(left/3600.),floori(left/60.)%60],17,SILVER,394,RIGHT)
        for j in 3:
            var i:=j+col*3
            var y:=171+j*151
            var id:int=_d.board[i]
            var goal:Array=P.GOALS[id]
            var value:float=minf(_service.amount(i),goal[1])
            var done:bool=_d.redeemed.has(i)
            var ok:bool=_service.ready(i)
            _tile(Rect2(x,y,574,134),CARD,LIT if ok else BORDER)
            _text(x+19,y+40,goal[0],22,Color.WHITE,383,HORIZONTAL_ALIGNMENT_LEFT,true)
            _text(x+411,y+40,"%s   /   %d"%[str(snappedf(floorf(value*10.)*.1,.1)),goal[1]],20,SILVER,139,RIGHT)
            _bar(x+19,y+58,532,value/float(goal[1]),LIT if ok or done else GOLD)
            _text(x+19,y+104,"200 G   •   80 очков сезона" if col else "75 G   •   30 очков сезона",18,SILVER)
            _btn(x+362,y+75,190,("claim/"+str(i)) if ok else "","Получено" if done else "Получить" if ok else "В процессе",ok,46,17)
    _text(54,669,"Прогресс обновляется после вылета. Заберите награды до смены задач в 00:00 UTC.",19,SILVER)

func _season():
    _text(55,149,"СЕЗОН 01    /    ВЫСОТА",31,Color.WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
    _text(766,147,"%d очков    •    %d из 10 наград"%[_d.stars,_d.collected.size()],22,GOLD,457,RIGHT,true)
    _bar(54,181,1170,_d.stars/1000.,LIT)
    for i in 10:
        var x:=53+(i%5)*236
        var y:=217+floori(i/5.)*180
        var row:Array=P.REWARDS[i]
        var received:bool=i in _d.collected
        var ok:bool=not received and _d.stars>=100*(i+1)
        var custom:bool=row[1]==0
        _tile(Rect2(x,y,223,164),Color("303141") if custom else CARD,GOLD if ok else BORDER)
        _text(x+15,y+32,"%d ОЧКОВ"%(100*(i+1)),15,SILVER,190,ALIGN,true)
        _text(x+9,y+74,row[0],27,GOLD if custom else Color.WHITE,205,ALIGN,true)
        if custom:_text(x+15,y+98,["Окраска","Баннер","Нашивка"][row[2]],16,SILVER,190,ALIGN)
        _btn(x+12,y+108,199,"season/"+str(i) if ok else "","Забрать" if ok else "Получено" if received else "Закрыто",ok,44,17)
    _text(54,618,"За каждые 1,5 км даётся 1 очко, за посадку — 10, за победу — 15. За один вылет можно набрать до 100 очков.",19,SILVER,1167)
    _text(54,656,"Дополнительные очки дают задачи. У сезона нет срока окончания.",19,SILVER,1167)

func _summary():
    for i in 4:
        _btn(53+296*i,114,283,"archive/"+str(i),["Авиапарк","Погода","Звания","Операции G"][i],_archive==i)
    if _archive==0:
        var ids:=[0,1,2]
        for id in range(3,P.NAMES.size()):
            if (game.has_method("owns_vehicle") and game.owns_vehicle(id)) or P.stats(_d,id).n>0:
                ids.append(id)
        var pages:=ceili(ids.size()/3.)
        _airframe_page=clampi(_airframe_page,0,pages-1)
        for i in 3:
            if _airframe_page*3+i>=ids.size():break
            var id:int=ids[_airframe_page*3+i]
            var slot:Dictionary=P.stats(_d,id)
            var x:=53+395*i
            _tile(Rect2(x,193,381,457))
            _text(x+21,245,P.NAMES[id],26,GOLD,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
            _text(x+189,244,"№ %02d"%slot.number if slot.number else "Без номера",19,SILVER,168,RIGHT)
            var values:=[slot.n,"%d:%02d:%02d"%[floori(slot.s/3600.),floori(slot.s/60.)%60,slot.s%60],"%.1f км"%(slot.m/1000.),"%.1f км"%(slot.best/1000.),"%d км/ч"%slot.speed,"%d м"%slot.alt,"%d / %d"%[slot.loops,slot.rolls],slot.land,slot.wins]
            for j in values.size():
                var y:=292+j*37
                _text(x+20,y,["Вылеты","В воздухе","Дистанция","Самый длинный","Рекорд скорости","Высота над землёй","Петли / бочки","Посадки","Победы"][j],18,SILVER)
                _text(x+226,y,str(values[j]),20,Color.WHITE,131,RIGHT,true)
            _text(x+20,633,"Первый вылет",17,SILVER)
            _text(x+170,633,slot.get("first","—"),19,GOLD,187,RIGHT,true)
        _text(54,688,"Статистика по каждому борту ведётся с первого вылета.",18,SILVER)
        if pages>1:
            for n in pages:_btn(1230-75*(pages-n),662,67,"airpage/"+str(n),str(n+1),n==_airframe_page,42,19)
    elif _archive==1:
        for i in 10:
            var x:=53+592*(i%2)
            var y:=195+floori(i/2.)*92
            var ok:bool=i in _d.skies
            _tile(Rect2(x,y,577,78),CARD,LIT if ok else BORDER)
            _text(x+24,y+48,P.WEATHER[i],22,Color.WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
            _text(x+288,y+48,"Пройдено" if ok else "Пролетите 1 км",19,LIT if ok else SILVER,263,RIGHT)
    elif _archive==2:
        var rank:int=_service.rank_index(game.xp)
        for i in P.RANKS.size():
            var x:=53+592*(i%2)
            var y:=196+floori(i/2.)*108
            _tile(Rect2(x,y,577,93),CARD,GOLD if rank==i else BORDER)
            _text(x+21,y+55,"%02d   /   %s"%[i+1,P.RANKS[i][0]],22,GOLD if rank==i else Color.WHITE,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
            _text(x+302,y+56,("Открыто    •    " if i<=rank else "")+str(P.RANKS[i][1])+" XP",19,LIT if i<=rank else SILVER,250,RIGHT)
    elif _d.ledger.is_empty():
        _text(54,396,"Здесь появятся покупки мастерской и награды сезона",23,SILVER,1170,ALIGN)
    else:
        _text(53,217,"ПОСЛЕДНИЕ ОПЕРАЦИИ    /    МАСТЕРСКАЯ И СЕЗОН",18,GOLD,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
        for i in _d.ledger.size():
            var x:=53+592*floori(i/10.)
            var y:int=270+(i%10)*44
            _line(x,y+14,x+564,y+14)
            _text(x+5,y,_d.ledger[i],19,LIT if "+" in _d.ledger[i] else Color.WHITE,546)

func _stop_wash():
    if _washing:
        _washing=false
        game.save_state()

func _studio_page():
    for i in 4:
        var label:="●   " if _d.fleet[_plane].preset==i else ""
        _btn(821+i*102,166,96,"slot/"+str(i),label+str(i+1),_preset==i,48)
    var keys:=["body","wing","tail","helmet","crest","label"]
    for i in 6:
        var k:String=keys[i]
        var y:=227.+i*58
        _btn(821,y,52,k+"/-1","‹",false,51,26)
        _btn(1172,y,52,k+"/1","›",false,51,26)
        var label:String=["Корпус","Крылья","Хвост","Шлем","Эмблема","Позывной"][i]
        var value:=""
        if i<4:
            var index:int=_art.get(k,int(i==3))
            value=Aircraft.TONES[index]
            draw_circle(Vector2(1011,y+26),8,Color(Aircraft.PALETTE[index]),true,-1,true)
            draw_arc(Vector2(1011,y+26),8,0,TAU,20,SILVER,1.,true)
        elif i==4:value=["Нет","Крылья","Хвост","Нос"][_art.get("crest",0)]
        else:value=game.callsign if _art.get(k,false) else "Скрыт"
        _text(886,y+32,label,18,SILVER,113)
        _text(1027,y+32,value,18,Color.WHITE,133,RIGHT,true)
    _btn(821,597,121,"reset","Вернуть",false,62,18)
    var value:="Сохранить  /  "+str(_preset+1) if _service.owns(0,_skin) else _offer_text(0,_skin)
    _btn(951,597,273,"save",value,true,62,19)
    _text(823,687,"Выбери слот и сохрани оформление",16,SILVER,400,ALIGN)

func _drag_split(p:Vector2):
    _compare=clampf((p.x-_center.x-VIEW.position.x)/VIEW.size.x,.03,.97)
    bay.aircraft.split(_compare)
    bay.refresh()
    queue_redraw()

func _photos():
    if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_photo_path)):return
    for filename in DirAccess.get_files_at(_photo_path):
        if filename.begins_with("flight-") and filename.ends_with(".jpg"):_shots.append(filename)
    _shots.sort()
    _shots.reverse()
    _photo_index=_shots.find(_d.get("id_photo",""))
    if _photo_index>=0:_load_photo()

func _load_photo():
    _face=null
    if _photo_index<0:return
    var img:=Image.load_from_file(_photo_path+_shots[_photo_index])
    if not img or img.is_empty():return
    if img.get_width()>512:
        img.resize(512,maxi(1,roundi(512.*img.get_height()/img.get_width())))
    _face=ImageTexture.create_from_image(img)

func _select_photo(dir:int):
    if _shots.is_empty():
        _say("Сначала сделай снимок в фоторежиме")
        return
    _photo_index=posmod(_photo_index+1+dir,_shots.size()+1)-1
    _group=1
    _offer=_d.banner
    _load_photo()
    _d.id_photo=_shots[_photo_index] if _face else ""
    game.save_state()

func _map_page():
    var area:=Rect2(58,119,534,534)
    _tile(area,INK,GOLD)
    if _map:draw_texture_rect(_map,area,false)
    var counter:=0
    var zones:Dictionary=_d.zones.get(_district,{})
    const CELLS:=int(Atlas.WIDTH/1000.)
    const TOTAL:=CELLS*CELLS
    var grid:=area.size.x/CELLS
    # Draw contiguous runs in one call per row, not 3600 tiny overlays.
    for y in CELLS:
        var mask:int=zones.get(y,0)
        var start:=0
        while start<CELLS:
            var open:bool=bool(mask&(1<<start))
            var end:=start+1
            while end<CELLS and bool(mask&(1<<end))==open:end+=1
            var r:=Rect2(area.position+Vector2(start,y)*grid,Vector2(end-start,1)*grid)
            draw_rect(r,Color(LIT,.22) if open else Color(INK,.76))
            if open:counter+=end-start
            start=end
    for i in range(1,CELLS):
        var offset:=i*grid
        var ink:=Color("d4edf627") if i%5==0 else Color("d4edf60b")
        _line(area.position.x+offset,area.position.y,area.position.x+offset,area.end.y,ink)
        _line(area.position.x,area.position.y+offset,area.end.x,area.position.y+offset,ink)
    _text(640,153,"ИССЛЕДОВАНИЯ",27,GOLD,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
    _text(640,197,"Ячейка показывает пролёт над участком 1 × 1 км",19,SILVER)
    for i in 5:
        var count:=0
        for line in _d.zones.get(i,{}).values():
            for x in CELLS:count+=(int(line)>>x)&1
        var y:=230.+i*63
        _btn(639,y,290,"district/"+str(i),P.REGIONS[i],_district==i)
        _bar(952,y+15,233,float(count)/TOTAL,LIT)
        _text(953,y+45,"%d / %d   •   %.1f%%"%[count,TOTAL,count*100./TOTAL],17,LIT,232,RIGHT,true)
    _text(639,579,"Открыто   /   %d км²"%counter,22,Color.WHITE)
    _btn(639,607,546,"explore","Вернуться к удостоверению")
