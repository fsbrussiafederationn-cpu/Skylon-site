extends RefCounted
## Same logical canvas, input zones and slanted cards as the flight planner.
const Plan=preload("res://sortie/plan.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Deck=preload("res://lobby/deck.gd")
const Metal=preload("res://lobby/metal.gd")
const Systems=preload("res://sortie/systems.gd")
const InFlight=preload("res://sortie/live.gd")
const Finish=preload("res://sortie/finish.gd")
const WHITE:=Color("eef4fc")
const SKY:=Color("bfd8e8")
const MUTED:=Color("a7b9cc")
const ICE:=Color("d4e4f6")
const HOT:=Color("eeb979")
const GREEN:=Color("9dcdba")
const RED:=Color("ff9379")
const FILL:=Color("131d26ed")
const LINE:=Color("adc7e62d")
const MID:=HORIZONTAL_ALIGNMENT_CENTER
const END:=HORIZONTAL_ALIGNMENT_RIGHT
const TABS:=["ОСНАЩЕНИЕ","СИСТЕМЫ","ЭКИПАЖ","РАЗВИТИЕ","ВНЕШНИЙ ВИД","ЗАДАНИЯ"]
const LIVE:=["СОСТОЯНИЕ","УПРАВЛЕНИЕ"]
const DESC:=["Три пары подвесок","Внешние баки вместо крайней пары","Облегчённый вариант"]
var from:=""
var craft:=0
var branch:=0
var tab:=0
var s
var g
var plan
var airborne:=false
var config:Dictionary
var rack_view=preload("res://sortie/rack_picker.gd").new()
var finish:=Finish.new()
var missions
var x:=0.
var y:=0.
var w:=0.
var e:=0.
var status:=""
var _selected:=0
var _toggle:=true
var _last_message:=""
var _back_to_flight:=false
var _pending:=""
var _current_pos:=-1

func open(host,initial:=0,direct:=false):
    s=host
    g=s.game
    plan=g.sortie
    rack_view.visible=false
    from=s.panel
    airborne=g.phase!="menu"
    _back_to_flight=direct
    craft=s.deck.craft if from=="plan" else g.vehicle_id()
    if not airborne and g.vehicle_id()!=craft:s._select(craft)
    branch=plan.branch(craft)
    config=plan.active if airborne else plan.preset(craft)
    _selected=craft
    tab=initial
    status=""
    _pending=""
    finish.close()
    finish.info=""
    s.panel="ops"
    s.hover=""
    s._paint_requested=true
    if not airborne:
        if s.display_plane.wing:s.display_plane.wing.load_plan(craft,config)
        if tab==5:open_tasks()

func close():
    finish.close()
    if airborne:
        if _back_to_flight:
            s.panel="pause"
            g.resume()
        else:s.panel="pause"
        return
    if from=="plan":s.deck.craft=craft
    s.panel=from
    s._select(craft)
    s._paint_requested=true
    g.save_state()

func back():
    if rack_view.visible:
        rack_view.visible=false
        s._paint_requested=true
        return
    if _pending!="":
        _pending=""
        return
    if tab==5 and missions and missions.back():return
    close()

func open_tasks():
    if not missions:missions=load("res://sortie/tasks.gd").new()
    missions.setup(self)

func _key(r:Rect2,k:String,t:String,lit:=false,pt:=18,enabled:=true):
    if enabled:s.zone(k,r)
    var action:=lit and k in ["ops_done","start","yes","pick","apply","launch","run"]
    if action:Metal.draw(s,r,true,s.down==k)
    elif k.begins_with("pair"):
        s.draw_rect(r,Color("273b49") if lit else Color("1a2732"))
        if lit:s.ico("check",r.position.x+17.,r.get_center().y,17.,HOT)
    else:Deck.panel(s,r,lit,s.down==k,false,9.,5.)
    var ink:=Color("161d22") if action else HOT if lit else WHITE if enabled else Color("8291a3")
    s.txt(r.position.x,r.get_center().y+pt*.34,t,pt,ink,710,true,r.size.x,MID)

func label(px:float,py:float,text:String,col:=MUTED,sz:=17,span:=-1.,align:=HORIZONTAL_ALIGNMENT_LEFT):
    s.txt(px,py,text,sz,col,590,false,span,align)

func slab(r:Rect2,heading:String):
    s.draw_rect(r,FILL)
    s.draw_line(r.position+Vector2(18.,49.),Vector2(r.end.x-18.,r.position.y+49.),LINE)
    s.txt(r.position.x+20.,r.position.y+32.,heading,18,ICE,730,true,r.size.x-40.)

func _row(r:Rect2,k:String,a:String,b:String,on:=false,enabled:=true):
    if enabled:s.zone(k,r)
    if s.down==k or s.hover==k:s.draw_rect(r,Color("26384ae0"))
    var size:=r.size.x
    var yy:=r.get_center().y+6.
    label(r.position.x+19.,yy,a,WHITE if enabled else MUTED,18,size*.53)
    label(r.position.x+size*.43,yy,b,HOT if on else SKY if enabled else MUTED,17,size*.57-43.,END)
    if enabled:s.ico("chevron-right",r.end.x-21.,yy-6.,16,MUTED)
    s.draw_line(Vector2(r.position.x+18,r.end.y),r.end-Vector2(18,0),LINE)

func paint():
    w=minf(1420.,s.right-s.left-56.)
    x=(s.left+s.right-w)*.5
    e=x+w
    y=s.cy-330.
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("060d16fa"))
    s.fade(Rect2(0,0,s.w,s.h*.76),Color("1a2732e8"),Color("0a101600"))
    if rack_view.visible:
        rack_view.paint(self)
        return
    _key(Rect2(x,y,122,53),"ops_back","‹   НАЗАД")
    s.txt(x+149.,y+37.,("БОРТОВЫЕ СИСТЕМЫ" if airborne else "АНГАР") + "    /    "+Fleet.NAMES[craft].to_upper(),30,WHITE,830,true,w-450.)
    s.txt(e-240.,y+35.,("%d%%   /   БАК"%roundi(g.dynamics.fuel*100.) if airborne else s.shop.amount(g.gold)+"  G"),23,HOT,720,true,240,END)
    var tabs:Array=LIVE if airborne else TABS
    var sw:float=w/tabs.size()
    for i in tabs.size():
        var z:=x+sw*i
        var btn:=Rect2(z,y+67.,sw,55.)
        s.zone("opstab"+str(i),btn)
        if tab==i:
            s.draw_rect(Rect2(z+10.,btn.end.y-3.,sw-20.,3.),HOT)
        s.txt(z,y+102.,tabs[i],19 if sw>180. else 16,HOT if i==tab else MUTED,735,true,sw,MID)
    s.draw_line(Vector2(x,y+122.),Vector2(e,y+122.),LINE)
    if airborne:_live()
    else:
        match tab:
            0:_kit()
            1:_systems()
            2:_training()
            3:_research()
            4:_appearance()
            5:
                if missions:missions.paint()
    if tab!=5 or airborne:
        var msg:=status
        if tab==4 and finish.info!="":msg=finish.info
        if msg=="":
            if airborne:msg="Симуляция на паузе. Выбери действие и вернись в полёт."
            else:msg=["Изменения сохраняются в выбранном наборе.","Выбранные настройки применятся со следующего вылета.","Экипаж общий. Модули принадлежат конкретному борту.","Летай на технике ветки, чтобы открывать улучшения и скидки.","Поверни модель пальцем. Файлы окраски хранятся на устройстве."][tab]
        label(x+3,y+642.,msg,ICE,17,w-315.)
        _key(Rect2(e-284.,y+607.,284.,58.),"ops_done","В ПОЛЁТ" if airborne else "К ВЫЛЕТУ   »" if from=="plan" else "ГОТОВО",true,20)
    if _pending!="":_confirm()

func _kit():
    var ww:=(w-24.)*.515
    var rx:=x+ww+24.
    var side:=e-rx
    var a:=y+143.
    var ok:=Fleet.jet(craft)
    var ground:=Fleet.bomber(craft)
    var slot:int=plan.slot(craft)
    var tw:=(ww-16.)/3.
    for i in 3:_key(Rect2(x+i*(tw+8.),a,tw,52.),"slot"+str(i),Plan.LABELS[i].to_upper(),i==slot)
    slab(Rect2(x,a+68.,ww,374.),"01    /    "+("ПОДВЕСКИ" if ok else "СНАРЯЖЕНИЕ"))
    var n:int=Plan.count_slots(config.hardpoints)
    for i in 3:
        var rect:=Rect2(x+16.+i*(ww-32.)/3.,a+128.,(ww-32.)/3.-5.,52.)
        var on:bool=bool(config.hardpoints&(1<<i))
        var text:String=["Внутр.","Средняя","Внешняя"][i]
        if i==2 and config.tanks:text="Баки"
        elif ok:text+="   × "+("2" if on else "0")
        _key(rect,"pair"+str(i),text,on,17,ok)
    var carrier:=ok and n>0 or Fleet.rotor(craft)
    var rack:="Ракеты    /    "+str(n) if ok else "Блок    /    60" if Fleet.rotor(craft) else "Подвесные ракеты"
    var kind:=0 if config.seek==2 and config.round_id==0 else Plan.Stores.resolve(craft,config)
    _row(Rect2(x,a+195.,ww,57.),"seek",rack,Plan.Stores.title(kind) if carrier else "Нет",carrier,carrier)
    _row(Rect2(x,a+252.,ww,57.),"belt","Лента   /   %d шт."%Fleet.PULSE[craft][0],Plan.BELTS[config.belt])
    _row(Rect2(x,a+309.,ww,57.),"fuel","Заправка","%d%%"%roundi(Systems.TANKS[config.fuel]*100.))
    _row(Rect2(x,a+366.,ww,57.),"tanks","Подвесные баки","+32%" if config.tanks else "Нет" if ok else "Недоступны",config.tanks==1,ok)
    slab(Rect2(rx,a,side,442.),"02    /    ВОЕННЫЕ БАЗЫ" if ground else "02    /    ЛЁТНЫЕ ДАННЫЕ")
    if ground:
        for i in 3:
            var r:=Rect2(rx+18.,a+57.+i*88.,side-36.,74.)
            var key:="fab"+str(i)
            s.zone(key,r)
            var hot:bool=i==config.fab
            Deck.panel(s,r,hot,s.down==key,false,8.,6.)
            s.txt(r.position.x+22,r.position.y+31,Plan.FAB[i],23,HOT if hot else WHITE,810,true)
            label(r.position.x+22,r.position.y+57.,["¼ базы    /    −90 км/ч","½ базы    /    −400 км/ч","База целиком    /    большой взрыв"][i],ICE,16,r.size.x-144.)
            label(r.end.x-112.,r.position.y+44.,"× "+str(Plan.STOCK[i]),HOT if hot else SKY,27,84.,END)
        label(rx+24.,a+351.,"20 баз    /    Превосходство ×%d"%Plan.MIXED[config.fab],WHITE,18,side-45.)
        label(rx+24.,a+382.,"Для пополнения вернись домой и остановись.",MUTED,16,side-45.)
        label(rx+24.,a+409.,"В бою нажми на боезапас для выбора ФАБ.",MUTED,16,side-45.)
    else:
        s.shop.picture(s,Rect2(rx+30,a+45,side-60,225.),craft)
        _row(Rect2(rx,a+288,side,60),"","Макс. скорость","%s км/ч"%Fleet.TOP_KMH[craft],false,false)
        _row(Rect2(rx,a+348,side,60),"","Крейсерская","%s км/ч"%Fleet.CRUISE_KMH[craft],false,false)

func _systems():
    var ww:=(w-24.)*.5
    var rx:=x+ww+24.
    var a:=y+143.
    var jet:=Fleet.jet(craft)
    slab(Rect2(x,a,ww,442.),"01    /    ОБЗОР И УПРАВЛЕНИЕ")
    slab(Rect2(rx,a,ww,442.),"02    /    ПРИБОРЫ")
    _row(Rect2(x,a+52,ww,62),"view","Режим камеры",Plan.VIEWS[plan.data.strict])
    _row(Rect2(x,a+114,ww,62),"steer","Пилотирование","Ручка" if Fleet.rotor(craft) else Plan.MODES[plan.data.steer],false,not Fleet.rotor(craft))
    _row(Rect2(x,a+176,ww,62),"motion","Гироскоп VR",["Выкл.","Обычный","Быстрый"][plan.data.motion])
    _row(Rect2(x,a+238,ww,62),"ipd","Расстояние глаз","%d мм"%plan.data.ipd)
    _row(Rect2(x,a+300,ww,62),"wear","Срыв механизации","Вкл." if plan.data.wear else "Выкл.",plan.data.wear)
    _row(Rect2(x,a+362,ww,62),"realism","Условия полёта",Plan.REALISM[plan.data.realism],plan.data.realism>0)
    _row(Rect2(rx,a+52,ww,62),"radar","Режим РЛС",InFlight.RADARS[config.radar] if craft in InFlight.Awareness.EQUIPPED else "Нет РЛС",false,craft in InFlight.Awareness.EQUIPPED)
    _row(Rect2(rx,a+114,ww,62),"visor","Нашлемный прицел","Вкл." if config.visor else "Выкл." if jet else "Недоступен",config.visor==1,jet)
    _row(Rect2(rx,a+176,ww,62),"counter","Помехи",InFlight.DEFENCE[config.counter])
    _row(Rect2(rx,a+238,ww,62),"","Оптика","ПНВ и тепловизор" if craft in [0,3,4,12,13] else "ПНВ",false,false)
    _row(Rect2(rx,a+300,ww,62),"","Парашют","Установлен" if craft in [1,11,12] else "Нет",false,false)
    label(rx+19,a+407,"В полёте открой меню «Борт» для переключения.",MUTED,16,ww-35)

func _training():
    var ww:=(w-22.)*.5
    for group in 2:
        var rx:=x+group*(ww+22.)
        var a:=y+143.
        var titles:Array=Plan.SKILLS if group==0 else Plan.MODULES
        var levels:Array=plan.data.skills if group==0 else plan.modules(craft)
        slab(Rect2(rx,a,ww,442.),"01    /    ЭКИПАЖ" if group==0 else "02    /    МОДУЛИ    ·    "+Fleet.NAMES[craft])
        for j in titles.size():
            var lvl:int=levels[j]
            var y0:=a+55+j*91
            var cost:="МАКС." if lvl==3 else "%d G"%(Plan.SKILL_COST if group==0 else Plan.COST)[lvl]
            s.txt(rx+22.,y0+27,titles[j],20,WHITE,720,true,ww-216.)
            for m in 3:s.draw_rect(Rect2(rx+22.+m*56.,y0+39.,50.,4.),HOT if m<lvl else LINE)
            label(rx+22.,y0+65.,[["Уменьшает затемнение при перегрузках","Ускоряет ремонт и подвоз бомб","Улучшает работу турели B-17G"],["Повышает тягу и отклик","Снижает урон по внутренним узлам","Ускоряет крен и тангаж","Сокращает потери топлива"]][group][j],MUTED,15,ww-184.)
            _key(Rect2(rx+ww-153.,y0+8.,133.,54.),("skill" if group==0 else "module")+str(j),cost,lvl<3,17,lvl<3)
        if group==0:
            label(rx+22.,a+383.,"Улучшение действует на все машины.",SKY,17)
            label(rx+22.,a+410.,"Каждый навык имеет три уровня.",MUTED,16)

func _research():
    var side:=minf(338.,w*.28)
    var a:=y+143.
    slab(Rect2(x,a,side,442.),"КОНСТРУКТОРСКИЕ ШКОЛЫ")
    for j in 4:
        var r:=Rect2(x+13.,a+56.+j*89.,side-26.,76.)
        var key:="branch"+str(j)
        s.zone(key,r)
        Deck.panel(s,r,j==branch,s.down==key,false,8.,6.)
        label(x+34.,r.position.y+32.,Plan.TECH[j],HOT if j==branch else WHITE,18)
        label(x+34.,r.position.y+56.,str(plan.research_value(j))+" очков",SKY,16)
    var left:=x+side+23.
    var span:=e-left
    var row:Array=Plan.TREE[branch]
    var tw:=(span-24.)/3.
    var value:int=plan.research_value(branch)
    for i in row.size():
        var id:int=row[i]
        var r:=Rect2(left+(i%3)*(tw+12.),a+(i/3)*149.,tw,141.)
        var key:="tree"+str(id)
        s.zone(key,r)
        var purchased:bool=g.owns_vehicle(id)
        var gate:int=plan.gate(id)
        var pct:=minf(1.,float(value)/gate)
        s.plate(r,key,_selected==id,true)
        s.shop.picture(s,Rect2(r.position.x+9,r.position.y+19,tw-18.,81.),id)
        s.txt(r.position.x+16,r.position.y+27,Fleet.NAMES[id],19,WHITE,740,true)
        label(r.position.x+15.,r.end.y-22.,"В ангаре" if purchased else "Скидка   ·   "+s.shop.amount(plan.price(id))+" G" if pct>=1. else "%d / %d очков"%[value,gate],GREEN if purchased else HOT,16,tw-24.)
        s.draw_rect(Rect2(r.position.x+14,r.end.y-12.,tw-28.,3.),LINE)
        s.draw_rect(Rect2(r.position.x+14,r.end.y-12.,(tw-28.)*pct,3.),SKY)
    if row.size()<7:
        label(left+6.,a+344.,"За вылеты начисляются очки текущей ветки.",WHITE,19)
        label(left+6.,a+378.,"Открой скидку 2 500 G и новые уровни модернизации.",MUTED,17)
        label(left+6.,a+411.,"Нажми карточку для выбора борта или пробного вылета.",SKY,17)

func _appearance():
    var left:=w*.64
    var a:=y+143.
    var rx:=x+left+20.
    var ww:=e-rx
    slab(Rect2(x,a,left,442.),"ВИЗУАЛИЗАЦИЯ   /   "+("ВНУТРЕННИЕ УЗЛЫ" if finish.focuses else "ЛИВРЕЯ"))
    var rect:=Rect2(x+11.,a+51,left-22.,319.)
    var dims:=Vector2(rect.size.x,rect.size.x*.426)
    var frame:=Rect2(rect.get_center()-dims*.5,dims)
    if finish.focuses:
        for i in 11:
            var h:=rect.get_center().y+(i-5)*27.
            s.draw_line(Vector2(rect.position.x+12,h),Vector2(rect.end.x-12,h),Color("8da8bd12"))
        for j in range(1,int((rect.size.x-24.)/27.)):
            var v:=rect.position.x+12+j*27.
            s.draw_line(Vector2(v,rect.position.y+24.),Vector2(v,rect.end.y-24.),Color("8da8bd12"))
    s.draw_texture_rect(s.stage.get_texture(),frame,false)
    if finish.focuses and finish.modules.size()>finish.selected:
        var part:MeshInstance3D=finish.modules[finish.selected]
        var centre:Vector3=part.global_transform*finish.anchors[finish.selected]
        var aim:Vector2=frame.position+s.orbit.unproject_position(centre)/Vector2(s.stage.size)*frame.size
        var px:float=clampf(aim.x+75.,rect.position.x+45.,rect.end.x-211.)
        var py:float=rect.position.y+43.
        var text:String="%02d   "%(finish.selected+1)+Finish.NAMES[finish.selected]
        if rect.has_point(aim):
            s.draw_polyline(PackedVector2Array([aim,Vector2(px-10.,py+5.),Vector2(px+186.,py+5.)]),Color(HOT,.83),1.2,true)
            s.txt(px,py,text,16,HOT,690)
    _key(Rect2(x+18,a+372.,(left-46.)*.5,52.),"ray","РЕНТГЕН",finish.focuses)
    _key(Rect2(x+28+(left-46.)*.5,a+372.,(left-46.)*.5,52.),"paint_mode","КАМУФЛЯЖ",not finish.focuses)
    slab(Rect2(rx,a,ww,442.),"УЗЛЫ" if finish.focuses else "СВОЯ ОКРАСКА")
    if finish.focuses:
        for i in Finish.NAMES.size():
            var r:=Rect2(rx+12,a+56.+48*i,ww-24.,47.)
            s.zone("part"+str(i),r)
            var focused:=finish.selected==i
            if focused:
                s.draw_rect(r,Color("24313b"))
                s.draw_rect(Rect2(r.position,Vector2(2.,r.size.y)),HOT)
            var ink:=HOT if focused else ICE
            label(rx+32,r.get_center().y+6.,"%02d"%(i+1),ink if focused else MUTED,15)
            label(rx+79,r.get_center().y+6.,Finish.NAMES[i],ink,18,ww-100.)
        s.draw_line(Vector2(rx+20.,a+354.),Vector2(rx+ww-20.,a+354.),LINE)
        var help:String=Finish.NOTES[finish.selected]
        var line:=""
        var baseline:=a+377.
        for word in help.split(" "):
            if line!="" and s._font(590).get_string_size(line+" "+word,0,-1,16).x>ww-45.:
                label(rx+21.,baseline,line,MUTED,16)
                baseline+=21.
                line=""
            line+=(" " if line!="" else "")+word
        label(rx+21.,baseline,line,MUTED,16)
    else:
        label(rx+20,a+86.,"PNG или JPEG  ·  до 6 МБ",WHITE,19)
        label(rx+20,a+121.,"До 4096 пикселей по стороне",MUTED,16)
        label(rx+20,a+154.,"Оптимизация до 1024 пикселей",MUTED,16)
        _key(Rect2(rx+19.,a+211.,ww-38.,62.),"pick","ВЫБРАТЬ ФАЙЛ",true)
        _key(Rect2(rx+19.,a+286.,ww-38.,62.),"clear","ШТАТНАЯ ОКРАСКА")
        label(rx+20,a+397.,"Личная" if Finish.exists(g,craft) else "Заводская",GREEN,18)

func _live():
    var b=plan.live
    var u=b.health
    var r=b.rig
    var a:=y+143.
    var ww:=(w-22.)*.5
    var rx:=x+ww+22.
    if tab==0:
        slab(Rect2(x,a,ww,442.),"ВНУТРЕННИЕ УЗЛЫ")
        slab(Rect2(rx,a,ww,442.),"ОБСЛУЖИВАНИЕ")
        for i in Systems.NAMES.size():
            var at:=a+55.+i*72
            var value:float=u.parts[i]
            var tint:=RED if value<31. else HOT if value<71. else GREEN
            label(x+20.,at+26.,Systems.NAMES[i],WHITE,18)
            label(x+ww-140.,at+26.,"%d%%"%ceili(value),tint,19,116.,END)
            label(x+20.,at+50.,Systems.INFO[i],MUTED,15,ww-42.)
            s.draw_rect(Rect2(x+20.,at+61.,ww-40.,4.),LINE)
            s.draw_rect(Rect2(x+20.,at+61.,(ww-40.)*value*.01,4.),tint)
        _row(Rect2(rx,a+50.,ww,59.),"act_extinguish","Пожаротушение","ПОЖАР" if u.burning else "%d баллон"%u.extinguishers,u.burning,u.burning)
        _row(Rect2(rx,a+109.,ww,59.),"act_drain","Слив топлива","− 10%",false,g.player.airborne)
        _row(Rect2(rx,a+168.,ww,59.),"act_jettison","Сброс баков","+%d%%"%roundi(u.auxiliary*100.) if u._external else "Нет",false,u._external and g.player.airborne)
        _row(Rect2(rx,a+227.,ww,59.),"","Герметизация","%.0f с"%u.seal if u.leak>0. and u.seal>0. else "Утечка" if u.leak>0. else "Герметично",false,false)
        _row(Rect2(rx,a+286.,ww,59.),"","Шасси","Авария" if u.gear_fault else "Исправны",false,false)
        _row(Rect2(rx,a+345.,ww,59.),"","Закрылки","Сорваны" if u.flap_fault else "Исправны",false,false)
    else:
        slab(Rect2(x,a,ww,442.),"ПРИБОРЫ И НАБЛЮДЕНИЕ")
        slab(Rect2(rx,a,ww,442.),"МЕХАНИЗАЦИЯ")
        _row(Rect2(x,a+54,ww,61),"act_radar","Радар",InFlight.RADARS[config.radar] if b.sensors.equipment() else "Нет РЛС",false,g.traffic!=null and b.sensors.equipment() and not u._jammed)
        _row(Rect2(x,a+115,ww,61),"act_visor","Нашлемный прицел","Вкл." if config.visor else "Выкл.",config.visor==1,Fleet.jet(craft))
        _row(Rect2(x,a+176,ww,61),"act_optic","Оптика",Plan.OPTICS[b.eyes.glasses],false,not u._jammed)
        _row(Rect2(x,a+237,ww,61),"act_counter","Помехи",InFlight.DEFENCE[config.counter],false,g.traffic!=null)
        _row(Rect2(x,a+298,ww,61),"","ЛТЦ  /  диполи","%d  /  %d"%[b.thermal,b.chaff],false,false)
        _row(Rect2(x,a+359,ww,61),"act_camera","Камера","По центру" if b.eyes.strict else "Сменить вид")
        var opt:=[]
        if craft==13:
            opt=[["wing","Крыло",["Авто","Развёрнуто","Стреловидное"][r.model.manual_sweep+1]],["hook","Посадочный гак","Выпущен" if r.hook_down else "Убран"]]
        elif craft==14:opt=[["vector","Вектор тяги","Висение" if r.vector_mode else "Полёт"]]
        elif craft==15:opt=[["turret","Бортовой стрелок","Вкл." if r.turret_enabled else "Выкл."]]
        if r.chute:opt.append(["chute","Парашют","Сбросить" if r.chute_open else "Использован" if r.chute_spent else "Выпустить"])
        if Fleet.retractable(craft):
            opt.append(["gear","Шасси","Выпущены" if g.gear_down else "Убраны"])
            opt.append(["flap","Закрылки","Выпущены" if g.flap_down else "Убраны"])
        for j in opt.size():_row(Rect2(rx,a+54+j*64,ww,64),"act_"+opt[j][0],opt[j][1],opt[j][2])
        label(rx+20,a+364.,"Доступные узлы зависят от борта.",MUTED,17)
        label(rx+20,a+401.,"Камера    /    "+Plan.VIEWS[config.view],SKY,17)

func _confirm():
    var crew:=_pending.begins_with("skill")
    var i:=int(_pending.right(1))
    var old:int=plan.data.skills[i] if crew else plan.modules(craft)[i]
    s.buttons.clear()
    s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("020713dc"))
    var rect:=Rect2(s.cx-290.,s.cy-134.,580.,268.)
    slab(rect,"ПОДТВЕРЖДЕНИЕ  /  "+("ЭКИПАЖ" if crew else Fleet.NAMES[craft]))
    var t:String=(Plan.SKILLS if crew else Plan.MODULES)[i]
    var cost:int=(Plan.SKILL_COST if crew else Plan.COST)[mini(old,2)]
    s.txt(rect.position.x,s.cy-32.,t+"   •   УР. "+str(old+1),28,WHITE,750,true,580,MID)
    label(rect.position.x,s.cy+9.,"Списать %d G   /   баланс %d G"%[cost,g.gold],ICE,18,580.,MID)
    _key(Rect2(rect.position.x+23.,s.cy+44.,252.,63.),"decline","ОТМЕНА")
    _key(Rect2(s.cx+15.,s.cy+44.,252.,63.),"buy_op","УЛУЧШИТЬ",true)

func tap(key:String):
    status=""
    s._paint_requested=true
    if key in ["ops_back","back","done"]:
        back()
        return
    if rack_view.visible:
        rack_view.tap(self,key)
        return
    if key=="ops_done":
        if airborne:
            s.panel="pause"
            g.resume()
        else:close()
        return
    if key.begins_with("opstab"):
        finish.close()
        tab=int(key.right(1))
        if not airborne and tab==5:open_tasks()
        return
    if airborne:
        if key.begins_with("act_"):
            var act:=key.trim_prefix("act_")
            var stays:=act in ["optic","visor","radar","counter","turret","wing"]
            if stays:
                plan.live.action(act)
                status=g.notice_text
            else:
                g.resume()
                g.action(act)
        return
    if tab==5:
        missions.tap(key)
        return
    if key.begins_with("slot"):
        plan.set_slot(craft,int(key.right(1)))
        config=plan.preset(craft)
    elif key.begins_with("pair") and Fleet.jet(craft):
        var index:=int(key.right(1))
        if index==2 and config.tanks:config.tanks=0
        config.hardpoints^=1<<index
    elif key.begins_with("fab"):config.fab=int(key.right(1))
    elif key=="seek":
        if (Fleet.jet(craft) and config.hardpoints!=0) or Fleet.rotor(craft):rack_view.open(self)
        return
    elif key in ["fuel","belt","visor","counter","radar","tanks"]:
        config[key]=(config[key]+1)%(Plan.LIMITS[key]+1)
        if key=="tanks":
            if config.tanks:config.hardpoints&=3
            else:config.hardpoints|=4
    elif key=="view":plan.data.strict=(plan.data.strict+1)%3
    elif key=="steer":plan.data.steer=1-plan.data.steer
    elif key=="motion":plan.data.motion=(plan.data.motion+1)%3
    elif key=="ipd":plan.data.ipd=54+posmod(plan.data.ipd-54+2,22)
    elif key=="realism":plan.data.realism=(plan.data.realism+1)%3
    elif key=="wear":plan.data.wear=not plan.data.wear
    elif key.begins_with("skill") or key.begins_with("module"):
        _pending=key
        return
    elif key=="decline":_pending=""
    elif key=="buy_op" and _pending!="":
        status=plan.upgrade(g,_pending.begins_with("skill"),int(_pending.right(1)))
        _pending=""
        return
    elif key.begins_with("branch"):branch=int(key.right(1))
    elif key.begins_with("tree"):
        var id:=int(key.trim_prefix("tree"))
        if g.owns_vehicle(id):
            craft=id
            _selected=id
            s._select(id)
            config=plan.preset(id)
            if from=="plan":s.deck.craft=craft
            status="Выбран "+Fleet.NAMES[id]
        else:
            s.panel="hangar"
            s._click("shop")
            s.shop.inspect(s,id)
            return
    elif key=="ray":
        finish.info=""
        finish.xray(s.display_plane)
    elif key=="paint_mode":finish.close()
    elif key.begins_with("part"):finish.highlight(int(key.right(1)))
    elif key=="pick":
        finish.picker(s,craft)
        return
    elif key=="clear":
        plan.data.paint.erase(craft)
        finish.info="Возвращена заводская окраска"
        s._select(craft)
    if s.display_plane.wing:s.display_plane.wing.load_plan(craft,config)
    if g.save_state()!=OK:status="Изменения не сохранены. Проверь свободное место."
