extends RefCounted
## Three short solo histories and the pilot's own objectives. All time/distance
## checks use game simulation time and position, not wall time.
const District=preload("res://sortie/district.gd")
const Registry=preload("res://maps/registry.gd")
const Fleet=preload("res://fleet/catalog.gd")
const TYPES:=["Пройти маршрут","Воздушный бой","Посадка на ВПП","Посадка на палубу","Приводнение","Свободный полёт"]
const CHAPTERS:=["Атлантика • 1943","Воздушный мост • 1948","Морская вахта • 1975"]
const MACHINES:=[16,15,13]
const STORIES:=[
    ["Патруль конвоя","Поиск экипажа","Спасение на воде"],
    ["Северный коридор","Засветло до аэродрома","Посадка в тумане"],
    ["Заступление на дежурство","Дальний дозор","Возвращение на палубу"]]
const DEFAULT_POINTS:=[8,10,19,33,38,30]
const DURATIONS:=[0,180,360,600,900,1200,1800]
const LANDS:=["ВПП 01","ВПП 02","ВПП 03"]
var game
var cfg:Dictionary
var seconds:=0.
var index:=0
var finished:=false
var target:=Vector3.ZERO
var _target_air:=false
var _settled:=0.
var _nav:Node3D
var _last:=0.
var _pressure:=0.
var _approach:=false
var _pause:=0.

static func checked(saved)->Dictionary:
    var defaults:={"type":0,"region":0,"weather":0,"spawn":1,"goal":3,"limit":0,"place":0,"district":-1,"grade":1,"deck":false,"water":false,"points":DEFAULT_POINTS.slice(0,3)}
    if not saved is Dictionary:return defaults
    var ranges:={"type":[0,5],"region":[0,4],"weather":[0,9],"spawn":[0,6],"goal":[1,10],"limit":[0,6],"place":[0,2],"district":[-1,2],"grade":[0,2]}
    for k in ranges:
        if saved.get(k) is int or saved.get(k) is float:
            defaults[k]=clampi(int(saved[k]),ranges[k][0],ranges[k][1])
    if saved.get("points") is Array:
        var clean:=[]
        for i in saved.points:
            if (i is int or i is float) and int(i) in range(49) and int(i) not in clean:clean.append(int(i))
            if clean.size()==6:break
        if not clean.is_empty():defaults.points=clean
    defaults.deck=defaults.type==3
    defaults.water=defaults.type==4
    if defaults.deck or defaults.water:
        defaults.region=3
        defaults.district=-1
    return defaults

static func logbook(plan,episode:int)->Dictionary:
    var data=plan.data.campaigns.get(episode)
    if data is Dictionary and data.get("chapter") is int and data.get("tries") is int and data.get("bonus") is bool:
        return {"chapter":clampi(data.chapter,0,3),"tries":clampi(data.tries,0,100),"bonus":data.bonus}
    return {"chapter":0,"tries":0,"bonus":false}

static func chapter(plan,episode:int)->Dictionary:
    var memo=logbook(plan,episode)
    var step:=mini(2,memo.chapter)
    var r:int=[3,0,3][episode]
    var modes:Array=[[0,0,4],[0,2,2],[0,1,3]][episode]
    var route:Array=[[15,9,10],[17,11,18],[31,39,33]][episode].duplicate()
    if step==1:
        route.reverse()
        if not memo.bonus:route.append(22)
    if memo.tries>1 and route.size()>2:route.resize(2)
    var stage:int=modes[step]
    var weather:int=[[5,1,0],[1,5,4],[0,2,1]][episode][step] if memo.tries<2 else 0
    var cfg=checked({"type":stage,"region":r,"spawn":1,"points":route,"weather":weather,"place":step,"goal":2 if memo.tries>0 else 3,"grade":0 if memo.tries>1 else 1})
    cfg["series"]=episode
    cfg["chapter"]=step
    cfg["title"]=STORIES[episode][step]
    return cfg

static func recovery(region:int,weather:int)->Dictionary:
    var cfg:=checked({"type":5,"region":region,"spawn":1,"weather":weather})
    cfg["rescue"]=true
    cfg["title"]="Дотянуть до полосы"
    return cfg

static func start(g,layout:Dictionary):
    g.sortie.scenario=layout.duplicate(true)
    g.region=layout.region
    g.weather=layout.weather
    g.practice_start=layout.spawn
    g.free_flight=layout.type!=1
    g.slalom=false
    g.range_mode=false
    g.mission=-1
    g.contract=-1
    g.wing=0
    if g.screen:g.screen.panel="loading"
    g.launch()

static func record(g,win:bool):
    var cur:Dictionary=g.sortie.current
    if not cur.has("series") or g.demo_id>=0:return
    var series:int=cur.series
    var page=logbook(g.sortie,series)
    if page.chapter!=cur.chapter:return
    if win:
        page.bonus=g.condition.integrity.min()>=80. and page.tries==0
        page.chapter+=1
        page.tries=0
    else:page.tries+=1
    g.sortie.data.campaigns[series]=page

func setup(g):
    game=g
    cfg=g.sortie.current
    if cfg.type==1 and g.rivals:g.rivals.grade=cfg.grade
    if cfg.type==0 or cfg.type==2:_go()
    if cfg.get("rescue",false):g._say(cfg.title)
    elif cfg.has("title"):g._say(cfg.title+"   /   "+TYPES[cfg.type])
    elif cfg.type in [0,1,2]:g._say("Задача   /   "+TYPES[cfg.type])

func _go():
    if cfg.type==0:
        var at:=District.at(cfg.points[index])
        target=Vector3(at.x,0.,at.y)
        target.y=maxf(840.,game._ground(target)+470.)
    elif cfg.type==2:
        var at:Vector2=Vector2.ZERO if cfg.place==0 else Registry.EXTRA[cfg.place-1]
        target=Vector3(at.x,.12,at.y)
    _target_air=cfg.type==0

func _end(note:String,win:bool):
    if finished:return
    finished=true
    game._finish(note,win)

func tick(dt:float):
    if finished:return
    var g=game
    var p=g.player
    if g.phase=="flight" or seconds>0.:seconds+=dt
    if cfg.limit>0 and seconds>=DURATIONS[cfg.limit]:
        _end("Время задания истекло",false)
        return
    if cfg.type==0 and p.airborne:
        var delta:Vector3=p.position-target
        if Vector2(delta.x,delta.z).length()<=470. and absf(delta.y)<560.:
            index+=1
            g.score=index
            if index>=cfg.points.size():
                _end("Маршрут пройден",true)
                return
            _go()
            g._say("Точка пройдена   /   "+str(index)+" из "+str(cfg.points.size()))
            g.sound.cue("chime")
    if cfg.type==2:
        if p.airborne:_approach=true
        elif _approach and p.strip_index(p.position)==cfg.place and p.speed<2. and g.throttle<.12:
            _settled+=dt
            if _settled>1.5:
                g.score=1
                _end("Посадка выполнена",true)
        else:_settled=0.

# Ground roll shares the runway phase with takeoff. Keep the landing goal
# visible until the result screen, even after the contact message expires.
func landing_hint()->String:
    var p=game.player
    if p.airborne or finished:return ""
    if game.sortie.live.rescue:return game.sortie.live.rescue.hint()
    match cfg.type:
        2:
            if not _approach:return ""
            if p.strip_index(p.position)!=cfg.place:return "Нужна полоса  ·  "+LANDS[cfg.place]
            if game.throttle>=.12:return "Убери тягу и зажми «Тормоз»"
            return "Удерживай «Тормоз»" if p.speed>=2. else "Удерживай тормоз до зачёта"
        3:
            var rig=game.sortie.live.rig
            if not rig.approach or not rig.approach.on_deck(p.position):return ""
            if rig.hooked:
                if game.throttle>.05:return "Трос зацеплен  ·  тяга на ноль"
                return "Трос зацеплен  ·  дождись остановки" if p.speed>=1. else "На палубе  ·  дождись зачёта"
            if not rig.hook_down or p.position.z-rig.approach.PLAN.z<rig.approach.WIRES.x:
                return "Трос не зацеплен  ·  второй заход"
            return "Держись оси палубы"
        4:
            if p.afloat:
                if game.throttle>.05:return "Убери тягу до нуля"
                return "На воде  ·  зажми «Тормоз»" if p.speed>=11. else "Удерживай «Тормоз» до зачёта"
    return ""

func paint(h):
    if finished:return
    var g=game
    var c:Vector2=Vector2(h.size.x*.5,h.size.y*.5+124.)
    var note:=""
    if cfg.type in [0,2]:
        var d:Vector3=target-g.player.position
        var course:=fposmod(rad_to_deg(atan2(d.x,-d.z)),360.)
        note=("ТОЧКА %d/%d   ·   %d м"%[index+1,cfg.points.size(),int(target.y)] if _target_air else LANDS[cfg.place])+"   /   %03d°    %.1f км"%[roundi(course),d.length()*.001]
        if not g.sortie.live.eyes.strict and g.camera.to_local(target).z<-.5:
            var screen:Vector2=g.camera.unproject_position(target)/Vector2(g.camera.get_viewport().size)*h.size
            if Rect2(Vector2(50,85),h.size-Vector2(100,185)).has_point(screen):
                h.draw_arc(screen,16.,0.,TAU,32,h.GOLD,2.,true)
                h.draw_arc(screen,10.,0.,TAU,32,h.GOLD,1.,true)
    elif cfg.type==1:note="ПОБЕДЫ    %d / %d"%[g.score,cfg.goal]
    elif cfg.type==4:
        if g.player.afloat:note="НА ВОДЕ    /    ОСТАНОВИСЬ" if g.player.speed>=11. else "НА ВОДЕ    /    ЗАВЕРШЕНИЕ"
        else:note="НА ВОДУ    /    УБЕРИ ШАССИ" if g.gear_down else "НА ВОДУ    /    ШАССИ УБРАНЫ"
    if cfg.limit>0:note+="   •   %d с"%ceili(DURATIONS[cfg.limit]-seconds)
    if note.is_empty():return
    var dim:=Vector2(h._width(note,16)+32.,37.)
    h._plate(Rect2(c-dim*.5,dim),h.EDGE)
    h._text(note,c,16,h.GOLD)
