extends RefCounted
## Optional single-flight objectives. The main game owns selection, completion
## persistence and payment. This tracker neither changes the pilot nor pays out.
const LIST := [
    ["Короткий взлёт", "Набери 75 м до конца полосы. Старт из ангара", 35, 75],
    ["Планер", "Пролети 1 км с нулевой тягой без сваливания", 40, 80],
    ["Вверх ногами", "Лети на спине 4 с с отклонением до 30°", 55, 110],
    ["Озёрная гладь", "Пройди 1 км над озером ниже 160 м", 60, 120],
    ["Связка", "Сделай бочку, затем петлю за 30 с", 75, 150],
    ["Выход из пике", "Снизься на 600 м и выровняйся за 14 с", 70, 140],
    ["Четыре ветра", "Посети все четверти карты в 3 км от обеих осей", 90, 180],
    ["Круг почёта", "Облети центр ВПП по кругу на удалении 1–8 км", 85, 170],
    ["Конвейер", "Коснись ВПП с высоты 20 м и взлети без остановки", 100, 200],
    ["Точно по оси", "Сядь в 10 м от оси ВПП и остановись на полосе", 125, 250],
]
var won := false
var _id := -1
var _value := 0.
var _time := 0.
var _stage := 0
var _mark := 0.
var _last := Vector3.ZERO
var _air := false
var _rolls := 0
var _loops := 0

func start(game) -> void:
    _id = game.contract if game.free_flight and not game.slalom and game.contract>=0 and game.contract<LIST.size() else -1
    won = false
    _value = 0.
    _time = 0.
    _stage = 0
    _mark = 0.
    if _id<0: return
    _air = game.player.airborne
    _last = game.player.position
    _rolls = game.records.rolls
    _loops = game.records.loops

func tick(game, dt:float) -> void:
    if won or _id<0 or dt<=0.: return
    var p = game.player
    if p.crashed: return
    var pos:Vector3 = p.position
    var flat := Vector2(pos.x,pos.z)
    var prev := Vector2(_last.x,_last.z)
    var ds := flat.distance_to(prev) if _air and p.airborne else 0.
    var h:float = game.altitude
    var lift:bool = p.airborne and not _air
    var touch:bool = not p.airborne and _air
    var strip := absf(pos.x)<=32.5 and absf(pos.z)<=1530.
    match _id:
        0:
            # Arm at actual rotation, never just after a high-altitude start.
            if lift and strip: _stage=1
            if not strip or not p.airborne: _stage=0
            _value=h if _stage==1 else 0.
            won=_value>=75.
        1:
            if p.airborne and not p.stalled and game.throttle<.001:
                _value+=ds
            else: _value=0.
            won=_value>=1000.
        2:
            _time=_time+dt if p.airborne and not p.stalled and p.basis.y.y<=-.8660254 else 0.
            won=_time>=4.-.00001
        3:
            # The lake plane is at y=-12. The game clamps ground to its
            # surface, so altitude equals y+12 only above submerged terrain.
            var over_water := flat.x>-5000. and flat.x<0. and flat.y>-6000. and flat.y<6500. and absf(h-pos.y-12.)<.001
            _value=_value+ds if p.airborne and over_water and h<160. else 0.
            won=_value>=1000.
        4:
            _time=maxf(0.,_time-dt)
            if not p.airborne: _time=0.
            elif game.records.rolls>_rolls: _time=30.
            elif game.records.loops>_loops and _time>0.: won=true
            _rolls=game.records.rolls
            _loops=game.records.loops
        5:
            # Require a real continuous descent, not a rising mountainside.
            # The deadline starts at the start of the pull-out challenge.
            if not p.airborne or _time>14. or (_stage==1 and p.velocity.y>5.):
                _stage=0
                _time=0.
                _value=0.
            if _stage==0 and p.airborne and p.velocity.y< -25.:
                _stage=1
                _mark=pos.y
            if _stage>0:
                _time+=dt
                _value=maxf(0.,_mark-pos.y)
                if _value>=600.: _stage=2
                won=_stage==2 and _time<=14. and absf(p.velocity.y)<=5. and p.basis.y.y>.90 and not p.stalled
        6:
            # A wide central exclusion prevents collecting all four at base.
            if p.airborne and absf(pos.x)>=3000. and absf(pos.z)>=3000.:
                var index:=int(pos.x>0.)+2*int(pos.z>0.)
                _stage|=1<<index
            won=_stage==15
        7:
            # Signed winding about the centre. Reversing undoes the arc.
            _mark=flat.length()
            if not p.airborne or _mark<1000. or _mark>8000.: _stage=0
            elif _stage==0: _stage=1
            else: _value+=prev.angle_to(flat)
            if _stage==0: _value=0.
            won=absf(_value)>=TAU-.00001
        8,9:
            if p.airborne:
                if _stage==2 and lift: _stage=3 if _id==8 else 0
                if _stage==3 and h>=20.: won=true
                elif _stage==0 and h>=20.: _stage=1
            elif touch:
                _stage=2 if _stage==1 and strip and (_id==8 or absf(pos.x)<=10.) else 0
            if not p.airborne:
                if not strip: _stage=0
                if p.speed<1. and _stage==2:
                    won=_id==9
                    _stage=0
    _air=p.airborne
    _last=pos

func progress() -> String:
    if won: return "Задание выполнено"
    match _id:
        0: return "Взлёт с ВПП   %d / 75 м"%int(_value)
        1: return "Тяга 0%%   %d / 1000 м"%int(_value)
        2: return "На спине   %.1f / 4 с"%_time
        3: return "Озеро <160 м   %d / 1000 м"%int(_value)
        4: return "Теперь петля   %.1f с"%_time if _time>0. else "Начни с бочки"
        5:
            if _stage==0: return "Начни пике   ↓ 600 м"
            if _stage==1: return "Снижение   %d м   %.1f с"%[ceili(600.-_value),maxf(0.,14.-_time)]
            return "Выровняйся   %.1f с"%maxf(0.,14.-_time)
        6:
            var todo:="Ещё"
            for i in 4:
                if not (_stage & (1<<i)): todo+="  "+["СЗ","СВ","ЮЗ","ЮВ"][i]
            return todo
        7: return "Круг   %d°   %.1f км"%[int(absf(rad_to_deg(_value))),_mark*.001]
        8,9:
            if _stage in [0,3]: return "Набери 20 м"
            if _id==8: return "Взлети без остановки" if _stage==2 else "Коснись полосы"
            return "Остановись на ВПП" if _stage==2 else "Посадка   ±10 м от оси"
    return ""
