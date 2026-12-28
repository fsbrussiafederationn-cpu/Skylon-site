extends RefCounted
## Per-flight services and pilot-local chart preferences. Saved plans contain
## horizontal coordinates and notes only. Active ground vehicles are transient.
const Services=preload("res://airfield/operations.gd")
const Diagram=preload("res://airfield/stand_chart.gd")
const Registry=preload("res://maps/registry.gd")
var g
var prefs:Dictionary
var ops
var selected:=0
var point:=0
var _delete:=""
var landed:=false
var _tower_next:=false
var _tower_mode:=false
var _force:=false

func start():
    if g.get("escort"):return
    ops=Services.new()
    g.world.add_child(ops)
    ops.build(g)
    _tower_mode=false
    landed=not g.player.airborne
    if g.phase=="taxi" and g.mission<0 and (_force or prefs.get("manual",false)):
        ops.taxi(stand())
        g.nav.begin(g)
        _tower_mode=_tower_next
        if _tower_mode:
            ops.active=false
            ops.guide.hide()
            ops.tower_view()
            g.camera.reset_physics_interpolation()
            g._say("Вышка   ·   кнопка камеры вернёт управление")
    _tower_next=false
    _force=false

func stop():
    ops=null
    _tower_mode=false

func before(_dt:float):
    if not is_instance_valid(ops):return
    if _tower_mode:
        g.throttle=0.
        g.player.speed=0.
        g.player.engine=0.
    elif ops.active and not g.player.airborne:
        # Keep the low-speed wheel steering usable on a touchscreen.
        g.player.speed=minf(g.player.speed,9.)

func step(dt:float):
    if not is_instance_valid(ops):return
    var p=g.player
    ops.tick(dt)
    g.region_world.landmarks.tick(dt,g.camera.position)
    if _tower_mode:
        g.throttle=0.
        p.speed=0.
        ops.tower_view()
        g._say("Вышка   ·   кнопка камеры вернёт управление")
    if p.airborne:landed=false
    elif not landed:
        landed=true
        var here:int=p.strip_index(p.position)
        if here>0 and not unlocked(here+2) and not (g.up.has("aero") and g.up.aero.training):
            prefs[_airport(here+2)]=true
            g._say("Открыта стоянка   ·   "+title(here+2))
            g.save_state()

func action(key:String):
    if key=="camera" and _tower_mode:
        _tower_mode=false
        g.distance_mode=4
        if not g.player.airborne and ops!=null:
            ops.active=true
            ops.guide.show()
            ops.progress=21.
            ops._speed=0.
            ops._guide(0.)
        g.camera.reset_physics_interpolation()

func _airport(index:int)->String:
    return "pad_%d_%d"%[g.region,index]

func unlocked(index:int)->bool:
    return index<3 or prefs.get(_airport(index),false)

func title(index:int)->String:
    return ["Ангар 01","Юг 02","Север 03"][index] if index<3 else Registry.FIELDS[g.region][index-3]

func stand()->int:
    var i:=clampi(int(prefs.get("stand_%d"%g.region,0)),0,4)
    return i if unlocked(i) else 0

func select_stand(index:int):
    if not unlocked(index):return
    prefs["stand_%d"%g.region]=index
    prefs.manual=true
    if g.phase=="menu" and g.mission<0 and not g.slalom:g.practice_start=0
    g.save_state()
    g.plus.refresh()
    g.plus.message("Ручной выезд    /    "+title(index))

func _yn(key:String,initial:=true)->String:
    return "Вкл" if prefs.get(key,initial) else "Выкл"

func _saved()->Dictionary:
    var key:="library_%d"%g.region
    if not prefs.get(key) is Dictionary:prefs[key]={}
    return prefs[key]

func _nav():
    return g.nav if g.phase!="menu" and g.nav!=null else null

func _valid_notes()->Array:
    var labels:Array=prefs.get("notes",[])
    labels.resize(g.nav_points.size())
    for i in labels.size():
        if not labels[i] is String:labels[i]=""
    prefs.notes=labels
    return labels

func _library_page()->Array:
    var lib:=_saved()
    selected=clampi(selected,0,maxi(lib.size()-1,0))
    var label:String=str(lib.keys()[selected]) if lib else "Пока нет"
    var saved:=lib.size()>0
    return [
        ["store","Сохранить текущий план","%d точек"%g.nav_points.size()],
        ["pick" if saved else "","Мои маршруты   ·   %d / 16"%lib.size(),label],
        ["load" if saved else "","Загрузить выбранный",str(lib[label][0].size())+" точек" if saved else "—"],
        ["delete" if saved else "","Удалить из библиотеки","Ещё раз?" if _delete==label else label],
        ["reverse","В обратную сторону","Развернуть"],
        ["undo" if _nav()!=null else "","Отменить правку","%d в истории"%_nav()._undo.size() if _nav()!=null else "В полёте"],
        ["","Новый план","Карта → Маршрут"]]

func _legs_page()->Array:
    var pts:Array=g.nav_points
    var count:=pts.size()
    if not count:return [["","Маршрут пока пуст","Добавь точки на карте"]]
    point=clampi(point,0,count-1)
    var notes:=_valid_notes()
    var nav=_nav()
    var rows:=[["target","Точка с заметкой","№%d / %d"%[point+1,count]],["label","Заметка при подлёте",notes[point] if notes[point]!="" else "Добавить"]]
    for i in count:
        var d:float=nav.leg(g,i) if nav else pts[i].distance_to(pts[i-1] if i>0 else Vector2.ZERO)
        var wait:String=nav.eta(g,d) if nav else "—"
        var mark:="Сейчас    →   " if nav and nav.cursor==i else ("№%d   →   "%i if i else "Старт    →   ")
        rows.append(["row%d"%i,mark+"№%d    ·    %.1f км"%( [i+1,d*.001]),wait])
    return rows

func pages()->Dictionary:
    var lobby:bool=g.phase=="menu"
    var apron:=[
        ["manual","Выезд из ангара","Ручной" if prefs.get("manual",false) else "Автоматический"],
        ["diagram","Выбор на схеме",title(stand())],
        ["launch" if lobby else "","Старт с перрона","Свободный полёт" if lobby else "Из меню"],
        ["watch" if lobby else "","Вид с вышки","Наблюдать" if lobby else "Из меню"],
        ["","Гостевая стоянка","Откроется после посадки"],
        ["","Руление","Тяга и педали"],
        ["","На полосе","Поверни вправо"]]
    var layers:=[
        ["rotate","Поворот мини-карты","По курсу" if prefs.get("rotate",false) else "Север сверху"],
        ["track","След самолёта",_yn("track")],
        ["buildings","Крупные постройки",_yn("buildings")],
        ["vehicles","Транспорт и самолёты",_yn("vehicles")],
        ["sights","Достопримечательности",_yn("sights")],
        ["","Удерживай мини-карту","Открыть этот участок"],
        ["","Касание линии плана","Вставить точку"]]
    return {"Перрон":apron,"Библиотека":_library_page(),"Заметки и время участков":_legs_page(),"Слои карты":layers}

func _change_plan(points:Array,labels:Array):
    if _nav():
        _nav().replace(g,points,labels)
    else:
        g.nav_points=points.duplicate()
        prefs.notes=labels.duplicate()

func _save_named(label:String):
    var key:=label.strip_edges().left(24)
    if key.is_empty():return
    var lib:=_saved()
    if lib.has(key):
        g.plus.message("Это имя уже занято")
        return
    if lib.size()>=16:
        g.plus.message("Сначала удали один из 16 маршрутов")
        return
    lib[key]=[g.nav_points.duplicate(),_valid_notes().duplicate()]
    selected=lib.size()-1
    g.plus.message("Сохранено   /   "+key)

func _record_note(text:String):
    if point>=g.nav_points.size():return
    if _nav():_nav().annotate(g,point,text)
    else:_valid_notes()[point]=text.left(28)
    g.plus.message("Заметка   /   №%d"%(point+1))

func choose(key:String,dir:int):
    if key!="delete":_delete=""
    if key in ["store","load","reverse","target","label","undo"] and (g.slalom or g.mission>=0):
        g.plus.message("Маршруты доступны в свободном полёте")
        return
    match key:
        "manual":prefs.manual=not prefs.get("manual",false)
        "diagram":
            var sheet:=Diagram.new()
            sheet.module=self
            g.screen.add_child(sheet)
        "launch","watch":
            if g.phase!="menu":return
            _tower_next=key=="watch"
            _force=true
            g.practice_start=0
            g.free_flight=true
            g.slalom=false
            g.mission=-1
            g.contract=-1
            g.range_mode=false
            g.plus.close_panel()
            g.launch()
        "rotate":prefs.rotate=not prefs.get("rotate",false)
        "track","buildings","sights","vehicles":prefs[key]=not prefs.get(key,true)
        "store":
            if g.nav_points.is_empty():
                g.plus.message("Сначала добавь точки на карте")
                return
            g.plus.ask("Имя маршрута","",_save_named)
        "pick":
            if _saved():selected=posmod(selected+dir,_saved().size())
        "load":
            if not _saved():return
            var data:Array=_saved().values()[selected]
            _change_plan(data[0],data[1])
            g.plus.message("Маршрут загружен")
        "delete":
            if not _saved():return
            var current:String=_saved().keys()[selected]
            if _delete==current:
                _saved().erase(current)
                _delete=""
                g.plus.message("Маршрут удалён")
            else:_delete=current
        "reverse":
            if _nav():_nav().reverse(g)
            else:
                g.nav_points.reverse()
                _valid_notes().reverse()
        "undo":
            if _nav()!=null and not _nav().undo(g):g.plus.message("Нет правок для отмены")
        "target":
            if g.nav_points:point=posmod(point+dir,g.nav_points.size())
        "label":g.plus.ask("Заметка   /   №%d   ·   до 28 знаков"%(point+1),_valid_notes()[point],_record_note)
        _:
            if key.begins_with("row"):
                point=int(key.substr(3))
                g.plus.ask("Заметка   /   №%d   ·   до 28 знаков"%(point+1),_valid_notes()[point],_record_note)
