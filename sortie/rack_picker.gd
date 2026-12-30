extends RefCounted
## Nested screen of the pre-flight board. Browsing and backing out are free
## of side effects. Only 'install' changes the current aircraft's saved slot.
const Stores=preload("res://systems/air_stores.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Deck=preload("res://lobby/deck.gd")
const Model=preload("res://flight/comet.gd")
const ART=preload("res://sortie/pylon_preview.png")
const JET_TABS:=["ДЛЯ БОРТА","ИК   /   FOX 2","РЛ   /   FOX 1","АРЛ   /   FOX 3","ДРУГИЕ"]
const ROTOR_TABS:=["ДЛЯ БОРТА","НЕУПРАВЛЯЕМЫЕ","ТЕПЛОВЫЕ"]
const PAGE:=8
var visible:=false
var _rotor:=false
var _tab:=0
var _page:=0
var _installed:=0
var _selected:=0
var _list:=PackedInt32Array()

func open(b):
    visible=true
    _rotor=Fleet.rotor(b.craft)
    _installed=0 if b.config.round_id==0 and b.config.seek==2 else Stores.resolve(b.craft,b.config)
    _filter(b.craft,0)

func _filter(craft:int,which:int):
    _list.clear()
    _tab=which
    _page=0
    if which==0:
        _list.append(_installed)
        var choices:Array=Stores.HELI if _rotor else Stores.WEST if craft in [0,13] else Stores.EAST
        for key in choices:
            if key!=_installed:_list.append(key)
        if not _rotor and _installed!=0:_list.append(0)
    else:
        for group in Stores.FAMILIES:
            for i in Stores.FAMILIES[group].size():
                var key:int=group*100+i+1
                if not Stores.allowed(craft,key):continue
                var mode:=Stores.mode(key)
                var section:=1 if mode==Stores.IR else 2 if mode==Stores.SEMI else 3 if mode==Stores.ACTIVE else 4
                if _rotor:section=1 if mode==Stores.SALVO else 2
                if which==section:_list.append(key)
    _selected=_installed if _list.has(_installed) else _list[0]
    _page=_list.find(_selected)/PAGE

func tap(b,key:String):
    if key.begins_with("filter_"):
        var n:=int(key.trim_prefix("filter_"))
        if n>=0 and n<(ROTOR_TABS.size() if _rotor else JET_TABS.size()):_filter(b.craft,n)
    elif key.begins_with("round_"):
        var id:=int(key.trim_prefix("round_"))
        if _list.has(id):_selected=id
    elif key in ["older","newer"]:
        _page=clampi(_page+(1 if key=="newer" else -1),0,(_list.size()-1)/PAGE)
        _selected=_list[_page*PAGE]
    elif key=="apply":
        if not (_selected==0 and not _rotor) and not Stores.allowed(b.craft,_selected):return
        var prev:int=b.config.round_id
        var seek:int=b.config.seek
        b.config.round_id=_selected
        b.config.seek=2 if _selected==0 else int(Stores.radio(_selected))
        if b.g.save_state()!=OK:
            b.config.round_id=prev
            b.config.seek=seek
            b.status="Не удалось сохранить набор. Проверь свободное место."
        else:
            b.status="Установлено   /   "+Stores.title(_selected)
        if b.s.display_plane.wing:b.s.display_plane.wing.load_plan(b.craft,b.config)
        visible=false

func _hints(key:int)->Array:
    match key/100:
        0:
            if key==0:return ["Пары чередуются","После пуска тип меняется. Проверь название в правом углу перед следующим пуском."]
            return ["Сопровождение с памятью","При коротком срыве можно вернуть ту же цель в прицел. В конце нужен захват РЛС."]
        3:return ["Узкое поле поиска","Нашлемный прицел позволяет выбрать цель взглядом. После пуска наведение автономное."]
        4:return ["Малодымный двигатель","После вспышки ловушек головка берёт паузу и пытается снова найти ту же цель."]
        7:return ["Захват сзади","Захват работает со стороны хвоста. Эту серию легко увести тепловыми ловушками."]
        8,15:return ["Захват по теплу","Со стороны хвоста захват доступен раньше. После пуска радар не нужен."]
        18,19:return ["Обновления → ИК","Удерживай отметку до перехода на ИК. Затем ракета сама сопровождает цель по теплу."]
        21:return ["Наведение пальцем","После пуска веди пальцем по кнопке пуска влево, вправо, вверх или вниз. Захвата нет."]
        22:return ["Направление прицела","Веди самолёт за целью. Если ракета выйдет из луча при резком манёвре, она полетит прямо."]
        34:return ["Залп без захвата","Удерживай «Ракеты» для серии. Отпускай для паузы. Направление задаётся в момент пуска."]
    match Stores.mode(key):
        Stores.ACTIVE:return ["Обновления → свой радар","Пока идёт передача данных, держи цель в прицеле. При появлении «АРЛ» можно отвернуть."]
        Stores.SEMI:return ["Подсветка радаром","Удерживай захват до попадания. Одной отметки на мини-радаре недостаточно."]
        _:
            if _rotor:return ["Залп с ИК-захватом","Дождись захвата и удерживай «Ракеты». Без захвата пуск прямой. Следи за запасом блока."]
            return ["Захват по теплу","После захвата можно отвернуть сразу после пуска. Ловушки способны сбить наведение."]

func paint(b):
    var s=b.s
    var x:float=b.x
    var y:float=b.y
    var w:float=b.w
    var left:=floorf((w-20.)*.56)
    var right:=x+left+20.
    var side:=w-20.-left
    b._key(Rect2(x,y,122,53),"ops_back","‹   НАЗАД")
    s.txt(x+148.,y+37.,"РАКЕТЫ    /    "+Fleet.NAMES[b.craft].to_upper(),30,b.WHITE,830,true,w-390.)
    var amount:int=60 if _rotor else b.plan.count_slots(b.config.hardpoints)
    b.label(b.e-230.,y+35.,"НА БОРТУ    × %d"%amount,b.HOT,20,230,b.END)
    var tabs:Array=ROTOR_TABS if _rotor else JET_TABS
    var tw:=w/tabs.size()
    for i in tabs.size():
        var z:=x+tw*i
        s.zone("filter_"+str(i),Rect2(z,y+66.,tw,56.))
        if i==_tab:s.draw_rect(Rect2(z+10.,y+119.,tw-20.,3.),b.HOT)
        s.txt(z,y+102.,tabs[i],18,b.HOT if i==_tab else b.MUTED,735,true,tw,b.MID)
    s.draw_line(Vector2(x,y+122.),Vector2(x+w,y+122.),b.LINE)
    var top:=y+143.
    var cell:=(left-12.)*.5
    for i in mini(PAGE,_list.size()-_page*PAGE):
        var id:=_list[_page*PAGE+i]
        var key:="round_"+str(id)
        var lit:=id==_selected
        var r:=Rect2(x+(i%2)*(cell+12.),top+(i/2)*113.,cell,101.)
        s.zone(key,r)
        Deck.panel(s,r,lit,s.down==key,false,10.,7.)
        var p:=r.position+Vector2(20.,41.)
        s.txt(p.x,p.y,Stores.title(id),22 if cell>280. else 19,b.HOT if lit else b.WHITE,800,true,cell-49.)
        b.label(p.x,p.y+31.,Stores.TYPES[Stores.mode(id)],b.SKY,16,cell-32.)
        if id==_installed:s.ico("check",r.end.x-21.,p.y-7.,18.,b.GREEN)
    var pages:=(_list.size()+PAGE-1)/PAGE
    if pages>1:
        b._key(Rect2(x,top+464.,106.,58.),"older","‹",false,30,_page>0)
        b.label(x+110.,top+500.,"%d   /   %d"%[_page+1,pages],b.SKY,19,left-220.,b.MID)
        b._key(Rect2(x+left-106.,top+464.,106.,58.),"newer","›",false,30,_page+1<pages)
    else:b.label(x+3.,top+500.,"На борту   /   "+Stores.title(_installed),b.MUTED,17,left-10.)
    var panel:=Rect2(right,top,side,440.)
    b.slab(panel,"ИГРОВАЯ ПОДВЕСКА")
    var inner:=side-48.
    var cursor:=right+24.
    var span:=minf(side-36.,535.)
    var mid:=panel.get_center().x
    s.fade(Rect2(right,top+50.,side,146.),Color("263b48"),Color("14202a"))
    var mixed:=_selected==0
    for i in (2 if mixed else 1):
        var style:=Model.finish(Stores.standard(b.craft,i==1) if mixed else _selected)
        var source:=Rect2((style%4)*512,(style/4)*128,512,128)
        var width:=span*.58 if mixed else span
        var center:=mid+(i-.5)*span*.31 if mixed else mid
        var y_pos:=top+123.+(i-.5)*66. if mixed else top+123.
        s.draw_texture_rect_region(ART,Rect2(center-width*.5,y_pos-width*.125,width,width*.25),source)
    s.txt(cursor,top+228.,Stores.title(_selected),25,b.WHITE,790,true,inner)
    var info:=_hints(_selected)
    b.label(cursor,top+263.,info[0],b.HOT,18,inner)
    var font:Font=s._font(520,false)
    var pt:=17 if inner>=390. else 16
    s.draw_multiline_string(font,Vector2(cursor,top+295.),info[1],HORIZONTAL_ALIGNMENT_LEFT,inner,pt,4,b.ICE)
    var auto_lock:=Stores.reach(_selected)
    b.label(cursor,top+416.,"ИК и РЛ по очереди" if _selected==0 else "До %.2f км   /   захват 1,5 с"%(auto_lock*.001) if auto_lock>0. else "Без автоматического захвата",b.SKY,16,inner)
    b._key(Rect2(right,top+464.,side,58.),"apply","ГОТОВО" if _selected==_installed else "УСТАНОВИТЬ",true,20)
