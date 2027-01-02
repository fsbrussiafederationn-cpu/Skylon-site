extends RefCounted
## Compact editors. Region / weather / goals use fixed catalogues; imports
## contain only numbers. No custom scripts, paths or executable resources.
const Mission=preload("res://sortie/scenario.gd")
const Place=preload("res://sortie/district.gd")
const Regions=preload("res://maps/registry.gd")
const Climate=preload("res://weather/scenarios.gd")
const Rules=preload("res://systems/match_rules.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Books=preload("res://career/profiles.gd")
const STAMP:="PZ-LOCATION-1"
const SECTIONS:=["КАМПАНИИ","СЦЕНАРИЙ","ЛОКАЦИЯ"]
const BLURBS:=[
    "Патрульная летающая лодка ищет пропавший экипаж.",
    "Проведи тяжёлый самолёт через воздушный коридор.",
    "От дежурства над островами до посадки с гаком."]
var _panel:WeakRef
var panel:
    get:return _panel.get_ref() if _panel else null
var s
var g
var plan
var page:=0
var series:=0
var slot:=0
var map_slot:=0
var brush:=1
var cells:=Place.blank()
var level:=0
var cfg:Dictionary
var message:=""
var dialog:FileDialog
var _width:=0.
var _x:=0.
var _y:=0.
var _body:=0.
var _side:=0.
var _confirm:=false
var _imported:={}
var _action:=""
var _route:=false
var _display_region:=-1
var _picture:Texture2D
var _waiting:=false

func setup(ui):
    _panel=weakref(ui)
    s=ui.s
    g=ui.g
    plan=g.sortie
    message=""
    _confirm=false
    _read()

func _read():
    cfg=Mission.checked(plan.data.editor.get(slot,{}))
    var map_data=plan.data.maps.get(map_slot,{})
    if not map_data is Dictionary:map_data={}
    cells=Place.clean(map_data.get("cells"))
    level=clampi(map_data.region,0,4) if map_data.get("region") is int else g.region

func _commit()->bool:
    if page==1:
        plan.data.editor[slot]=Mission.checked(cfg)
    if page==2:
        plan.data.maps[map_slot]={"region":level,"cells":cells.duplicate()}
    if g.save_state()!=OK:
        message="Не удалось сохранить. Проверь свободное место."
        return false
    return true

func back()->bool:
    if _confirm:
        _confirm=false
        return true
    if page!=0:
        page=0
        message=""
        return true
    return false

func _slot_key(x:float,y:float,w:float):
    var m:=(w-14.)/3.
    for i in 3:
        panel._key(Rect2(x+i*(m+7.),y,m,47.),"s"+str(i),("КАРТА  " if page==2 else "СЛОТ  ")+str(i+1),i==(map_slot if page==2 else slot),16)

func _map(origin:Vector2,region:int,terrain,route):
    if _display_region!=region:
        _display_region=region
        _picture=Regions.card(region)
    var w:=371.
    var step:=w/7.
    var rect:=Rect2(origin,Vector2.ONE*w)
    var extent:=_picture.get_size()
    var span:=extent*(Place.METRES*Place.N/Regions.WIDTH)
    s.draw_texture_rect_region(_picture,rect,Rect2((extent-span)*.5,span))
    s.draw_rect(rect,Color("07122068"))
    s.draw_rect(rect,Color("becfe4bb"),false,1.)
    for i in 49:
        var c:=Rect2(origin+Vector2(i%7,i/7)*step,Vector2.ONE*step)
        var at:=c.get_center()
        var id:int=terrain[i]
        s.draw_rect(c,Color("ddf3fe51"),false,1.)
        if id>0:
            s.draw_rect(c.grow(-3.),Color("0a1828b9"))
            s.ico(Place.SYMBOLS[id],at.x,at.y,24.,panel.ICE)
        if i in Place.BLOCKED:
            if i==24:s.ico("warehouse",at.x,at.y,24,panel.WHITE)
            elif page==2:s.draw_line(c.position+Vector2(7,7),c.end-Vector2(7,7),Color("bbcdde99"),1.1,true)
        if page==2 and i not in Place.BLOCKED or page==1 and cfg.type==0:
            s.zone("cell"+str(i),c)
        if route is Array and route.has(i):
            var j:int=route.find(i)
            if j>0:
                var other:int=route[j-1]
                var prev:=origin+(Vector2(other%7,other/7)+Vector2.ONE*.5)*step
                var delta:=(at-prev).normalized()*17.
                s.draw_line(prev+delta,at-delta,panel.HOT,2.,true)
            s.draw_circle(at,16.,Color("ffd190"),true,-1.,true)
            s.txt(c.position.x,at.y+6.,str(j+1),18,Color("172331"),850,false,step,panel.MID)

func paint():
    _x=panel.x
    _width=panel.w
    _y=panel.y+141.
    _side=clampf(_width*.224,236.,303.)
    _body=_x+_side+18.
    var span:float=panel.e-_body
    panel.slab(Rect2(_x,_y,_side,446.),"ВЫБОР РАЗДЕЛА")
    for j in 3:panel._key(Rect2(_x+12.,_y+56.+j*56.,_side-24.,49.),"page"+str(j),SECTIONS[j],page==j,17)
    panel.label(_x+20,_y+251,"ПРАКТИКА",panel.SKY,17)
    panel._key(Rect2(_x+12.,_y+264.,_side-24.,49.),"rescue","ДОТЯНУТЬ ДО ПОЛОСЫ",false,15)
    panel._key(Rect2(_x+12.,_y+321.,_side-24.,49.),"deck","ПАЛУБА   /   F-14A",false,16)
    panel._key(Rect2(_x+12.,_y+378.,_side-24.,49.),"water","ВОДА   /   PBY-5A",false,16)
    if page==0:_campaign(span)
    else:
        var last:=_body+389.
        var right:=span-389.
        _slot_key(last,_y,right)
        if page==1:_builder(last,right)
        else:_terrain(last,right)
    var help:=["Сюжеты по мотивам истории авиации. Условия зависят от предыдущего вылета.",
        "Нажми клетки, чтобы задать маршрут из 1–6 точек. Повторный тап убирает точку.",
        "Выбери инструмент и клетку. Перечёркнутые клетки защищают аэродромы."][page] as String
    if page==1 and cfg.type!=0:help="Параметры сохраняются в выбранном слоте."
    if message!="":help=message
    panel.label(_x+2.,_y+498.,help,panel.ICE,16,_width-320.)
    panel._key(Rect2(panel.e-296.,_y+466.,296.,58.),"fly",["НАЧАТЬ ГЛАВУ   »","ЗАПУСК   »","ПОЛЁТ НА КАРТЕ   »"][page],true,18)
    if _confirm:
        s.buttons.clear()
        s.draw_rect(Rect2(Vector2.ZERO,s.size),Color("030716d9"))
        var r:=Rect2(s.cx-307.,s.cy-119.,614.,238.)
        panel.slab(r,"ПОДТВЕРЖДЕНИЕ")
        panel.label(r.position.x,s.cy-11.,"Заменить содержимое карты %d?"%(map_slot+1) if _action=="import" else "Очистить карту %d?"%(map_slot+1),panel.WHITE,23,614.,panel.MID)
        panel._key(Rect2(r.position.x+20,s.cy+36.,273.,57.),"no","ОТМЕНА")
        panel._key(Rect2(s.cx+16.,s.cy+36.,273.,57.),"yes","ПОДТВЕРДИТЬ",true)

func _campaign(span:float):
    var cell:=(span-18.)/3.
    for n in 3:
        var id:int=Mission.MACHINES[n]
        var r:=Rect2(_body+n*(cell+9.),_y,cell,214.)
        var key:="epi"+str(n)
        s.zone(key,r)
        s.plate(r,key,n==series,true)
        s.shop.picture(s,Rect2(r.position.x+9,r.position.y+50,cell-18.,101.),id)
        var progress:=Mission.logbook(plan,n)
        s.txt(r.position.x+18,r.position.y+36.,Mission.CHAPTERS[n],19,panel.HOT if n==series else panel.WHITE,750,true,cell-30.)
        panel.label(r.position.x+19,r.end.y-40.,Fleet.NAMES[id]+"    /    "+str(progress.chapter)+" из 3",panel.ICE,16)
        for a in 3:s.draw_rect(Rect2(r.position.x+18.+a*(cell-36.)/3.,r.end.y-23.,(cell-45.)/3.,3.),panel.GREEN if a<progress.chapter else panel.LINE)
    var book:=Mission.logbook(plan,series)
    var chapter:=Mission.chapter(plan,series)
    panel.slab(Rect2(_body,_y+231,span,215.),"ГЛАВА %02d   /   "%(chapter.chapter+1)+chapter.title.to_upper())
    panel.label(_body+21,_y+304.,BLURBS[series],panel.WHITE,19,span-40.)
    panel.label(_body+21,_y+345.,Mission.TYPES[chapter.type]+"    /    "+Regions.NAMES[chapter.region]+"    /    "+Climate.NAMES[chapter.weather],panel.SKY,18,span-45.)
    var id:int=Mission.MACHINES[series]
    var desc:String="Для участия нужен "+Fleet.NAMES[id]+". Нажми «Начать главу», чтобы открыть его в магазине." if not g.owns_vehicle(id) else "Серия завершена. Заключительная глава доступна для повторения." if book.chapter==3 else "Повторная попытка   ·   условия смягчены" if book.tries>1 else "Борт готов к вылету"
    panel.label(_body+21,_y+405.,desc,panel.MUTED,16,span-42.)

func _active_location()->Dictionary:
    var location=plan.data.maps.get(cfg.district)
    if cfg.district<0 or not location is Dictionary or not location.get("region") is int:return {}
    return {"region":clampi(location.region,0,4),"cells":Place.clean(location.get("cells"))}

func _builder(left:float,span:float):
    var loc:=_active_location()
    var sea:bool=cfg.type in [3,4]
    var local:bool=not sea and not loc.is_empty()
    var region:int=3 if sea else loc.region if local else cfg.region
    _map(Vector2(_body,_y),region,loc.cells if local else Place.blank(),cfg.points if cfg.type==0 else null)
    panel.label(_body+3,_y+403.,"Маршрут   /   %d из 6"%cfg.points.size() if cfg.type==0 else "Район   /   "+Regions.NAMES[region],panel.ICE,17,367.)
    panel.label(_body+3,_y+432.,"Центральный сектор   ·   27,3 × 27,3 км",panel.MUTED,16,367.)
    var labels:=["Цель","Регион","Своя карта","Погода","Старт","Лимит","Условие"]
    var ids:=["type","region","district","weather","spawn","limit","goal"]
    var goal:String=[str(cfg.points.size())+" точек",str(cfg.goal)+" побед",Mission.LANDS[cfg.place],"Гак","На воде","Без цели"][cfg.type]
    var values:=[Mission.TYPES[cfg.type],Regions.NAMES[region],("Карта "+str(cfg.district+1)) if local else "Нет",Climate.NAMES[cfg.weather],"На заходе" if sea else g.START_LABELS[cfg.spawn] if cfg.type!=1 else Rules.GRADES[cfg.grade],"%d мин"%(Mission.DURATIONS[cfg.limit]/60) if cfg.limit>0 else "Без лимита",goal]
    if cfg.type==1:labels[4]="Соперник"
    for j in 7:
        var enabled:bool=j!=6 or cfg.type in [1,2]
        if sea and j in [1,2,4] or local and j==1:enabled=false
        panel._row(Rect2(left,_y+52.+j*56.,span,56.),ids[j],labels[j],values[j],false,enabled)

func _terrain(left:float,span:float):
    _map(Vector2(_body,_y),level,cells,null)
    panel.label(_body+2.,_y+404.,"Клетка   /   3,9 км   •   "+Regions.NAMES[level],panel.ICE,17)
    panel.label(_body+2.,_y+432.,"Рельеф, лес и постройки видны в полёте.",panel.MUTED,16,370.)
    panel._row(Rect2(left,_y+53.,span,56.),"biome","Основа",Regions.NAMES[level])
    var w:=(span-12.)*.5
    for i in 6:
        var r:=Rect2(left+(i%2)*(w+12.),_y+127.+(i/2)*62.,w,52.)
        panel._key(r,"brush"+str(i),Place.PALETTE[i],i==brush)
        s.ico(Place.SYMBOLS[i],r.position.x+27.,r.get_center().y,21.,panel.HOT if i==brush else panel.ICE)
    panel._key(Rect2(left,_y+324.,w,51.),"import","ИМПОРТ",false,16)
    panel._key(Rect2(left+w+12,_y+324.,w,51.),"export","ЭКСПОРТ",false,16)
    panel._key(Rect2(left,_y+388.,span,51.),"erase","ОЧИСТИТЬ КАРТУ",false,16)

func _change(k:String):
    match k:
        "type":cfg.type=(cfg.type+1)%6
        "region":cfg.region=(cfg.region+1)%5
        "weather":cfg.weather=(cfg.weather+1)%10
        "limit":cfg.limit=(cfg.limit+1)%Mission.DURATIONS.size()
        "goal":
            if cfg.type==1:cfg.goal=cfg.goal%10+1
            if cfg.type==2:cfg.place=(cfg.place+1)%3
        "spawn":
            if cfg.type==1:cfg.grade=(cfg.grade+1)%3
            else:cfg.spawn=(cfg.spawn+1)%7
        "district":
            var before:int=cfg.district
            for i in 4:
                cfg.district=posmod(cfg.district+2,4)-1
                if cfg.district<0 or not _active_location().is_empty():break
            if before<0 and cfg.district<0:message="Сначала заполни карту в разделе «Локация»."

func _start(input:Dictionary):
    var next:Dictionary=input.duplicate(true)
    var id:int=Mission.MACHINES[next.series] if next.has("series") else 13 if next.get("deck",false) else 16 if next.get("water",false) else panel.craft
    if next.get("rescue",false) and not Fleet.jet(id):id=1
    if not g.owns_vehicle(id):
        s.panel="hangar"
        s._click("shop")
        s.shop.inspect(s,id)
        return
    if g.vehicle_id()!=id:s._select(id)
    panel.craft=id
    Mission.start(g,next)

func tap(key:String):
    message=""
    if key=="no":
        _confirm=false
        return
    if key=="yes" and _confirm:
        _confirm=false
        if _action=="import":
            level=_imported.region
            cells=_imported.cells
        else:cells=Place.blank()
        _commit()
        return
    if key=="rescue":
        _start(Mission.recovery(g.region,g.weather))
        return
    if key in ["deck","water"]:
        _start(Mission.checked({"type":3 if key=="deck" else 4,"weather":0}))
        return
    if key=="fly":
        if page==0:_start(Mission.chapter(plan,series))
        elif page==1:
            var launch:=Mission.checked(cfg)
            var loc:=_active_location()
            if launch.district>=0 and not loc.is_empty():
                launch.region=loc.region
                launch.cells=loc.cells
            _start(launch)
        else:
            var layout:=Mission.checked({"type":5,"region":level,"spawn":1})
            layout.cells=cells.duplicate()
            _start(layout)
        return
    if key.begins_with("page"):
        page=int(key.right(1))
        _read()
        return
    if key.begins_with("epi"):
        series=int(key.right(1))
        return
    if key in ["s0","s1","s2"]:
        if page==1:slot=int(key.right(1))
        else:map_slot=int(key.right(1))
        _read()
        return
    if key.begins_with("cell"):
        var i:=int(key.trim_prefix("cell"))
        if i<0 or i>=49:return
        if page==1 and cfg.type==0:
            if cfg.points.has(i):
                if cfg.points.size()>1:cfg.points.erase(i)
                else:message="В маршруте нужна хотя бы одна точка."
            elif cfg.points.size()<6:cfg.points.append(i)
            else:message="Удали точку, чтобы добавить другую."
        elif page==2 and i not in Place.BLOCKED:cells[i]=brush
    elif page==1:_change(key)
    elif key.begins_with("brush"):brush=int(key.right(1))
    elif key=="biome":level=(level+1)%5
    elif key=="erase":
        _action="erase"
        _confirm=true
        return
    elif key in ["import","export"]:
        files(key=="export")
        return
    else:return
    _commit()

func send_to(path:String)->bool:
    var packet={"format":STAMP,"region":level,"cells":Array(cells)}
    var f=FileAccess.open(path,FileAccess.WRITE)
    if not f:return false
    var ok:=f.store_string(JSON.stringify(packet))
    f.close()
    return ok

func read_from(path:String)->bool:
    var f=FileAccess.open(path,FileAccess.READ)
    if not f or f.get_length()>8192:return false
    var obj=JSON.parse_string(f.get_as_text())
    f.close()
    if not obj is Dictionary or obj.get("format")!=STAMP or not obj.get("cells") is Array or obj.cells.size()!=49:return false
    if not obj.get("region") is float or obj.region not in [0.,1.,2.,3.,4.]:return false
    for code in obj.cells:
        if not code is float or not is_equal_approx(float(code),floorf(code)) or code<0 or code>5:return false
    _imported={"region":int(obj.region),"cells":Place.clean(obj.cells)}
    _action="import"
    _confirm=true
    return true

func files(saving:bool):
    if is_instance_valid(dialog):return
    dialog=FileDialog.new()
    var d:=dialog
    d.access=FileDialog.ACCESS_FILESYSTEM
    d.file_mode=FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
    d.use_native_dialog=DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
    d.title="Экспорт карты" if saving else "Импорт карты"
    d.add_filter("*.pzmap","Локация")
    d.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS) if d.use_native_dialog else ProjectSettings.globalize_path(Books.dir())
    if saving:d.current_file="location%d.pzmap"%(map_slot+1)
    d.file_selected.connect(func(path):
        if saving:message="Карта записана" if send_to(path) else "Не удалось записать файл"
        elif not read_from(path):message="Нужен файл .pzmap из игры"
        s._paint_requested=true
        d.queue_free())
    d.canceled.connect(d.queue_free)
    s.add_child(d)
    d.popup_centered_ratio(.88)
