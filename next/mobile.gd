extends RefCounted
var g
var prefs:Dictionary={}
var pending:=false
var benchmark:=false
var _saved:Dictionary={}
var _durations:=PackedFloat32Array()
var _start_us:=0
var _prev_us:=0
var _second:=-1
var _after:=false
var _unit:=""
const CAPS:=[24,30,45,60,90,120]
const LABELS:=["Обычный","Точно","Пилотаж"]
const DENSITY:=["Редко","Норма","Густо"]
const FIELDS:=["kind","region","free_flight","slalom","range_mode","practice_start","weather","contract","mission","course","simulation","wing","runs","show_fps","map_scale"]
func ready():
    if prefs.has("saved"):
        _saved=prefs.saved
        _restore()
    for key in ["smoothing0","smoothing1","smoothing2"]:
        prefs[key]=clampi(int(prefs.get(key,0)),0,2)

func _mode()->String:return "smoothing"+str(g.kind)
func _yn(key,def:=false)->String:return "Вкл" if prefs.get(key,def) else "Выкл"

func pages()->Dictionary:
    var data={
        "Ручка и тяга":[
            ["float","Плавающий джойстик",_yn("float")],
            [_mode(),"Отклик · "+(g.vehicle_name() if g.has_method("vehicle_name") else g.NAMES[g.kind]),LABELS[prefs[_mode()]]],
            ["curve","Смягчение у центра","%d %%"%prefs.get("curve",0)],
            ["fine","Точная тяга · отвести вбок",_yn("fine",true)],
            ["slide","Педали","Общая ось" if prefs.get("slide",true) else "Две кнопки"],
            ["palm","Защита у краёв экрана",_yn("palm",true)],
            ["lab","Проверить касания и отклик","Открыть"]],
        "Обзор и доступность":[
            ["fixed","Возврат камеры после свайпа","Вручную" if prefs.get("fixed",false) else "Через 20 с"],
            ["reverse_view_y","Инверсия обзора по вертикали",_yn("reverse_view_y")],
            ["reset","Двойной тап · взгляд вперёд",_yn("reset",true)],
            ["text","Размер подписей HUD","%d %%"%prefs.get("text",100)],
            ["symbol","Знаки на схеме состояния",_yn("symbol",true)],
            ["reduced","Меньше вспышек и тряски",_yn("reduced")],
            ["fire_drag","Прицеливание на кнопке «Огонь»",_yn("fire_drag",true)]],
        "Графика и частота":[
            ["fly","Лимит в полёте","%d FPS"%g.fps_cap],
            ["hangar","Лимит в ангаре","%d FPS"%prefs.get("hangar",30)],
            ["replay","Лимит в повторе","%d FPS"%prefs.get("replay",60)],
            ["cars","Плотность транспорта",DENSITY[prefs.get("cars",1)]],
            ["smoke","Плотность дыма",DENSITY[prefs.get("smoke",1)]],
            ["","Ограничение при нагреве",g.performance.reason if g.performance.reason!="" else "Нет"]],
        "Облёт для проверки FPS":[["run","Тест над долиной","Запустить · 24 с" if g.phase=="menu" else "Из главного меню"],
            ["","Частота кадров",prefs.get("result","Нет замера")],
            ["","Самый долгий кадр",prefs.get("worst","—")],
            ["","Медленнее 99 % кадров",prefs.get("p99","—")],
            ["","Кадры дольше 50 мс",str(prefs.get("stalls","—"))],
            ["advice","Применить рекомендацию",prefs.get("hint","Сначала пройди тест")]]}
    return data

func choose(key:String,dir:int):
    match key:
        "lab":
            g.plus.close_panel()
            var tester=preload("res://next/testpad.gd").new()
            tester.m=self
            g.screen.editor=tester
            g.screen.add_child(tester)
        "run":
            if g.phase!="menu":
                g.plus.message("Заверши текущий вылет для проверки")
                return
            for field in FIELDS:_saved[field]=g.get(field)
            prefs.saved=_saved.duplicate()
            pending=true
            g.kind=0
            g.region=0
            g.practice_start=1
            g.weather=0
            g.free_flight=true
            g.slalom=false
            g.range_mode=false
            g.contract=-1
            g.mission=-1
            g.wing=0
            g.show_fps=true
            g.map_scale=0
            g.plus.close_panel()
            g.screen.panel="loading"
            g.launch()
        "advice":
            if prefs.has("quality"):
                g.quality=prefs.quality
                g.fps_cap=prefs.cap
                g.performance.reset_adaptive()
                g.apply_options()
                g.plus.message("Настройки графики изменены")
        "cars","smoke":prefs[key]=posmod(prefs.get(key,1)+dir,3)
        "curve":prefs[key]=posmod(prefs.get(key,0)+dir*10,90)
        "text":prefs[key]=90+posmod(prefs.get(key,100)-90+dir*5,25)
        "fly":
            var caps=g.Graphics.LIMITS
            g.fps_cap=caps[posmod(caps.find(g.fps_cap)+dir,caps.size())]
            g.apply_options()
        "replay","hangar":
            prefs[key]=CAPS[posmod(CAPS.find(prefs.get(key,30 if key=="hangar" else 60))+dir,CAPS.size())]
            g.performance.sync(g,true)
        _:
            if key==_mode():prefs[key]=posmod(prefs[key]+dir,3)
            else:prefs[key]=not prefs.get(key,key in ["fine","reset","palm","symbol","slide","fire_drag"])

func shape(v:Vector2)->Vector2:
    var preset:int=prefs.get(_mode(),0)
    var s:float=clampf(v.length(),0.,1.)
    var q:float=prefs.get("curve",0)*.01
    var u:=lerpf(s,s*s*s,q)
    if preset==1:u=pow(u,1.52)
    if preset==2:u=sin(u*PI*.5)
    return v.normalized()*u

func _restore():
    for k in FIELDS:
        if _saved.has(k):g.set(k,_saved[k])
    _saved.clear()
    prefs.erase("saved")
    benchmark=false

func stop():
    if benchmark:_restore()

func start():
    benchmark=pending
    pending=false
    if not benchmark:return
    g.runs=_saved.runs
    _durations.clear()
    _second=-1
    _start_us=Time.get_ticks_usec()
    _prev_us=_start_us
    _after=false
    _unit=g.Graphics.NAMES[g.quality]
    g.player.air_start(0,Vector3(0,850,3600),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.hud.clear_input()
    g._follow(.1)

func step(_dt:float):
    if not benchmark:return
    var t:=clampf((Time.get_ticks_usec()-_start_us)*.000001,0.,24.)
    g.player.position=Vector3(sin(t*.45)*370.,580.+260.*cos(t*.29),3600.-t*310.)
    g.player.rotation=Vector3(-.12,-.22*cos(t*.45),.27*sin(t*.45))
    g.player.velocity=-g.player.basis.z*310.
    g.player.speed=310.
    g.throttle=.78
    if int(t)!=_second:
        _second=int(t)
        g._say("Проверка графики    /    %d с"%maxi(0,24-_second))

func ui(_dt:float):
    if not benchmark:return
    var now:=Time.get_ticks_usec()
    if g.paused:
        _start_us+=now-_prev_us
        _prev_us=now
        return
    if now-_start_us>2000000:_durations.append((now-_prev_us)*.001)
    _prev_us=now
    if now-_start_us>=24000000 and not _after:
        _after=true
        finish_test.call_deferred()

func finish_test():
    if not benchmark or _durations.is_empty():return
    _durations.sort()
    var total:=0.
    var stalls:=0
    for v in _durations:
        total+=v
        if v>50.:stalls+=1
    var avg:=1000.*_durations.size()/maxf(1.,total)
    var p99:=_durations[floori(_durations.size()*.99)]
    prefs.result="%s  ·  %.1f FPS"%[_unit,avg]
    prefs.worst="%.1f мс"%_durations[-1]
    prefs.p99="%.1f мс"%p99
    prefs.stalls=stalls
    prefs.cap=30 if avg<53. or p99>40 else (60 if avg<85 else 90)
    prefs.quality=maxi(0,g.effective_quality-int(avg<28. or p99>52.))
    prefs.hint="%s   /   %d FPS"%[g.Graphics.NAMES[prefs.quality],prefs.cap]
    g.to_menu()
    g.plus.active="mobile"
    g.plus.index=3
    g.plus.present()
