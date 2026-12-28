extends RefCounted
## Flight tablet: seat, stopwatch and local pilot accounts. Clock and all
## geometry use simulation time, never wall time. Calendar uses UTC dates.
const Career=preload("res://career/pilot.gd")
const Profiles=preload("res://career/profiles.gd")
const Cabin=preload("res://cockpit/cabin.gd")
const CLOCKS:=["Часы вылета","Секундомер"]
var prefs:Dictionary={}
var g
var _canopy:=0.
var _open:=false
var _was_ground:=false
var _quarter:=0.
var _day:=0
var _pending:ConfigFile
var _confirm:=""
var _dialog:FileDialog
var _target:=-1
var _chosen_slot:=-1
var _month:=0

# Previous saves used a 30-row grid at the same kilometre resolution.
# Shift it once to the middle of the larger chart without losing visited cells.
static func upgrade_cells(service:Dictionary):
    if service.get("exploration_width")==60:return
    var zones:Dictionary=service.get("zones",{})
    for district in zones:
        if not zones[district] is Dictionary:continue
        var rows:Dictionary={}
        for y in zones[district]:
            if y is int and y>=0 and y<30:
                rows[y+15]=(int(zones[district][y]) & 0x3fffffff)<<15
        zones[district]=rows
    service.exploration_width=60

func ready():
    upgrade_cells(g.service)
    _day=int(Time.get_unix_time_from_system()/86400.)
    _month=_day
    _chosen_slot=Profiles.current()

func _is_ground()->bool:
    return is_instance_valid(g.player) and g.phase=="runway" and not g.player.airborne and g.player.speed<.5

func start():
    _was_ground=not g.player.airborne
    _quarter=0.
    _canopy=0.
    _open=false
    g.cabin.settings=prefs
    g.cabin.running=prefs.get("timer",false)
    if g.sound.get("canopy")!=null:g.sound.canopy=0.

func stop():
    if is_instance_valid(g.sound) and g.sound.get("canopy")!=null:g.sound.canopy=0.

func step(dt:float):
    if not is_instance_valid(g.player):return
    if g.cabin.running:g.cabin.chrono+=dt
    if _open and not _is_ground():_open=false
    var prev:=_canopy
    _canopy=move_toward(_canopy,1. if _open else 0.,dt*.68)
    if not is_equal_approx(prev,_canopy):
        g.craft.canopy(_canopy)
        g.cabin.canopy=_canopy
        if g.sound.get("canopy")!=null:g.sound.canopy=_canopy
    var p=g.player
    if (g.up.has("aero") and g.up.aero.training) or (g.up.has("mobile") and g.up.mobile.benchmark) or (g.up.has("story") and g.up.story.training):
        _was_ground=not p.airborne
        return
    var item:=Career.stats(g.service,g.vehicle_id() if g.has_method("vehicle_id") else g.kind)
    if not _was_ground and not p.airborne and not p.crashed:
        if not (absf(p.position.x)<32.5 and absf(p.position.z)<1530.) and not (g.region_world and g.region_world.on_strip(p.position)):
            item.dust=minf(1.,item.get("dust",0.)+.65)
            g.craft.set_dirty(item.dust)
    _was_ground=not p.airborne
    if not p.airborne or g.get("escort"):return
    _quarter-=dt
    if _quarter>0.:return
    _quarter=.25
    if not g.service.has("zones"):g.service.zones={}
    var zones:Dictionary=g.service.zones
    if not zones.has(g.region):zones[g.region]={}
    var row:=clampi(floori((p.position.z+30000.)/1000.),0,59)
    var col:=clampi(floori((p.position.x+30000.)/1000.),0,59)
    zones[g.region][row]=int(zones[g.region].get(row,0))|(1<<col)

func _today()->int:
    return int(Time.get_unix_time_from_system()/86400.)

func _shift_month(d:int,dx:int)->int:
    var iso:=Time.get_date_dict_from_unix_time(d*86400)
    var m:int=iso.year*12+iso.month-1+dx
    return int(Time.get_unix_time_from_datetime_dict({"year":floori(m/12.),"month":posmod(m,12)+1,"day":1})/86400.)

func _iso(day:int)->String:
    return Time.get_date_string_from_unix_time(day*86400)

func _duration(sec:int)->String:
    return "%d ч %02d мин %02d с"%[floori(sec/3600.),floori(sec/60.)%60,sec%60]

func _month_list()->Array:
    var title:=_iso(_month).left(7)
    var totals:=PackedInt64Array()
    var flights:=PackedInt64Array()
    totals.resize(Career.NAMES.size())
    flights.resize(Career.NAMES.size())
    var history:Dictionary=g.service.get("history",{})
    var day:=_shift_month(_month,0)
    var limit:=_shift_month(_month,1)
    while day<limit:
        var daily:Dictionary=history.get(_iso(day),{})
        for k in totals.size():
            totals[k]+=daily.get("s%d"%k,0)
            flights[k]+=daily.get("n%d"%k,0)
        day+=1
    var rows:=[["month","Месяц   /   UTC",title]]
    var order:=[0,1,2]
    # Avoid empty shop listings while retaining history across profile imports.
    for id in range(3,totals.size()):
        if flights[id]>0 or totals[id]>0:order.append(id)
    order.sort_custom(func(a,b):return totals[a]>totals[b] if totals[a]!=totals[b] else a<b)
    for k in order:rows.append(["",Career.NAMES[k]+"   •   вылетов "+str(flights[k]),_duration(totals[k])])
    rows.append(["", "Лидер по налёту",Career.NAMES[order[0]] if totals[order[0]] else "Пока нет рейсов"])
    rows.append(["month0","Вернуться к текущему месяцу","Сегодня"])
    return rows

func _daily_list()->Array:
    var date:=_iso(_day)
    var daily:Dictionary=g.service.get("history",{}).get(date,{})
    var rows:=[["day","День   /   UTC",date],["date","Перейти к выбранной дате","ГГГГ-ММ-ДД"],["", "Вылеты   /   победы","%d   /   %d"%[daily.get("flights",0),daily.get("wins",0)]],["","В воздухе",_duration(daily.get("sec",0))],["","Дистанция","%.1f км"%(daily.get("m",0)*.001)],["","Посадки",str(daily.get("land",0))],["","Последний вылет",daily.get("last","—")]]
    return rows

func _achievement()->Array:
    var list:=[["goal_s","Цель по налёту","%d мин"%prefs.get("minutes",30)],["goal_l","Цель по посадкам",str(prefs.get("land",3))],["goal_d","Срок","%d дн."%prefs.get("days",7)],["goal_start","Начать с текущего результата","Подтвердить" if _confirm=="goal_start" else "Выбрать"]]
    if g.service.has("personal"):
        var t:Dictionary=g.service.personal
        var now:=_today()
        var title:="Достигнута" if t.get("achieved",false) else ("Истекла" if now>t.deadline else "Активна")
        list.append(["",title+"   /   до",_iso(t.deadline)])
        list.append(["","Налёт","%d / %d мин"%[floori(t.get("air",0)/60.),t.min]])
        list.append(["","Посадки","%d / %d"%[t.get("landed",0),t.land]])
    return list

func _name(slot:int)->String:
    if slot==Profiles.current():return g.callsign+" • активен"
    return Profiles.peek(slot).get("sign","Новый пилот")

func _identity()->Array:
    var log:=[]
    for i in 3:
        var label:String=_name(i)
        if _confirm=="slot"+str(i):label="Сменить пилота?"
        log.append(["slot"+str(i),"Профиль %d"%(i+1),label])
    var medals:Array=g.records.medals()
    var chosen:Array=g.service.get("pins",[-1,-1,-1])
    for i in 3:
        var k:int=chosen[i]
        log.append(["pin"+str(i),"Награда %d   /   на витрине"%(i+1),medals[k].title if k>=0 and k<medals.size() else "Нет"])
    log.append(["career","Фото и карта исследований","Карьера"])
    return log

func _backups()->Array:
    var info:=Profiles.peek(Profiles.current(),true)
    var rows:=[["","Предыдущая копия   /   UTC",info.get("date","Нет копии")],["","Пилот",info.get("sign","—")],["","Опыт и баланс","%d XP   /   %d G"%[info.get("xp",0),info.get("gold",0)]]]
    rows.append(["recover" if info else "","Восстановить предыдущий профиль","Восстановить?" if _confirm=="recover" else "Выбрать"])
    rows.append(["export","Экспорт файла профиля","Сохранить"])
    rows.append(["import","Импорт файла профиля","Открыть"])
    if _pending and _confirm=="import":rows.append(["commit","Заменить текущий профиль?", "%s   •   %d XP"%[_pending.get_value("pilot","callsign",""),_pending.get_value("pilot","xp",0)]])
    else:rows.append(["","Альбом и повторы","Остаются на устройстве"])
    return rows

func _cab()->Array:
    var key:=str(g.kind)
    return [["height","Высота глаз","%+d см"%prefs.get("height"+key,0)],["side","Сдвиг взгляда","%+d см"%prefs.get("side"+key,0)],["fov","Обзор из кабины","%d°"%prefs.get("fov"+key,70)],["dimmer","Ночная подсветка","%d%%"%prefs.get("dimmer",85)],["visor","Солнцезащитный козырёк","Опущен" if prefs.get("visor",false) else "Поднят"],["movement","Движение головы","%d%%"%prefs.get("movement",100)],["board","Планшет на колене","Вкл" if prefs.get("board",true) else "Выкл"]]

func pages()->Dictionary:
    var c=g.cabin if is_instance_valid(g.cabin) else null
    var time:String=Cabin.elapsed(c.chrono) if c else "00:00.0"
    var watch:=[["timer","Секундомер","Остановить" if prefs.get("timer",false) else "Включить"],["lap" if c else "","Записать отсечку",time],["","Последняя отметка",Cabin.elapsed(c.lap) if c and c.lap>=0. else "—"],["reset","Обнулить секундомер","Сброс"],["","Приблизить шкалы","Удерживай панель"]]
    watch.append(["canopy","Фонарь кабины","Закрыть" if _open else "Открыть" if _is_ground() else "На стоянке"])
    var output:={"Кабина  /  "+(g.vehicle_name() if g.has_method("vehicle_name") else g.NAMES[g.kind]):_cab(),"Время и стоянка":watch}
    if g.phase=="menu" and not g.paused:
        output["Профили и награды"]=_identity()
        output["Сохранения"]=_backups()
        output["Мастерская"]=[["workshop","Открыть редактор","Студия борта"],["","Фотография на удостоверении","Карьера → Фото"],["","Сравнение окраски","Студия → Сравнить"]]
    output["Календарь вылетов"]=_daily_list()
    output["Налёт по моделям"]=_month_list()
    output["Личные цели"]=_achievement()
    return output

func _reload(c:ConfigFile,slot:int):
    if not is_instance_valid(g) or g.phase!="menu" or g.paused:return
    var tree:SceneTree=g.get_tree()
    if tree.current_scene!=g:
        g.plus.message("Переключение доступно при запуске игры")
        return
    var result:=Profiles.write(c) if c else Profiles.select(slot)
    if result!=OK:
        g.plus.message("Запись не удалась. Проверь свободное место")
        return
    if tree.reload_current_scene()!=OK:g.plus.message("Не удалось перезапустить меню")

func _file(path:String,saving:bool):
    if saving:
        if Profiles.transfer_out(path)==OK:g.plus.message("Профиль записан в "+path.get_file())
        else:g.plus.message("Не удалось записать файл пилота")
    else:
        _pending=Profiles.transfer_in(path)
        if _pending:
            _confirm="import"
            g.plus.message("Проверка пройдена. Подтверди замену в последней строке")
        else:g.plus.message("Файл повреждён или имеет другую версию")
    g.plus.refresh()

func _transfer(saving:bool):
    if DisplayServer.get_name()=="headless":
        _file(Profiles.TRANSFER,saving)
        return
    if is_instance_valid(_dialog):_dialog.queue_free()
    var d:=FileDialog.new()
    _dialog=d
    d.access=FileDialog.ACCESS_FILESYSTEM
    d.file_mode=FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
    d.use_native_dialog=DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
    d.title="Экспорт пилота" if saving else "Импорт пилота"
    d.add_filter("*.pzpilot","Позывной")
    d.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS) if d.use_native_dialog else ProjectSettings.globalize_path(Profiles.dir())
    if saving:d.current_file="pilot.pzpilot"
    d.file_selected.connect(func(path):
        _file(path,saving)
        d.queue_free())
    d.canceled.connect(d.queue_free)
    g.add_child(d)
    d.popup_centered_ratio(.88)

func _number(k:String,t:String,v:int,upper:int):
    g.plus.ask(t,str(v),func(input):
        if not input.is_valid_int() or input.to_int()<1 or input.to_int()>upper:
            g.plus.message("Введи целое число от 1 до "+str(upper))
            return
        prefs[k]=int(input))

func _date(text:String):
    if text.length()==10 and text[4]=="-" and text[7]=="-" and text.left(4).is_valid_int() and text.substr(5,2).is_valid_int() and text.right(2).is_valid_int():
        var y:=int(text.left(4))
        var m:=int(text.substr(5,2))
        var d:=int(text.right(2))
        if y>=1970 and y<=2100 and m>=1 and m<=12 and d>=1 and d<=31:
            var test:=_shift_month(int(Time.get_unix_time_from_datetime_dict({"year":y,"month":m,"day":1})/86400.),0)+d-1
            if _iso(test)==text and test<=_today():
                _day=test
                return
    g.plus.message("Укажи существующую дату до сегодняшнего дня включительно")

func choose(key:String,delta:int):
    var last:=_confirm
    _confirm=""
    if key!="commit":_pending=null
    if key.begins_with("slot"):
        var slot:=int(key.right(1))
        if slot==Profiles.current():g.plus.message("Этот профиль уже активен")
        elif last!=key:_confirm=key
        else:call_deferred("_reload",null,slot)
        return
    if key.begins_with("pin"):
        var i:=int(key.right(1))
        var choices:=[-1]
        var pins:Array=g.service.get("pins",[-1,-1,-1])
        var medals:Array=g.records.medals()
        for j in medals.size():
            if medals[j].earned and (j==pins[i] or j not in pins):choices.append(j)
        if choices.size()==1:g.plus.message("Сначала заработай награду в вылете")
        pins[i]=choices[posmod(choices.find(pins[i])+delta,choices.size())]
        g.service.pins=pins
        return
    var id:=key+str(g.kind)
    match key:
        "height":prefs[id]=clampi(prefs.get(id,0)+delta,-7,7)
        "side":prefs[id]=clampi(prefs.get(id,0)+delta*3,-15,15)
        "fov":prefs[id]=clampi(prefs.get(id,70)+delta*2,48,88)
        "dimmer":prefs[key]=clampi(prefs.get(key,85)+delta*5,35,110)
        "movement":prefs[key]=clampi(prefs.get(key,100)+delta*10,0,130)
        "visor","board":prefs[key]=not prefs.get(key,key=="board")
        "timer":
            prefs.timer=not prefs.get("timer",false)
            if is_instance_valid(g.cabin):g.cabin.running=prefs.timer
        "lap":
            if is_instance_valid(g.cabin):g.cabin.lap=g.cabin.chrono
        "reset":
            if is_instance_valid(g.cabin):
                g.cabin.chrono=0.
                g.cabin.lap=-1.
        "canopy":
            if _is_ground():_open=not _open
            else:g.plus.message("Остановись на полосе и поставь тягу на ноль")
        "day":_day=clampi(_day+delta,0,_today())
        "date":g.plus.ask("Дата вылета • ГГГГ-ММ-ДД",_iso(_day),_date)
        "month":_month=clampi(_shift_month(_month,delta),0,_today())
        "month0":_month=_today()
        "goal_s":_number("minutes","Сколько минут налетать?",prefs.get("minutes",30),14400)
        "goal_l":_number("land","Сколько раз приземлиться?",prefs.get("land",3),5000)
        "goal_d":_number("days","Срок в днях",prefs.get("days",7),3650)
        "goal_start":
            if last!=key:_confirm=key
            else:
                g.service.personal={"deadline":_today()+prefs.get("days",7)-1,"min":prefs.get("minutes",30),"land":prefs.get("land",3)}
                g.plus.message("Личная цель запущена")
        "recover":
            if last!=key:_confirm=key
            else:
                var c=Profiles.previous()
                if c:call_deferred("_reload",c,-1)
                else:g.plus.message("Нет пригодной резервной копии")
        "export","import":_transfer(key=="export")
        "commit":
            if _pending:call_deferred("_reload",_pending,-1)
        "workshop","career":
            g.plus.close_panel()
            g.screen._click(key)
