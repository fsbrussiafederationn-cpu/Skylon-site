extends RefCounted
## Championship, display team and film desk. No network or real-time clock
## enters the race simulation. Only deliberately saved clips leave memory.
const Fleet=preload("res://fleet/catalog.gd")
const Cup=preload("res://traffic/championship.gd")
const Show=preload("res://traffic/airshow.gd")
const Library=preload("res://traffic/library.gd")
const Course=preload("res://flight/trial.gd")
const Wing=preload("res://traffic/wing.gd")
const FORMATS:=["Массовый","Раздельный"]
var g
var prefs:Dictionary={}
var race
var team
var _pending:=0
var _file:=0
var _sector:=0
var _delete_arm:=""

func ready():
    if not prefs.get("points") is Array or prefs.points.size()!=5:prefs.points=[0,0,0,0,0]
    for i in 5:prefs.points[i]=clampi(int(prefs.points[i]),0,10000)
    if not prefs.get("colors") is Array or prefs.colors.size()!=5:prefs.colors=[0,1,2,3,4]
    for i in 5:prefs.colors[i]=clampi(int(prefs.colors[i]),0,Show.TONES.size()-1)
    prefs.round=clampi(int(prefs.get("round",0)),0,Cup.Schedule.size())
    prefs.season=maxi(1,int(prefs.get("season",1)))
    prefs.place=clampi(int(prefs.get("place",1)),1,4)
    prefs.lead=clampi(int(prefs.get("lead",-1)),-1,3)
    prefs.last_lead=clampi(int(prefs.get("last_lead",0)),0,3)
    prefs.shape=clampi(int(prefs.get("shape",0)),0,3)
    prefs.format=clampi(int(prefs.get("format",0)),0,1)
    prefs.limit=clampi(int(prefs.get("limit",1)),0,3)

func cap()->int:
    return Library.BUDGET[prefs.get("limit",1)]

func _name(i:int)->String:
    return g.callsign if i==4 else Cup.Names[i]

func _course()->int:
    return Cup.Schedule[int(prefs.round)%Cup.Schedule.size()]

func pages()->Dictionary:
    var set_up:bool=g.phase=="menu"
    var done:bool=prefs.round>=Cup.Schedule.size()
    var name:String=Course.COURSES[_course()]
    var entries:={}
    var cup:=[
        ["","Сезон %d    /    Этап %d из %d"%[prefs.season,mini(prefs.round+1,4),4],"Финиш сезона" if done else name],
        ["format","Старт",FORMATS[prefs.format]],
        ["season" if set_up else "","Новый сезон" if done else "Кубок долины","Начать" if set_up else "Из ангара"],
        ["duel" if set_up else "","Дуэль   /   "+Cup.Names[Cup.neighbor(prefs)],"На время"],
        ["ghost","Копия личного рекорда","Вкл" if prefs.get("ghost",true) else "Выкл"],
        ["","До зелёного держи тягу","Фальстарт   +2 с"],
        ["","Соседняя вкладка","Очки и отсечки"]
    ]
    entries["Кубок долины"]=cup
    var ranking:=[]
    var rank:=0
    for i in Cup.ranks(prefs):
        rank+=1
        var style:String="Пилот" if i==4 else Cup.Styles[i]
        ranking.append(["","%d   /   %s"%[rank,_name(i)],"%s     %d очк."%[style,prefs.points[i]]])
    ranking.append(["","Личные кубки",str(prefs.get("cups",0))])
    entries["Таблица сезона"]=ranking
    if prefs.has("results") and prefs.get("table") is Dictionary and prefs.table.has(4):
        var table:Array=prefs.table[4]
        _sector=posmod(_sector,table.size())
        var results:=[["sector","Отсечка    %02d / %02d"%[_sector+1,table.size()],"От ворот   /   Итог"]]
        for pair in prefs.results:
            var id:int=pair[0]
            results.append(["",_name(id),"%.2f с     /     %.2f с"%[prefs.table[id][_sector],pair[1]]])
        results.append(["","Штраф   +%d с"%int(prefs.get("penalty",0.)),["","С общего старта","Личное время","Дуэль"][prefs.last_mode]])
        entries["Последний заезд"]=results
    var lead:int=prefs.lead
    var place:int=prefs.place
    var shape:int=prefs.shape
    if team:
        lead=team.lead
        place=team.place
        shape=team.shape
    var display:=[
        ["shape" if set_up else ("switch" if team else ""),"Перестроение" if team else "Строй",Show.SHAPES[shape]],
        ["lead" if set_up else ("transfer" if team else ""),"Ведущий","Я" if lead<0 else Wing.NAMES[lead]],
        ["place" if set_up else "","Моё место",Show.PLACES[place if lead>=0 else 0]],
        ["team" if set_up else ("cast" if team else ""),"Запустить авиашоу" if not team else "Лучшие ракурсы","Пять бортов" if not team else "Просмотреть"],
        ["","Разлёт веером","Над аэродромом"],
        ["","Синхронность группы","%d%%"%roundi(team.score if team else float(prefs.get("sync",0.)))],
        ["","В полёте коснись «Группа»","Выбери команду"]
    ]
    entries["Групповой пилотаж"]=display
    var plume:=[["smoke","Дым в авиашоу","Вкл" if prefs.get("smoke",true) else "Выкл"]]
    for i in 5:plume.append(["color"+str(i),"Мой борт" if i==0 else Wing.NAMES[i-1],Show.TONES[prefs.colors[i]]])
    entries["Цвета группы"]=plume
    var files:=Library.list_clips()
    var film:=[["limit","Место на устройстве","%.1f / %d МБ"%[Library.usage()/1048576.,cap()]]]
    if not files.is_empty():
        _file=posmod(_file,files.size())
        var selected:String=files[_file]
        var stamp:=int(selected.get_slice("-",0))+int(Time.get_time_zone_from_system().bias)*60
        var date:=Time.get_datetime_string_from_unix_time(stamp,true).left(16)
        var kind:=int(selected.get_basename().get_slice("-",2))
        film.append(["pick","Запись %d / %d"%[_file+1,files.size()],date])
        film.append(["watch" if set_up else "",Fleet.NAMES[kind] if kind>=0 and kind<Fleet.COUNT else "Неизвестный борт","Открыть" if set_up else "Из ангара"])
        film.append(["favorite","Избранное","Защищено" if selected.ends_with(".keep") else "Нет"])
        if selected.ends_with(".fly"):film.append(["delete","Удалить запись","Точно удалить?" if _delete_arm==selected else "Выбрать"])
    else:film.append(["","Пока нет сохранённых вылетов","Последние 45 с"])
    film.append(["","Для записи открой повтор","Инструменты → Сохранить"])
    film.append(["","Старые записи удаляются","Избранные остаются"])
    entries["Медиатека"]=film
    return entries

func choose(key:String,dir:int):
    if key!="delete":_delete_arm=""
    match key:
        "season","duel","team":
            if g.phase!="menu" or g.starting:return
            g.plus.close_panel()
            if key=="season" and prefs.round>=4:
                prefs.season+=1
                prefs.round=0
                prefs.points=[0,0,0,0,0]
            _pending=4 if key=="team" else 3 if key=="duel" else 1+int(prefs.format)
            g.slalom=_pending!=4
            g.range_mode=false
            g.free_flight=true
            g.mission=-1
            g.contract=-1
            if g.slalom:
                g.course=_course()
                g.region=0
            else:
                g.wing=1
                g.practice_start=1
            g.screen.panel="loading"
            g.launch()
        "format":prefs.format=1-int(prefs.format)
        "ghost":prefs.ghost=not prefs.get("ghost",true)
        "sector":_sector+=dir
        "shape":prefs.shape=posmod(prefs.shape+dir,4)
        "lead":
            prefs.lead=posmod(prefs.lead+1+dir,5)-1
            if prefs.lead>=0:prefs.last_lead=prefs.lead
        "place":
            if prefs.lead<0:prefs.lead=prefs.last_lead
            else:prefs.place=1+posmod(prefs.place-1+dir,4)
        "switch","transfer":
            if is_instance_valid(team):team.execute(4 if key=="switch" else 1)
        "cast":
            if is_instance_valid(team):
                g.plus.close_panel()
                g.screen._click("replay")
                g.screen.editor.highlights(team._best_time)
        "smoke":prefs.smoke=not prefs.get("smoke",true)
        "limit":
            var k:=posmod(prefs.limit+dir,Library.BUDGET.size())
            if Library.usage()>Library.BUDGET[k]*1048576:
                g.plus.message("Освободи место в медиатеке перед снижением лимита.")
            else:prefs.limit=k
        "pick":_file+=dir
        "watch","favorite","delete":
            var list:=Library.list_clips()
            if list.is_empty():return
            var f:String=list[posmod(_file,list.size())]
            if key=="favorite":
                if not Library.protect(f):g.plus.message("Не удалось обновить избранное.")
            elif key=="delete" and f.ends_with(".fly"):
                if _delete_arm==f:
                    if DirAccess.remove_absolute(Library.folder()+f)!=OK:g.plus.message("Файл недоступен.")
                    _delete_arm=""
                else:_delete_arm=f
            elif key=="watch" and g.phase=="menu":
                var data:=Library.read_clip(f)
                if data.is_empty():
                    g.plus.message("Запись повреждена или несовместима.")
                    return
                g.plus.close_panel()
                var s=g.screen
                var replay=load("res://flight/replay.gd").new()
                s.editor=replay
                replay.game=g
                replay.archive=data
                replay.closed.connect(s._layout_closed)
                s.add_child(replay)
                s.drag=-10
                s.queue_redraw()
        _:
            if key.begins_with("color"):
                var idx:=int(key.right(1))
                prefs.colors[idx]=posmod(prefs.colors[idx]+dir,Show.TONES.size())

func start():
    if is_instance_valid(g.trial):
        race=Cup.new()
        g.trial.add_child(race)
        race.setup(g,prefs,_pending if _pending in [1,2,3] else 0)
    elif _pending==4 and is_instance_valid(g.formation):
        g.player.air_start(g.kind,Vector3(0.,1260.,-4300.),PI)
        g.player.stability_assist=g.assist
        g.gear_down=g.kind==2
        g.altitude=g.player.position.y-g._ground(g.player.position)
        g.cam_frame=g.player.basis.get_rotation_quaternion()
        g.formation._join()
        team=Show.new()
        # Last child receives command touches ahead of the normal HUD.
        g.add_child(team)
        team.setup(g,prefs)
        g._follow(1.)
        team.direct_view(0.)
    _pending=0

func hold(dt:float)->bool:
    return is_instance_valid(race) and race.hold(dt)

func step(dt:float):
    if race:race.tick(dt)
    if team and team._called:
        team._called=false
        prefs.sync=team.score
        g.action("pause")
        if is_instance_valid(g.screen):
            g.screen._click("replay")
            g.screen.editor.highlights(team._best_time)

func end(win:bool):
    if is_instance_valid(race):race.finish(win)
    if team:prefs.sync=team.score

func stop():
    if g.starting and race and race.event>0 and (not g.trial.done or race.event==3):
        _pending=race.event
    if team:
        prefs.sync=team.score
        team.set_process_input(false)
        team.queue_free()
    race=null
    team=null

func draw(h):
    if race:race.draw(h)
    if team:team.draw(h)

func draw_cup():
    var s=g.screen
    if not is_instance_valid(s) or s.panel!="hangar" or is_instance_valid(s.editor) or not prefs.has("podium"):return
    var x:float=s.right-374.
    var y:=86.
    s.plate(Rect2(x,y,348.,122.),"",false,true)
    s.ico("trophy",x+27.,y+22.,27.,s.GOLD)
    s.txt(x+52.,y+28.,"КУБОК ДОЛИНЫ    /    ПОБЕДЫ   %d"%int(prefs.get("cups",0)),16,s.GOLD,700)
    for i in 3:
        var w:=105.
        var left:float=x+[121,11,231][i]
        var top:float=y+[64,79,91][i]
        var col:Color=[Color("e5ad5c"),Color("94a8c1"),Color("be855e")][i]
        s.draw_rect(Rect2(left,top,w,y+113.-top),Color(col,.24))
        s.draw_rect(Rect2(left,top,w,2.),col)
        var id:int=prefs.podium[i]
        s.txt(left,top-5.,_name(id).left(10),15,s.WHITE,620,false,w,s.ALIGN)
        s.txt(left,top+17.,str(i+1),16,col,700,false,w,s.ALIGN)
