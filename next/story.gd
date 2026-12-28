extends RefCounted
## Flight desk and locally saved arctic career. The original catalogue keeps
## its numeric save IDs. Northern expeditions live outside this table.
const C=preload("res://missions/catalog.gd")
const North=preload("res://missions/north.gd")
const Journal=preload("res://missions/journal.gd")
const CHAPTERS=["Перегон","Ледовая разведка","Северный ветер","Смена","Пустой причал","На рассвете","Дорога к станции","Лодка на льду","Сигнал в темноте"]
const WEATHER=[2,0,8,0,5,1,1,0,3]
const SAVED=["kind","region","free_flight","slalom","range_mode","practice_start","weather","contract","mission","course","simulation","wing"]
var g
var prefs:Dictionary={}
var training:=false
var active:=-1
var _pending:=-1
var _north:North
var _filter:=""
var _new:=false
var _selected:=0
var _route:Array=[]
var _in_queue:=false
var _next_queue:=false

var _logbook
var _records
var _resume:Dictionary={}
var _location:=0
var _base:=1

func _best(id:int)->bool:
    return id in prefs.get("done",[])

func _open(id:int)->bool:
    match id:
        0:return true
        1,2:return _best(0)
        3:return _best(1) and _best(2)
        4:return _best(3)
        5:return _best(4)
    return true

func _visible()->Array:
    var pinned:Array=[]
    var others:Array=[]
    for i in C.MISSIONS.size():
        if not C.unlocked(g.campaign,i):continue
        if _new and C.best(g.campaign,i)>0:continue
        if not _filter.is_empty() and not C.title(i).to_lower().replace("ё","е").contains(_filter.to_lower().replace("ё","е")):continue
        if i in prefs.get("favorites",[]):pinned.append(i)
        else:others.append(i)
    return pinned+others

func _route_names(orders:Array)->String:
    var names:=PackedStringArray()
    for i in orders:names.append("%02d"%(i+1))
    return "  /  ".join(names) if not names.is_empty() else "Пуста"

func _again_text()->String:
    var last:Dictionary=prefs.get("last",{})
    if last.is_empty():return "Нет записи"
    if last.get("airbridge",false):return "Boeing 1383 · "+C.REGIONS[last.region]
    if int(last.get("special",-1))>=0:return CHAPTERS[last.special]
    if last.mission>=0:return C.title(last.mission)
    var id:int=last.get("airframe",last.kind)
    if g.has_method("owns_vehicle") and g.owns_vehicle(id):
        return preload("res://fleet/catalog.gd").NAMES[id]+" · "+C.REGIONS[last.region]
    return g.NAMES[last.kind]+" · "+C.REGIONS[last.region]

func pages()->Dictionary:
    var polar:Array=[]
    for i in 6:
        var badge:String="Повторить" if _best(i) else "Вылет" if _open(i) else "Закрыто"
        if i==3 and _open(i):badge=["Мыс","Заря"][_location]+"  •  ‹ сменить"
        polar.append(["flight"+str(i) if _open(i) else "locked",("%02d   "%(i+1))+CHAPTERS[i],badge])
    polar.append(["diary","Дневник экспедиции","Фото • %d"%prefs.get("album",[]).size()])
    var rescue:Array=[]
    for i in range(6,9):
        rescue.append(["flight"+str(i),CHAPTERS[i],["Машина","Катер","Вертолёт"][i-6]])
    rescue.append(["report","Итоги поиска","Открыть карту" if prefs.has("result") else "Нет вылетов"])
    rescue.append(["town","«Смена» · первая доставка",["Мыс","Заря"][_location]])
    var fields:Array=prefs.get("fields",[])
    if not fields.is_empty():
        if _base not in fields:_base=fields[0]
        rescue.append(["field","Стоянка экспедиции",["Полюс","Новая Земля"][_base-1]])
        rescue.append(["ferry","Свободный полёт со стоянки","Cornhusker"])
    else:rescue.append(["","Открытие стоянок","Главы 02 и 03"])
    var found:=_visible()
    _selected=posmod(_selected,found.size()) if found else 0
    var i:int=found[_selected] if found else -1
    var pinned:bool=i in prefs.get("favorites",[])
    var route:Array=prefs.get("route",[])
    var idx:String="%d из %d"%[_selected+1,found.size()] if found else "Не найдено"
    var pick:String=C.title(i) if found else "Нет заданий"
    var desk:Array=[
        ["search","Поиск по названию",_filter if _filter else "Все разделы"],
        ["unplayed","Только непройденные","Да" if _new else "Нет"],
        ["pick",pick,idx],["fav","В начале каталога","Да" if pinned else "Закрепить"],
        ["play","Вылететь",pick],["append","В очередь","%d / 3"%route.size()],
        ["queue","Старт очереди",_route_names(route)]]
    var recent:Array=[["last","Повтор последнего вылета",_again_text()]]
    if prefs.has("checkpoint"):recent.append(["continue","Контрольная точка",prefs.checkpoint.title])
    for n in route.size():recent.append(["remove"+str(n),"%02d   %s"%[route[n]+1,C.title(route[n])],"Убрать"])
    recent.append(["","Очередь","Запуск во вкладке заданий"])
    if g.paused and is_instance_valid(g.director):
        recent.append(["rewind","Тренировка с начала этапа","Без награды"])
    return {"Полярная почта":polar, "Спасатели":rescue,"Задания":desk,"Серия вылетов":recent}

func choose(key:String,dir:int):
    if key=="locked":
        g.plus.message("Пройди предыдущие главы. После первой открываются две.")
        return
    if key=="diary" or key=="report":
        if key=="report" and not prefs.has("result"):
            g.plus.message("После поискового вылета здесь будет карта и время.")
            return
        _review(key=="report")
        return
    if key=="town" or key=="flight3" and dir<0:
        _location=1-_location
        g.plus.message("Первая доставка • "+["Мыс","Заря"][_location])
        return
    if key=="field":
        var fields:Array=prefs.get("fields",[])
        if fields:_base=fields[posmod(fields.find(_base)+dir,fields.size())]
        return
    if key=="rewind":
        if g.paused and is_instance_valid(g.director) and g.director.restart_step():
            training=true
            if _records==null:
                _records=g.records
                g.records=load("res://flight/records.gd").new()
                g.records.begin(g.kind)
                g.director._ace_roll=0
                g.director._ace_loop=0
            g.plus.close_panel()
            g.resume()
            g._say("Тренировка • без наград")
        return
    if key=="search":
        if dir<0:
            _filter=""
            _selected=0
        else:g.plus.ask("Поиск задания",_filter,func(s:String):
            _filter=s.strip_edges().left(24)
            _selected=0)
        return
    if key=="unplayed":
        _new=not _new
        _selected=0
        return
    var found:=_visible()
    var route:Array=prefs.get("route",[]).duplicate()
    if key=="pick":
        if found:_selected=posmod(_selected+dir,found.size())
        return
    if key.begins_with("remove"):
        var n:=key.right(1).to_int()
        if n<route.size():route.remove_at(n)
        prefs.route=route
        return
    if key in ["append","fav","play"]:
        if not found:return
        var id:int=found[posmod(_selected,found.size())]
        if key=="fav":
            var fav:Array=prefs.get("favorites",[]).duplicate()
            if id in fav:fav.erase(id)
            else:fav.append(id)
            prefs.favorites=fav
            _selected=_visible().find(id)
            return
        if key=="append":
            if route.size()<3:
                route.append(id)
                prefs.route=route
                g.plus.message("В очереди • "+_route_names(route))
            else:g.plus.message("Убрать задание можно в разделе «Серия вылетов».")
            return
    if g.phase!="menu":
        g.plus.message("Для нового вылета вернись в ангар.")
        return
    _in_queue=false
    _route.clear()
    _resume.clear()
    if key=="continue" and prefs.has("checkpoint"):
        var cp:Dictionary=prefs.checkpoint
        _restore_flight(cp.start)
        _pending=cp.start.special
        _location=cp.start.town
        _resume=cp.leg.duplicate(true)
        _in_queue=cp.get("in_queue",false)
        _route=cp.get("route",[]).duplicate()
    elif key.begins_with("flight"):
        var id:=key.right(1).to_int()
        if not _open(id):return
        _pending=id
        _configure()
        g.region=1
        g.kind=2
        g.weather=WEATHER[id]
        g.practice_start=5
    elif key=="ferry":
        if _base not in prefs.get("fields",[]):return
        _configure()
        g.region=1
        g.kind=2
        g.weather=0
        g.practice_start=4+_base
    elif key=="play" or key=="queue":
        if key=="queue":
            if not route:
                g.plus.message("Сначала выбери до трёх заданий.")
                return
            _route=route
            _in_queue=true
        _configure()
        g.mission=_route.pop_front() if _in_queue else found[posmod(_selected,found.size())]
    elif key=="last":
        var last:Dictionary=prefs.get("last",{})
        if last.is_empty():return
        _restore_flight(last)
        _pending=last.special
        _location=last.get("town",0)
    else:return
    g.plus.close_panel()
    g.launch(key=="last" and prefs.last.get("airbridge",false))

func _restore_flight(data:Dictionary):
    for k in SAVED:g.set(k,data[k])
    if g.has_method("owns_vehicle"):
        var id:int=data.get("airframe",g.kind)
        g.hangar_id=id if id>=3 and g.owns_vehicle(id) and preload("res://fleet/catalog.gd").slot(id)==g.kind else -1

func _configure():
    g.wing=0
    g.free_flight=true
    g.contract=-1
    g.slalom=false
    g.range_mode=false
    g.mission=-1
    g.practice_start=0

func again_label()->String:
    if _next_queue:return "ДАЛЕЕ  ›"
    if training:return "С НАЧАЛА"
    return "ЕЩЁ РАЗ"

func again():
    if _next_queue and _route:
        _configure()
        g.mission=_route.pop_front()
    elif active>=0:
        _pending=active
        _location=_north.town

func start():
    _next_queue=false
    training=false
    active=_pending
    _pending=-1
    var data={"special":active,"town":_location}
    for k in SAVED:data[k]=g.get(k)
    if g.has_method("vehicle_id"):data.airframe=g.vehicle_id()
    if g.get("escort"):data.airbridge=true
    prefs.last=data
    if g.get("escort"):return
    if g.director and not _resume.is_empty():
        if g.director.restore(_resume):g._say("Контрольная точка • этап %d"%(_resume.step+1))
        else:g._say("Вылет начат заново")
        _resume.clear()
    if g.region!=1:return
    if active<0:
        if _best(5):North.decorate(g,prefs.get("ending",0))
        return
    if active<6 and prefs.has("state"):
        g.condition.integrity.assign(prefs.state)
    _north=North.new()
    g.world.add_child(_north)
    _north.setup(g,active,_location,prefs)
    if not _resume.is_empty():
        _north.restore(_resume)
        _resume.clear()
        g._say("Экспедиция • контрольная точка")
    if _best(5) and active!=3:North.decorate(g,prefs.get("ending",0))

func suspend():
    if g.starting or g.phase in ["menu","end"] or training or not prefs.has("last"):return
    if not g.director and not is_instance_valid(_north):return
    var saved:Dictionary=g.director._checkpoint.duplicate(true) if g.director else _north.snapshot()
    var title:String=C.title(g.mission) if g.director else CHAPTERS[active]
    prefs.checkpoint={"start":prefs.last.duplicate(true),"leg":saved,"title":title,"route":_route.duplicate(),"in_queue":_in_queue}

func stop():
    if _records!=null:
        g.records=_records
        _records=null
    if not g.starting:
        _in_queue=false
        _route.clear()
    if is_instance_valid(_north):_north.mute()
    if is_instance_valid(_logbook):_logbook.queue_free()
    _north=null
    active=-1
    training=false
    _next_queue=false

func step(dt:float):
    if is_instance_valid(_north) and not g.paused and g.phase!="end":_north.tick(dt)

func action(key:String):
    if is_instance_valid(_north) and key in ["tag","flare"]:_north.press(key)

func draw(h):
    if is_instance_valid(_north):_north.paint(h)

func end(win:bool):
    _next_queue=win and _in_queue and not _route.is_empty() and not training
    if training:return
    if win and prefs.get("checkpoint",{}).get("start",{})==prefs.last:prefs.erase("checkpoint")
    if active<0 or not is_instance_valid(_north):return
    if active>=6:
        prefs.result=_north.report(win)
        _review.call_deferred(true)
    if not win:return
    var done:Array=prefs.get("done",[]).duplicate()
    if active not in done:
        done.append(active)
        prefs.done=done
        if active<6:prefs.state=g.condition.integrity.duplicate()
        if active in [1,2]:
            var fields:Array=prefs.get("fields",[]).duplicate()
            fields.append(active)
            prefs.fields=fields
        g.score=5
    else:g.score=1
    if active==3:prefs.first=_north.town
    if active==5:prefs.ending=prefs.get("first",0)

func _review(report:bool):
    if report and g.phase not in ["menu","end"] and not g.paused:return
    if is_instance_valid(_logbook):return
    _logbook=Journal.new()
    _logbook.prefs=prefs
    _logbook.report=report
    g.add_child(_logbook)
