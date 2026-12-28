extends RefCounted
## Purely local environment preferences. Scripted missions keep their own
## forecast and daylight clock. The mixer profile follows the active pilot.
var g
var prefs:Dictionary
const Climate=preload("res://weather/scenarios.gd")
const RATES:=[.25,.5,1.,2.,4.,8.]
const DURATIONS:=["16 минут","8 минут","4 минуты","2 минуты","1 минута","30 секунд"]


func _free()->bool:
    return g.free_flight and g.mission<0 and not g.slalom and not g.range_mode

func _rate()->int:return clampi(int(prefs.get("rate",2)),0,RATES.size()-1)
func _chosen()->int:return clampi(int(prefs.get("saved",-1)),-1,9)
func _local()->bool:return bool(prefs.get("local",true))
func _dust()->bool:return bool(prefs.get("dust",true))

func ready():
    g.sound.set_night(bool(prefs.get("night",false)))

func _apply():
    if not is_instance_valid(g.climate):return
    var e=g.climate.weather_fx
    e.speed=RATES[_rate()] if _free() else 1.
    e.local=_local()
    e.sand_enabled=_dust()

func start():
    _apply()
    if _free() and int(prefs.get("queued",-1))==g.weather:
        _time_restore()
        prefs.erase("queued")

func pages()->Dictionary:
    var name:String=Climate.NAMES[g.weather]
    if g.region==2 and g.weather==4 and _dust():name="Песчаная буря"
    var saved:=_chosen()
    return {
        "Погода и время":[
            ["mode","Погода",name],
            ["local","Ливень и гроза","Движущийся фронт" if _local() else "По всему району"],
            ["dust","Туман в пустыне","Песчаная буря" if _dust() else "Обычный туман"],
            ["rate","Длина суток в свободном полёте",DURATIONS[_rate()]],
            ["save","Запомнить погоду","Текущий момент"],
            ["load" if saved>=0 else "","Повторить условия",Climate.NAMES[saved] if saved>=0 else "Пока нет записи"],
            ["","Сутки и фронт","Без ускорения полёта"]
        ],
        "Звук в наушниках":[
            ["night","Динамический диапазон","Ночь" if g.sound.night else "Обычный"],
            ["test_left","Левый наушник","Проверить"],
            ["test_right","Правый наушник","Проверить"],
            ["","Громкость проверки","Канал «Интерфейс»"],
            ["","Предупреждения","Только текст"]
        ]
    }

func choose(key:String,dir:int):
    match key:
        "night":
            prefs.night=not g.sound.night
            g.sound.set_night(prefs.night)
            g.plus.message("Ночью перепады громкости меньше" if prefs.night else "Исходная динамика звука")
        "test_left","test_right":
            if g.sound._mix[g.sound.Channel.UI]<=0. or g.volume<=0.:
                g.plus.message("Подними общую громкость и канал «Интерфейс»")
            else:g.sound.stereo_test(key=="test_left")
        "local":prefs.local=not _local()
        "dust":prefs.dust=not _dust()
        "rate":
            prefs.rate=posmod(_rate()+dir,RATES.size())
            g.plus.message("Выбери «Сутки» в свободном полёте")
        "mode":
            if g.mission>=0:
                g.plus.message("Погоду определяет задание")
                return
            prefs.erase("queued")
            g.weather=posmod(g.weather+dir,10)
            if is_instance_valid(g.climate):g.climate.select(g.weather)
        "save":
            prefs.saved=g.weather
            prefs.conditions=[_rate(),_local(),_dust()]
            prefs.clock=g.climate.weather_fx.clock if is_instance_valid(g.climate) else 0.
            prefs.cycle=g.climate._cycle if is_instance_valid(g.climate) else 0.
            if is_instance_valid(g.climate):
                var fx=g.climate.weather_fx
                prefs.age=[fx._dusk_age,fx._wet_on_taxi,fx._wet_on_start]
            else:prefs.erase("age")
            g.plus.message("Условия сохранены на этом устройстве")
        "load":
            if not _free():
                g.plus.message("Выбери свободный полёт для повтора")
                return
            if _chosen()<0:return
            g.weather=_chosen()
            var src=prefs.get("conditions",[])
            if src is Array and src.size()==3:
                prefs.rate=clampi(int(src[0]),0,5)
                prefs.local=bool(src[1])
                prefs.dust=bool(src[2])
            if is_instance_valid(g.climate):
                g.climate.select(g.weather)
                _time_restore()
                g.plus.message("Условия восстановлены")
            else:
                prefs.queued=g.weather
                g.plus.message("Условия выбраны для следующего полёта")
    _apply()

func _time_restore():
    var s=g.climate
    s._cycle=fposmod(float(prefs.get("cycle",0.)),Climate.CYCLE_SECONDS)
    s.weather_fx.clock=maxf(0.,float(prefs.get("clock",0.)))
    var ages=prefs.get("age",[])
    if ages is Array and ages.size()==3 and g.weather!=0:
        s.weather_fx._dusk_age=clampf(float(ages[0]),0.,68.)
        s.weather_fx._wet_on_taxi=clampf(float(ages[1]),0.,1.)
        s.weather_fx._wet_on_start=clampf(float(ages[2]),0.,1.)
        s.weather_fx._initialized=true
    s._current=s._weights(g.weather)
    s._progress=1.
    if g.weather!=0:
        s.weather_fx.tick(s,0.)
        s._apply()
        s._effects()
